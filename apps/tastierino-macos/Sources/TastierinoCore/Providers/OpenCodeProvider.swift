import Foundation
import AppKit

public final class OpenCodeProvider: AgentProvider, @unchecked Sendable {
    public let id: ProviderID = .opencode
    private let homeDirectory: URL
    private let lock = NSLock()
    private var sessions: [String: AgentSession] = [:]
    private var onUpdate: (@Sendable ([AgentSession]) -> Void)?

    public var setupStatus: ProviderSetupStatus {
        let pluginURL = ProviderInstaller.openCodePluginURL(homeDirectory: homeDirectory)
        return FileManager.default.fileExists(atPath: pluginURL.path) ? .installed : .notInstalled
    }

    public init(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.homeDirectory = homeDirectory
    }

    public func start(onUpdate: @escaping @Sendable ([AgentSession]) -> Void) {
        lock.lock()
        self.onUpdate = onUpdate
        let current = Array(sessions.values)
        lock.unlock()
        onUpdate(current)
    }

    public func stop() {
        lock.lock()
        self.onUpdate = nil
        lock.unlock()
    }

    public func handleIncomingEvent(_ event: IncomingProviderEvent) {
        guard event.provider == .opencode else { return }

        lock.lock()
        let fullID = "opencode:\(event.sessionId)"
        if event.state.lowercased() == "deleted" {
            sessions.removeValue(forKey: fullID)
        } else {
            let mappedState = Self.mapState(event.state)
            let existing = sessions[fullID]
            let title = event.title ?? existing?.title ?? "OpenCode \(String(event.sessionId.prefix(8)))"
            let deepLink = event.deepLink.flatMap(URL.init(string:))
                ?? URL(string: "opencode://session/\(event.sessionId)")
            let unread = (mappedState == .done || mappedState == .needsInput || mappedState == .aborted)

            sessions[fullID] = AgentSession(
                id: fullID,
                provider: .opencode,
                nativeSessionId: event.sessionId,
                title: title,
                state: mappedState,
                unread: unread,
                updatedAt: Date(),
                deepLinkURL: deepLink,
                workingDirectory: event.cwd ?? existing?.workingDirectory
            )
        }
        let snapshot = Array(sessions.values)
        let callback = onUpdate
        lock.unlock()

        callback?(snapshot)
    }

    public func focus(session: AgentSession) {
        if let url = session.deepLinkURL {
            DispatchQueue.main.async {
                NSWorkspace.shared.open(url)
            }
            return
        }
        DesktopAppFocuser.focusApp(
            bundleIdentifiers: ["ai.opencode.desktop", "com.opencode.app"],
            appNames: ["OpenCode"]
        )
    }

    private static func mapState(_ raw: String) -> SessionState {
        switch raw.lowercased() {
        case "generating", "busy", "running": return .generating
        case "needsinput", "needs_input", "permission", "input": return .needsInput
        case "done", "idle", "completed": return .done
        case "aborted", "error", "failed": return .aborted
        case "bound": return .bound
        default: return .bound
        }
    }
}
