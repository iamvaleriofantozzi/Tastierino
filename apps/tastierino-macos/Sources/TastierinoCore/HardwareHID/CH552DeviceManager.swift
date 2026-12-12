import Foundation
import IOKit
import IOKit.hid

public enum HIDError: Error, LocalizedError, Sendable {
    case notConnected
    case invalidPacketSize(Int)
    case ioFailure(Int32)
    case timeout

    public var errorDescription: String? {
        switch self {
        case .notConnected:
            return "Dispositivo CH552 non connesso."
        case .invalidPacketSize(let count):
            return "Dimensione pacchetto HID non valida: \(count) byte (attesi \(HIDProtocol.packetSize))."
        case .ioFailure(let code):
            return "Errore I/O HID (IOReturn: \(code))."
        case .timeout:
            return "Timeout in attesa di risposta dal dispositivo CH552."
        }
    }
}

public protocol HIDTransport: AnyObject, Sendable {
    var isConnected: Bool { get }
    var firmwareVersion: String? { get }
    var onConnectionChange: (@Sendable (Bool, String?) -> Void)? { get set }
    @discardableResult
    func exchange(packet: [UInt8], timeoutMs: Int) throws -> [UInt8]
}

public final class CH552DeviceManager: HIDTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var manager: IOHIDManager?
    private var device: IOHIDDevice?
    private var runLoop: CFRunLoop?
    private var thread: Thread?
    private var isStarted = false

    private var _firmwareVersion: String?
    private var _onConnectionChange: (@Sendable (Bool, String?) -> Void)?

    public var isConnected: Bool {
        lock.lock()
        defer { lock.unlock() }
        return device != nil
    }

    public var firmwareVersion: String? {
        lock.lock()
        defer { lock.unlock() }
        return _firmwareVersion
    }

    public var onConnectionChange: (@Sendable (Bool, String?) -> Void)? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _onConnectionChange
        }
        set {
            lock.lock()
            _onConnectionChange = newValue
            lock.unlock()
        }
    }

    public init() {}

    deinit {
        stop()
    }

    public func start() {
        lock.lock()
        if isStarted {
            lock.unlock()
            return
        }
        isStarted = true
        lock.unlock()

        let hidThread = Thread { [weak self] in
            self?.runHIDLoop()
        }
        hidThread.name = "com.tastierino.hid"
        hidThread.qualityOfService = .userInitiated
        lock.lock()
        self.thread = hidThread
        lock.unlock()
        hidThread.start()
    }

    public func stop() {
        lock.lock()
        let currentRunLoop = runLoop
        let currentManager = manager
        isStarted = false
        device = nil
        _firmwareVersion = nil
        lock.unlock()

        if let currentManager, let currentRunLoop {
            IOHIDManagerUnscheduleFromRunLoop(currentManager, currentRunLoop, CFRunLoopMode.defaultMode.rawValue)
            IOHIDManagerClose(currentManager, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        if let currentRunLoop {
            CFRunLoopStop(currentRunLoop)
        }
    }

    @discardableResult
    public func exchange(packet: [UInt8], timeoutMs: Int = 300) throws -> [UInt8] {
        guard packet.count == HIDProtocol.packetSize else {
            throw HIDError.invalidPacketSize(packet.count)
        }

        lock.lock()
        defer { lock.unlock() }

        guard let dev = device else {
            throw HIDError.notConnected
        }

        var outPacket = packet
        let setResult = IOHIDDeviceSetReport(
            dev,
            kIOHIDReportTypeOutput,
            0,
            &outPacket,
            HIDProtocol.packetSize
        )
        if setResult != kIOReturnSuccess {
            device = nil
            _firmwareVersion = nil
            let callback = _onConnectionChange
            DispatchQueue.global(qos: .utility).async {
                callback?(false, nil)
            }
            throw HIDError.ioFailure(setResult)
        }

        let expectedCmd = packet[0] | HIDProtocol.responseFlag
        let deadline = Date().addingTimeInterval(Double(max(timeoutMs, 20)) / 1000.0)
        var buffer = [UInt8](repeating: 0, count: HIDProtocol.packetSize + 1)

        while Date() < deadline {
            var reportLength = buffer.count
            let getResult = IOHIDDeviceGetReport(
                dev,
                kIOHIDReportTypeFeature,
                0,
                &buffer,
                &reportLength
            )
            if getResult == kIOReturnSuccess, reportLength >= HIDProtocol.packetSize {
                let normalized: [UInt8]
                if reportLength == HIDProtocol.packetSize + 1 && buffer[0] == 0x00 {
                    normalized = Array(buffer[1..<(1 + HIDProtocol.packetSize)])
                } else {
                    normalized = Array(buffer[0..<HIDProtocol.packetSize])
                }
                if normalized[0] == expectedCmd && normalized[1] == 0 {
                    return normalized
                }
            }
            Thread.sleep(forTimeInterval: 0.02)
        }

        throw HIDError.timeout
    }

    private func runHIDLoop() {
        let hidManager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching: [String: Any] = [
            kIOHIDVendorIDKey as String: HIDProtocol.vendorID,
            kIOHIDProductIDKey as String: HIDProtocol.productID,
            kIOHIDPrimaryUsagePageKey as String: HIDProtocol.usagePage,
            kIOHIDPrimaryUsageKey as String: HIDProtocol.usage
        ]
        IOHIDManagerSetDeviceMatching(hidManager, matching as CFDictionary)

        let context = Unmanaged.passUnretained(self).toOpaque()

        let matchCallback: IOHIDDeviceCallback = { context, _, _, device in
            guard let context else { return }
            let instance = Unmanaged<CH552DeviceManager>.fromOpaque(context).takeUnretainedValue()
            instance.handleDeviceMatched(device)
        }

        let removalCallback: IOHIDDeviceCallback = { context, _, _, device in
            guard let context else { return }
            let instance = Unmanaged<CH552DeviceManager>.fromOpaque(context).takeUnretainedValue()
            instance.handleDeviceRemoved(device)
        }

        IOHIDManagerRegisterDeviceMatchingCallback(hidManager, matchCallback, context)
        IOHIDManagerRegisterDeviceRemovalCallback(hidManager, removalCallback, context)

        guard let currentLoop = CFRunLoopGetCurrent() else { return }
        lock.lock()
        self.manager = hidManager
        self.runLoop = currentLoop
        lock.unlock()

        IOHIDManagerScheduleWithRunLoop(hidManager, currentLoop, CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerOpen(hidManager, IOOptionBits(kIOHIDOptionsTypeNone))

        CFRunLoopRun()
    }

    private func handleDeviceMatched(_ newDevice: IOHIDDevice) {
        lock.lock()
        self.device = newDevice
        lock.unlock()

        var version: String?
        if let resp = try? exchange(packet: HIDProtocol.getVersion(), timeoutMs: 300) {
            version = HIDProtocol.parseVersionResponse(resp)
        }
        _ = try? exchange(packet: HIDProtocol.setAutoOff(enabled: false, steps: 0), timeoutMs: 300)

        lock.lock()
        self._firmwareVersion = version
        let callback = self._onConnectionChange
        lock.unlock()

        TastierinoLogger.shared.log(.hid, "CH552 connected (fw=\(version ?? "unknown"))")
        callback?(true, version)
    }

    private func handleDeviceRemoved(_ removedDevice: IOHIDDevice) {
        lock.lock()
        let wasSame = (self.device === removedDevice)
        if wasSame {
            self.device = nil
            self._firmwareVersion = nil
        }
        let callback = self._onConnectionChange
        lock.unlock()

        if wasSame {
            TastierinoLogger.shared.log(.hid, "CH552 disconnected")
            callback?(false, nil)
        }
    }
}
