import Foundation

public final class LEDController: @unchecked Sendable {
    private let transport: HIDTransport
    private let lock = NSLock()
    private var lastAppliedStyles: [LEDStateStyle?] = [nil, nil, nil]
    private var desiredStyles: [LEDStateStyle] = [
        LEDStateStyle(color: .black, mode: .off),
        LEDStateStyle(color: .black, mode: .off),
        LEDStateStyle(color: .black, mode: .off)
    ]
    private var currentBrightness: UInt8 = 255

    public init(transport: HIDTransport) {
        self.transport = transport
    }

    public func apply(style: LEDStateStyle, to led: Int) {
        guard (0..<HIDProtocol.ledCount).contains(led) else { return }

        lock.lock()
        desiredStyles[led] = style
        if transport.isConnected && lastAppliedStyles[led] == style {
            lock.unlock()
            return
        }
        lock.unlock()

        guard transport.isConnected else { return }

        let ledByte = UInt8(led)
        do {
            switch style.mode {
            case .off:
                _ = try transport.exchange(
                    packet: HIDProtocol.setContinuousPulseLED(led: ledByte, enabled: false, periodMs: 1500, minDivisor: 8),
                    timeoutMs: 250
                )
                _ = try transport.exchange(
                    packet: HIDProtocol.setRGBLED(led: ledByte, color: .black),
                    timeoutMs: 250
                )
            case .solid:
                _ = try transport.exchange(
                    packet: HIDProtocol.setContinuousPulseLED(led: ledByte, enabled: false, periodMs: 1500, minDivisor: 8),
                    timeoutMs: 250
                )
                _ = try transport.exchange(
                    packet: HIDProtocol.setRGBLED(led: ledByte, color: style.effectiveColor),
                    timeoutMs: 250
                )
            case .breath(let periodMs, let minDivisor):
                _ = try transport.exchange(
                    packet: HIDProtocol.setRGBLED(led: ledByte, color: style.effectiveColor),
                    timeoutMs: 250
                )
                _ = try transport.exchange(
                    packet: HIDProtocol.setContinuousPulseLED(led: ledByte, enabled: true, periodMs: periodMs, minDivisor: minDivisor),
                    timeoutMs: 250
                )
            }

            lock.lock()
            lastAppliedStyles[led] = style
            lock.unlock()
        } catch {
            lock.lock()
            lastAppliedStyles[led] = nil
            lock.unlock()
        }
    }

    public func applyBrightness(_ value: UInt8) {
        lock.lock()
        currentBrightness = value
        lock.unlock()

        guard transport.isConnected else { return }

        for led in 0..<HIDProtocol.ledCount {
            _ = try? transport.exchange(
                packet: HIDProtocol.setBrightnessLED(led: UInt8(led), value: value),
                timeoutMs: 250
            )
        }
    }

    public func playUnboundAck(led: Int) {
        guard (0..<HIDProtocol.ledCount).contains(led) else { return }
        guard transport.isConnected else { return }

        let ledByte = UInt8(led)
        _ = try? transport.exchange(
            packet: HIDProtocol.setRGBLED(led: ledByte, color: RGBColor(200, 0, 0)),
            timeoutMs: 250
        )
        _ = try? transport.exchange(
            packet: HIDProtocol.setContinuousPulseLED(led: ledByte, enabled: true, periodMs: 500, minDivisor: 8),
            timeoutMs: 250
        )

        lock.lock()
        lastAppliedStyles[led] = nil
        lock.unlock()

        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.apply(style: LEDStateStyle(color: .black, mode: .off), to: led)
        }
    }

    public func resyncAll() {
        lock.lock()
        lastAppliedStyles = [nil, nil, nil]
        let stylesToApply = desiredStyles
        let brightness = currentBrightness
        lock.unlock()

        guard transport.isConnected else { return }

        applyBrightness(brightness)
        for led in 0..<HIDProtocol.ledCount {
            apply(style: stylesToApply[led], to: led)
        }
    }

    public func playTestWave() {
        guard transport.isConnected else { return }
        let colors: [RGBColor] = [
            RGBColor(0, 180, 255),
            RGBColor(255, 140, 0),
            RGBColor(0, 200, 0)
        ]
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            for (idx, color) in colors.enumerated() {
                self.apply(style: LEDStateStyle(color: color, mode: .solid), to: idx)
                Thread.sleep(forTimeInterval: 0.12)
            }
            Thread.sleep(forTimeInterval: 0.6)
            self.resyncAll()
        }
    }
}
