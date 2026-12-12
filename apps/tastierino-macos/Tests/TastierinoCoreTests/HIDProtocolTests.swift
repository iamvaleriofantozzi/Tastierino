import XCTest
@testable import TastierinoCore

final class HIDProtocolTests: XCTestCase {
    func testPacketLengthIsAlways32Bytes() {
        XCTAssertEqual(HIDProtocol.ping().count, 32)
        XCTAssertEqual(HIDProtocol.getVersion().count, 32)
        XCTAssertEqual(HIDProtocol.setAutoOff(enabled: false, steps: 0).count, 32)
        XCTAssertEqual(HIDProtocol.setRGBLED(led: 0, color: RGBColor(1, 2, 3)).count, 32)
        XCTAssertEqual(HIDProtocol.setBrightnessLED(led: 2, value: 128).count, 32)
        XCTAssertEqual(HIDProtocol.setContinuousPulseLED(led: 1, enabled: true, periodMs: 1500, minDivisor: 8).count, 32)
    }

    func testSetRGBLEDEncoding() {
        let packet = HIDProtocol.setRGBLED(led: 1, color: RGBColor(0, 180, 255))
        XCTAssertEqual(packet[0], HIDProtocol.Command.setRGBLED.rawValue)
        XCTAssertEqual(packet[1], 1)
        XCTAssertEqual(packet[2], 0)
        XCTAssertEqual(packet[3], 180)
        XCTAssertEqual(packet[4], 255)
        XCTAssertEqual(packet[5], 0)
    }

    func testSetContinuousPulseLEDEncodingAndClamping() {
        let packet = HIDProtocol.setContinuousPulseLED(led: 0, enabled: true, periodMs: 1500, minDivisor: 8)
        XCTAssertEqual(packet[0], HIDProtocol.Command.setCPulseLED.rawValue)
        XCTAssertEqual(packet[1], 0)
        XCTAssertEqual(packet[2], 1)
        XCTAssertEqual(packet[3], UInt8(1500 & 0xFF))
        XCTAssertEqual(packet[4], UInt8((1500 >> 8) & 0xFF))
        XCTAssertEqual(packet[5], 8)

        let clampedLow = HIDProtocol.setContinuousPulseLED(led: 2, enabled: true, periodMs: 100, minDivisor: 1)
        XCTAssertEqual(UInt16(clampedLow[3]) | (UInt16(clampedLow[4]) << 8), 500)
        XCTAssertEqual(clampedLow[5], 2)
    }

    func testSetAutoOffEncoding() {
        let packet = HIDProtocol.setAutoOff(enabled: false, steps: 0)
        XCTAssertEqual(packet[0], HIDProtocol.Command.setAutoOff.rawValue)
        XCTAssertEqual(packet[1], 0)
        XCTAssertEqual(packet[2], 0)
    }

    func testParseVersionResponse() {
        var valid = [UInt8](repeating: 0, count: 32)
        valid[0] = HIDProtocol.Command.getVersion.rawValue | HIDProtocol.responseFlag
        valid[1] = 0
        valid[2] = 1
        valid[3] = 2
        valid[4] = 3
        XCTAssertEqual(HIDProtocol.parseVersionResponse(valid), "1.2.3")

        var invalid = valid
        invalid[1] = 1
        XCTAssertNil(HIDProtocol.parseVersionResponse(invalid))
    }
}
