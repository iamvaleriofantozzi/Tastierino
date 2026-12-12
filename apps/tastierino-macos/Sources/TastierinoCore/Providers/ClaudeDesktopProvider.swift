import Foundation

public final class ClaudeDesktopProvider: AgentProvider, @unchecked Sendable {
    public let id: ProviderID = .claude
    private let homeDirectory: URL
    private let lock = NSLock()
    private var sessions: [String: AgentSession] = [:]
    private var onUpdate: (@Sendable ([AgentSession]) -> Void)?

    public var setupStatus: ProviderSetupStatus {
        ProviderInstaller.isClaudeHooksInstalled(homeDirectory: homeDirectory) ? .installed : .notInstalled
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
        guard event.provider == .claude else { return }

        lock.lock()
        let fullID = "claude:\(event.sessionId)"
        if event.state.lowercased() == "deleted" {
            sessions.removeValue(forKey: fullID)
        } else {
            let mappedState = Self.mapState(event.state)
            let existing = sessions[fullID]
            let title = event.title ?? existing?.title ?? "Claude \(String(event.sessionId.prefix(8)))"
            let unread = (mappedState == .done || mappedState == .needsInput || mappedState == .aborted)

            sessions[fullID] = AgentSession(
                id: fullID,
                provider: .claude,
                nativeSessionId: event.sessionId,
                title: title,
                state: mappedState,
                unread: unread,
                updatedAt: Date(),
                deepLinkURL: event.deepLink.flatMap(URL.init(string:)),
                workingDirectory: event.cwd ?? existing?.workingDirectory
            )
        }
        let snapshot = Array(sessions.values)
        let callback = onUpdate
        lock.unlock()

        callback?(snapshot)
    }

    public func focus(session: AgentSession) {
        DesktopAppFocuser.focusApp(
            bundleIdentifiers: ["com.anthropic.claudefordesktop"],
            appNames: ["Claude"]
        )
    }

    private static func mapState(_ raw: String) -> SessionState {
        switch raw.lowercased() {
        case "generating", "running", "userpromptsubmit": return .generating
        case "needsinput", "needs_input", "permission", "permissionrequest", "notification": return .needsInput
        case "done", "stop", "completed": return .done
        case "aborted", "error": return .aborted
        default: return .bound
        }
    }
}
