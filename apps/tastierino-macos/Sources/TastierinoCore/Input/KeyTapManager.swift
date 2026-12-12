import Foundation
import CoreGraphics
import AppKit

public enum KeyEvent: Equatable, Sendable {
    case singleTap(slot: Int)
    case doubleTap(slot: Int)
    case longPressStart(slot: Int)
    case longPressEnd(slot: Int)
    case encoderReasoningStep(delta: Int)
}

public final class KeyTapManager: @unchecked Sendable {
    private static let keycodeToSlot: [Int64: Int] = [
        105: 0, // F13
        107: 1, // F14
        113: 2  // F15
    ]

    private static let nxSysDefinedType: UInt32 = 14
    private static let nxKeyTypeSoundUp: Int32 = 0
    private static let nxKeyTypeSoundDown: Int32 = 1

    private let longPressThreshold: TimeInterval = 0.45
    private let doubleTapWindow: TimeInterval = 0.32

    private let lock = NSLock()
    private var thread: Thread?
    private var runLoop: CFRunLoop?
    private var eventTap: CFMachPort?
    private var _hasInputMonitoringPermission: Bool = true
    private var _encoderReasoningEnabled: Bool = true
    private var _encoderModifier: EncoderModifier = .command
    private var _onEvent: (@Sendable (KeyEvent) -> Void)?

    private var holdTimers: [Int: DispatchWorkItem] = [:]
    private var activeLongPressSlots: Set<Int> = []
    private var pendingSingleTapTimers: [Int: DispatchWorkItem] = [:]
    private var tapQueue = DispatchQueue(label: "com.tastierino.keytap.disambiguate")

