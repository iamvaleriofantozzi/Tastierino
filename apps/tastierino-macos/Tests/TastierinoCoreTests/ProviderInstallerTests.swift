import XCTest
@testable import TastierinoCore

final class ProviderInstallerTests: XCTestCase {
    private var tempHome: URL!

    override func setUpWithError() throws {
        tempHome = FileManager.default.temporaryDirectory
            .appendingPathComponent("TastierinoInstallerTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempHome, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempHome {
            try? FileManager.default.removeItem(at: tempHome)
        }
    }

    func testInstallAndUninstallOpenCodePlugin() throws {
        try ProviderInstaller.installOpenCodePlugin(port: 47321, homeDirectory: tempHome)
        let pluginURL = ProviderInstaller.openCodePluginURL(homeDirectory: tempHome)
        XCTAssertTrue(FileManager.default.fileExists(atPath: pluginURL.path))

        let content = try String(contentsOf: pluginURL, encoding: .utf8)
        XCTAssertTrue(content.contains("http://127.0.0.1:47321/v1/events"))
        XCTAssertTrue(content.contains("permission.asked"))

        try ProviderInstaller.uninstallOpenCodePlugin(homeDirectory: tempHome)
        XCTAssertFalse(FileManager.default.fileExists(atPath: pluginURL.path))
    }

    func testInstallClaudeHooksCreatesSettingsFile() throws {
        XCTAssertFalse(ProviderInstaller.isClaudeHooksInstalled(homeDirectory: tempHome))
        try ProviderInstaller.installClaudeHooks(port: 47321, homeDirectory: tempHome)
        XCTAssertTrue(ProviderInstaller.isClaudeHooksInstalled(homeDirectory: tempHome))
    }

    func testInstallClaudeHooksPreservesExistingUserSettings() throws {
        let settingsURL = ProviderInstaller.claudeSettingsURL(homeDirectory: tempHome)
        try FileManager.default.createDirectory(at: settingsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let initial: [String: Any] = [
            "theme": "dark",
            "hooks": [
                "Stop": [
                    [
                        "matcher": "*",
                        "hooks": [["type": "command", "command": "echo user-hook"]]
                    ]
                ]
            ]
        ]
        let data = try JSONSerialization.data(withJSONObject: initial, options: [.prettyPrinted])
        try data.write(to: settingsURL)

        try ProviderInstaller.installClaudeHooks(port: 47321, homeDirectory: tempHome)

        let updatedData = try Data(contentsOf: settingsURL)
        let obj = try XCTUnwrap(JSONSerialization.jsonObject(with: updatedData) as? [String: Any])
        XCTAssertEqual(obj["theme"] as? String, "dark")
        let hooks = try XCTUnwrap(obj["hooks"] as? [String: Any])
        let stopEntries = try XCTUnwrap(hooks["Stop"] as? [[String: Any]])
        XCTAssertEqual(stopEntries.count, 2, "Should preserve user Stop hook and add Tastierino hook")
    }

    func testUninstallClaudeHooksRemovesOnlyTastierinoHooks() throws {
        let settingsURL = ProviderInstaller.claudeSettingsURL(homeDirectory: tempHome)
        try FileManager.default.createDirectory(at: settingsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let initial: [String: Any] = [
            "theme": "light",
            "hooks": [
                "Stop": [
                    [
                        "matcher": "*",
                        "hooks": [["type": "command", "command": "echo keep-me"]]
                    ]
                ]
            ]
        ]
        let data = try JSONSerialization.data(withJSONObject: initial, options: [.prettyPrinted])
        try data.write(to: settingsURL)

        try ProviderInstaller.installClaudeHooks(port: 47321, homeDirectory: tempHome)
        XCTAssertTrue(ProviderInstaller.isClaudeHooksInstalled(homeDirectory: tempHome))

        try ProviderInstaller.uninstallClaudeHooks(homeDirectory: tempHome)
        XCTAssertFalse(ProviderInstaller.isClaudeHooksInstalled(homeDirectory: tempHome))

        let finalData = try Data(contentsOf: settingsURL)
        let obj = try XCTUnwrap(JSONSerialization.jsonObject(with: finalData) as? [String: Any])
        XCTAssertEqual(obj["theme"] as? String, "light")
        let hooks = try XCTUnwrap(obj["hooks"] as? [String: Any])
        let stopEntries = try XCTUnwrap(hooks["Stop"] as? [[String: Any]])
        XCTAssertEqual(stopEntries.count, 1)
    }
}
