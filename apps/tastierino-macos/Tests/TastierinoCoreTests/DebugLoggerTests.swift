import XCTest
@testable import TastierinoCore

final class DebugLoggerTests: XCTestCase {
    func testLoggerRespectsEnabledFlagAndWritesFile() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("TastierinoLoggerTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let logURL = tempDir.appendingPathComponent("test.log")
        let logger = TastierinoLogger(logFileURL: logURL)

        logger.isEnabled = false
        logger.log(.hid, "ignored message")
        XCTAssertTrue(logger.recentEntries().isEmpty)

        logger.isEnabled = true
        logger.log(.hid, "connected")
        logger.log(.input, "singleTap(slot: 0)")

        let entries = logger.recentEntries(limit: 10)
        XCTAssertEqual(entries.count, 2)
        XCTAssertEqual(entries[0].category, .hid)
        XCTAssertEqual(entries[1].message, "singleTap(slot: 0)")

        let fileText = try String(contentsOf: logURL, encoding: .utf8)
        XCTAssertTrue(fileText.contains("[HID] connected"))

        logger.clear()
        XCTAssertTrue(logger.recentEntries().isEmpty)
    }
}
