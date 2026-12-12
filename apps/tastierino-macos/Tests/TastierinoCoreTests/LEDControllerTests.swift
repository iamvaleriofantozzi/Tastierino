import XCTest
@testable import TastierinoCore

final class MockHIDTransport: HIDTransport, @unchecked Sendable {
    var isConnected: Bool = true
    var firmwareVersion: String? = "1.0.0"
    var onConnectionChange: (@Sendable (Bool, String?) -> Void)?
    private(set) var sentPackets: [[UInt8]] = []

    @discardableResult
    func exchange(packet: [UInt8], timeoutMs: Int) throws -> [UInt8] {
        guard isConnected else { throw HIDError.notConnected }
        sentPackets.append(packet)
        var resp = [UInt8](repeating: 0, count: HIDProtocol.packetSize)
        resp[0] = packet[0] | HIDProtocol.responseFlag
        resp[1] = 0
        return resp
    }

    func reset() {
        sentPackets.removeAll()
    }
}

final class LEDControllerTests: XCTestCase {
    func testSolidStyleSendsDisablePulseThenRGB() {
        let mock = MockHIDTransport()
        let controller = LEDController(transport: mock)

        controller.apply(style: LEDStateStyle(color: RGBColor(0, 200, 0), mode: .solid), to: 0)

        XCTAssertEqual(mock.sentPackets.count, 2)
        XCTAssertEqual(mock.sentPackets[0][0], HIDProtocol.Command.setCPulseLED.rawValue)
        XCTAssertEqual(mock.sentPackets[0][2], 0) // disabled
        XCTAssertEqual(mock.sentPackets[1][0], HIDProtocol.Command.setRGBLED.rawValue)
        XCTAssertEqual(mock.sentPackets[1][3], 200)
    }

    func testBreathStyleSendsRGBThenEnablePulse() {
        let mock = MockHIDTransport()
        let controller = LEDController(transport: mock)

        controller.apply(
            style: LEDStateStyle(color: RGBColor(0, 180, 255), mode: .breath(periodMs: 1500, minDivisor: 8)),
            to: 1
        )

        XCTAssertEqual(mock.sentPackets.count, 2)
        XCTAssertEqual(mock.sentPackets[0][0], HIDProtocol.Command.setRGBLED.rawValue)
        XCTAssertEqual(mock.sentPackets[1][0], HIDProtocol.Command.setCPulseLED.rawValue)
        XCTAssertEqual(mock.sentPackets[1][2], 1) // enabled
    }

    func testDeduplicationSkipsIdenticalStyle() {
        let mock = MockHIDTransport()
        let controller = LEDController(transport: mock)
        let style = LEDStateStyle(color: RGBColor(70, 70, 70), mode: .solid)

        controller.apply(style: style, to: 2)
        XCTAssertEqual(mock.sentPackets.count, 2)

        controller.apply(style: style, to: 2)
        XCTAssertEqual(mock.sentPackets.count, 2, "Identical style should be deduplicated")
    }

    func testResyncAllReappliesBrightnessAndAllThreeLEDs() {
        let mock = MockHIDTransport()
        let controller = LEDController(transport: mock)

        controller.apply(style: LEDStateStyle(color: RGBColor(255, 0, 0), mode: .solid), to: 0)
        mock.reset()

        controller.resyncAll()
        // 3 brightness packets + 3 LEDs * 2 packets = 9 packets
        XCTAssertEqual(mock.sentPackets.count, 9)
    }
}
