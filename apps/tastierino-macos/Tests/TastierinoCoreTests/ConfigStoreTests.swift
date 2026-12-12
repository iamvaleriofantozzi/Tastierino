import XCTest
@testable import TastierinoCore

@MainActor
final class ConfigStoreTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("TastierinoConfigTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
    }

    func testFallbackToDefaultWhenFileMissingCreatesFile() {
        let configURL = tempDir.appendingPathComponent("config.json")
        XCTAssertFalse(FileManager.default.fileExists(atPath: configURL.path))

        let store = ConfigStore(fileURL: configURL)
        XCTAssertEqual(store.config, AppConfig.default)
        XCTAssertTrue(FileManager.default.fileExists(atPath: configURL.path))
    }

    func testRoundTripSaveAndLoad() {
        let configURL = tempDir.appendingPathComponent("config.json")
        let store = ConfigStore(fileURL: configURL)
        store.config.activeLEDProfileID = .nightFocus
        store.config.globalBrightness = 180
        store.config.slotModes = [.pinned(.antigravity), .dynamic, .pinned(.opencode)]
        store.config.encoderReasoningModifier = .option

        let reloaded = ConfigStore(fileURL: configURL)
        XCTAssertEqual(reloaded.config.activeLEDProfileID, .nightFocus)
        XCTAssertEqual(reloaded.config.globalBrightness, 180)
        XCTAssertEqual(reloaded.config.slotModes, [.pinned(.antigravity), .dynamic, .pinned(.opencode)])
        XCTAssertEqual(reloaded.config.encoderReasoningModifier, .option)
    }

    func testSlotModesNormalizationAndCorruptRecovery() throws {
        let configURL = tempDir.appendingPathComponent("config.json")

        // Test normalization when slotModes has wrong count
        let store = ConfigStore(fileURL: configURL)
        store.config.slotModes = [.pinned(.codex)]
        XCTAssertEqual(store.config.slotModes.count, 3)
        XCTAssertEqual(store.config.slotModes, [.pinned(.codex), .dynamic, .dynamic])

        // Test corrupt JSON recovery
        try "{ not valid json".write(to: configURL, atomically: true, encoding: .utf8)
        let recovered = ConfigStore(fileURL: configURL)
        XCTAssertEqual(recovered.config, AppConfig.default)
        let corruptBackup = configURL.appendingPathExtension("corrupt")
        XCTAssertTrue(FileManager.default.fileExists(atPath: corruptBackup.path))
    }
}
