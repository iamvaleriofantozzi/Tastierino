import Foundation
import AppKit

public enum ProviderSetupStatus: Equatable, Sendable {
    case automaticReady
    case installed
    case notInstalled
    case error(String)
}

public protocol AgentProvider: AnyObject, Sendable {
    var id: ProviderID { get }
    var setupStatus: ProviderSetupStatus { get }
    func start(onUpdate: @escaping @Sendable ([AgentSession]) -> Void)
    func stop()
    func focus(session: AgentSession)
}

public struct IncomingProviderEvent: Codable, Equatable, Sendable {
    public let provider: ProviderID
    public let sessionId: String
    public let title: String?
    public let state: String
    public let deepLink: String?
    public let cwd: String?

    public init(
        provider: ProviderID,
        sessionId: String,
        title: String? = nil,
        state: String,
        deepLink: String? = nil,
        cwd: String? = nil
    ) {
        self.provider = provider
        self.sessionId = sessionId
        self.title = title
        self.state = state
        self.deepLink = deepLink
        self.cwd = cwd
    }
}

enum DesktopAppFocuser {
    static func focusApp(bundleIdentifiers: [String], appNames: [String]) {
        DispatchQueue.main.async {
            for bundleID in bundleIdentifiers {
                if let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first {
                    activateAndUnminimize(app)
                    return
                }
            }
            for name in appNames {
                if let app = NSWorkspace.shared.runningApplications.first(where: {
                    $0.localizedName?.caseInsensitiveCompare(name) == .orderedSame
                }) {
                    activateAndUnminimize(app)
                    return
                }
            }
            for name in appNames {
                let appURL = URL(fileURLWithPath: "/Applications/\(name).app")
                if FileManager.default.fileExists(atPath: appURL.path) {
                    let config = NSWorkspace.OpenConfiguration()
                    config.activates = true
                    NSWorkspace.shared.openApplication(at: appURL, configuration: config)
                    return
                }
            }
        }
    }

    private static func activateAndUnminimize(_ app: NSRunningApplication) {
        if let bundleURL = app.bundleURL {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: bundleURL, configuration: config)
        }
        app.unhide()
        app.activate()
    }
}
