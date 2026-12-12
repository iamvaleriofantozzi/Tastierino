import Foundation

public enum ProviderID: String, Codable, CaseIterable, Sendable, Identifiable {
    case codex
    case opencode
    case claude
    case antigravity

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .codex: return "Codex"
        case .opencode: return "OpenCode"
        case .claude: return "Claude Desktop"
        case .antigravity: return "Antigravity"
        }
    }

    public var sfSymbol: String {
        switch self {
        case .codex: return "terminal.fill"
        case .opencode: return "chevron.left.forwardslash.chevron.right"
        case .claude: return "sparkles"
        case .antigravity: return "atom"
        }
    }
}

public enum SessionState: String, Codable, CaseIterable, Sendable {
    case free
    case bound
    case generating
    case needsInput
    case done
    case aborted

    public var triggersNotification: Bool {
        self == .needsInput || self == .aborted
    }
}

public struct AgentSession: Identifiable, Equatable, Codable, Sendable {
    public let id: String                  // formato: "<provider>:<nativeSessionId>"
    public let provider: ProviderID
    public let nativeSessionId: String
    public var title: String
    public var state: SessionState
    public var unread: Bool
    public var updatedAt: Date
    public var deepLinkURL: URL?           // es. opencode://session/<id>
    public var workingDirectory: String?

    public init(
        id: String,
        provider: ProviderID,
        nativeSessionId: String,
        title: String,
        state: SessionState,
        unread: Bool = false,
        updatedAt: Date = Date(),
        deepLinkURL: URL? = nil,
        workingDirectory: String? = nil
    ) {
        self.id = id
        self.provider = provider
        self.nativeSessionId = nativeSessionId
        self.title = title
        self.state = state
        self.unread = unread
        self.updatedAt = updatedAt
        self.deepLinkURL = deepLinkURL
        self.workingDirectory = workingDirectory
    }
}

public enum SlotAssignmentMode: Codable, Equatable, Sendable {
    case dynamic
    case pinned(ProviderID)
}

public struct SlotState: Identifiable, Equatable, Sendable {
    public let index: Int                  // 0, 1, 2
    public var mode: SlotAssignmentMode
    public var session: AgentSession?

    public var id: Int { index }

    public var effectiveState: SessionState {
        session?.state ?? .free
    }

    public init(index: Int, mode: SlotAssignmentMode = .dynamic, session: AgentSession? = nil) {
        self.index = index
        self.mode = mode
        self.session = session
    }
}
