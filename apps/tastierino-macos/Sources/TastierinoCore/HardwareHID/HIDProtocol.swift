import Foundation

public enum HIDProtocol {
    public static let vendorID: Int = 0x1189
    public static let productID: Int = 0x8890
    public static let usagePage: Int = 0xFF60
    public static let usage: Int = 0x61
    public static let packetSize: Int = 32
    public static let responseFlag: UInt8 = 0x80
    public static let protocolVersion: UInt8 = 7
    public static let ledCount: Int = 3

    public enum Command: UInt8, Sendable {
        case setRGB = 0x01
        case getConfig = 0x02
        case setKeymap = 0x03
        case saveConfig = 0x04
        case setBrightness = 0x05
        case enterBootloader = 0x06
        case ping = 0x07
        case getLighting = 0x08
        case setPulse = 0x09
        case getKeymap = 0x0A
        case setLTMask = 0x0B
        case setAutoOff = 0x0C
        case setRGBLED = 0x0D
        case setBrightnessLED = 0x0E
        case setCPulse = 0x0F
        case setCPulseLED = 0x10
        case getVersion = 0x11
    }

    public static func makePacket(command: Command, payload: [UInt8] = []) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: packetSize)
        bytes[0] = command.rawValue
        let count = min(payload.count, packetSize - 1)
        for i in 0..<count {
            bytes[1 + i] = payload[i]
        }
        return bytes
    }

    public static func setRGBLED(led: UInt8, color: RGBColor) -> [UInt8] {
        makePacket(command: .setRGBLED, payload: [led, color.r, color.g, color.b])
    }

    public static func setBrightnessLED(led: UInt8, value: UInt8) -> [UInt8] {
        makePacket(command: .setBrightnessLED, payload: [led, value])
    }

    public static func setContinuousPulseLED(
        led: UInt8,
        enabled: Bool,
        periodMs: UInt16,
        minDivisor: UInt8 = 8
    ) -> [UInt8] {
        let clampedPeriod = min(max(periodMs, 500), 3000)
        let clampedDivisor = max(minDivisor, 2)
        return makePacket(
            command: .setCPulseLED,
            payload: [
                led,
                enabled ? 1 : 0,
                UInt8(clampedPeriod & 0xFF),
                UInt8((clampedPeriod >> 8) & 0xFF),
                clampedDivisor
            ]
        )
    }

    public static func setAutoOff(enabled: Bool, steps: UInt8 = 0) -> [UInt8] {
        makePacket(command: .setAutoOff, payload: [enabled ? 1 : 0, steps])
    }

    public static func ping() -> [UInt8] {
        makePacket(command: .ping)
    }

    public static func getVersion() -> [UInt8] {
        makePacket(command: .getVersion)
    }

    public static func parseVersionResponse(_ response: [UInt8]) -> String? {
        guard response.count >= 5,
              response[0] == (Command.getVersion.rawValue | responseFlag),
              response[1] == 0 else { return nil }
        return "\(response[2]).\(response[3]).\(response[4])"
    }
}
