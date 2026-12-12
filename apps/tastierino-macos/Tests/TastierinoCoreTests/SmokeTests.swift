import XCTest
@testable import TastierinoCore

final class SmokeTests: XCTestCase {
    func testAppVersionIsExpected() {
        XCTAssertEqual(AppVersion.current, "1.0.0")
    }
}