    public var hasInputMonitoringPermission: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _hasInputMonitoringPermission
    }

    public var encoderReasoningEnabled: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _encoderReasoningEnabled
        }
        set {
            lock.lock()
            _encoderReasoningEnabled = newValue
            lock.unlock()
        }
    }

    public var encoderModifier: EncoderModifier {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _encoderModifier
        }
        set {
            lock.lock()
            _encoderModifier = newValue
            lock.unlock()
        }
    }

    public var onEvent: (@Sendable (KeyEvent) -> Void)? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _onEvent
        }
        set {
            lock.lock()
            _onEvent = newValue
            lock.unlock()
        }
    }

    public init() {}

    deinit {
        stop()
    }

    public func start() {
        lock.lock()
        if thread != nil {
            lock.unlock()
            return
        }
        let tapThread = Thread { [weak self] in
            self?.runTapLoop()
        }
        tapThread.name = "com.tastierino.keytap"
        tapThread.qualityOfService = .userInteractive
        self.thread = tapThread
        lock.unlock()
        tapThread.start()
    }

    public func stop() {
        lock.lock()
        let currentLoop = runLoop
        let currentTap = eventTap
        thread = nil
        runLoop = nil
        eventTap = nil
        lock.unlock()

        if let currentTap {
            CGEvent.tapEnable(tap: currentTap, enable: false)
        }
        if let currentLoop {
            CFRunLoopStop(currentLoop)
        }
    }

    private func runTapLoop() {
        let mask: CGEventMask =
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue) |
            (1 << UInt64(Self.nxSysDefinedType))

        let userInfo = Unmanaged.passUnretained(self).toOpaque()

        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let manager = Unmanaged<KeyTapManager>.fromOpaque(refcon).takeUnretainedValue()
            return manager.handleCGEvent(type: type, event: event)
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: userInfo
        ) else {
            lock.lock()
            _hasInputMonitoringPermission = false
            lock.unlock()
            return
        }

        guard let currentLoop = CFRunLoopGetCurrent() else { return }

        lock.lock()
        _hasInputMonitoringPermission = true
        self.eventTap = tap
        self.runLoop = currentLoop
        lock.unlock()

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(currentLoop, source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        CFRunLoopRun()
    }

    private func handleCGEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            lock.lock()
            let tap = eventTap
            lock.unlock()
            if let tap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        if type == .keyDown || type == .keyUp {
            let keycode = event.getIntegerValueField(.keyboardEventKeycode)
            guard let slot = Self.keycodeToSlot[keycode] else {
                return Unmanaged.passUnretained(event)
            }

            if event.getIntegerValueField(.keyboardEventAutorepeat) != 0 {
                return nil
            }

            if type == .keyDown {
                handleSlotKeyDown(slot: slot)
            } else {
                handleSlotKeyUp(slot: slot)
            }
            return nil
        }

        if type.rawValue == Self.nxSysDefinedType {
            if shouldInterceptEncoder(event: event) {
                return nil
            }
        }

        return Unmanaged.passUnretained(event)
    }

    private func handleSlotKeyDown(slot: Int) {
        tapQueue.async { [weak self] in
            guard let self else { return }
            guard self.holdTimers[slot] == nil, !self.activeLongPressSlots.contains(slot) else { return }

            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.holdTimers.removeValue(forKey: slot)
                self.pendingSingleTapTimers.removeValue(forKey: slot)?.cancel()
                self.activeLongPressSlots.insert(slot)
                self.emit(.longPressStart(slot: slot))
            }
            self.holdTimers[slot] = work
            self.tapQueue.asyncAfter(deadline: .now() + self.longPressThreshold, execute: work)
        }
    }

    private func handleSlotKeyUp(slot: Int) {
        tapQueue.async { [weak self] in
            guard let self else { return }
            self.holdTimers.removeValue(forKey: slot)?.cancel()

            if self.activeLongPressSlots.remove(slot) != nil {
                self.emit(.longPressEnd(slot: slot))
                return
            }

            if let pending = self.pendingSingleTapTimers.removeValue(forKey: slot) {
                pending.cancel()
                self.emit(.doubleTap(slot: slot))
            } else {
                let singleWork = DispatchWorkItem { [weak self] in
                    guard let self else { return }
                    self.pendingSingleTapTimers.removeValue(forKey: slot)
                    self.emit(.singleTap(slot: slot))
                }
                self.pendingSingleTapTimers[slot] = singleWork
                self.tapQueue.asyncAfter(deadline: .now() + self.doubleTapWindow, execute: singleWork)
            }
        }
    }

    private func shouldInterceptEncoder(event: CGEvent) -> Bool {
        lock.lock()
        let enabled = _encoderReasoningEnabled
        let modifier = _encoderModifier
        lock.unlock()

        guard enabled else { return false }
        guard isModifierPressed(modifier, flags: event.flags) else { return false }

        guard let nsEvent = NSEvent(cgEvent: event), nsEvent.subtype.rawValue == 8 else {
            return false
        }
        let data1 = nsEvent.data1
        let keyCode = Int32((data1 & 0xFFFF0000) >> 16)
        let keyFlags = data1 & 0x0000FFFF
        let isKeyDown = ((keyFlags & 0xFF00) >> 8) == 0x0A

        guard keyCode == Self.nxKeyTypeSoundUp || keyCode == Self.nxKeyTypeSoundDown else {
            return false
        }
        if isKeyDown {
            let delta = (keyCode == Self.nxKeyTypeSoundUp) ? 1 : -1
            emit(.encoderReasoningStep(delta: delta))
        }
        return true
    }

    private func isModifierPressed(_ modifier: EncoderModifier, flags: CGEventFlags) -> Bool {
        switch modifier {
        case .command: return flags.contains(.maskCommand)
        case .option: return flags.contains(.maskAlternate)
        case .control: return flags.contains(.maskControl)
        case .shift: return flags.contains(.maskShift)
        }
    }

    private func emit(_ event: KeyEvent) {
        TastierinoLogger.shared.log(.input, "KeyEvent: \(event)")
        let callback = onEvent
        callback?(event)
    }
}
