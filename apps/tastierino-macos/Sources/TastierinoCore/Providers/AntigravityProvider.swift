import Foundation
import SQLite3

public final class AntigravityProvider: AgentProvider, @unchecked Sendable {
    public let id: ProviderID = .antigravity
    public var setupStatus: ProviderSetupStatus { .automaticReady }

    private let baseDir: URL
    private let queue = DispatchQueue(label: "com.tastierino.provider.antigravity", qos: .utility)
    private let maxSessionAge: TimeInterval = 3600
    private var startedAt = Date()
    private var watcher: FSEventsWatcher?
    private var onUpdate: (@Sendable ([AgentSession]) -> Void)?

    private struct SummaryRow {
        let title: String
        let status: String
        let notFullyIdle: Bool
        let isSubagent: Bool
    }

    public init(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.baseDir = homeDirectory.appendingPathComponent(".gemini/antigravity", isDirectory: true)
    }

    public func start(onUpdate: @escaping @Sendable ([AgentSession]) -> Void) {
        self.onUpdate = onUpdate
        self.startedAt = Date()
        let brainDir = baseDir.appendingPathComponent("brain", isDirectory: true).path
        let pathsToWatch = [baseDir.path, brainDir]

        watcher = FSEventsWatcher(paths: pathsToWatch, latency: 0.15) { [weak self] in
            self?.refresh()
        }
        watcher?.start()
        refresh()
    }

    public func stop() {
        watcher?.stop()
        watcher = nil
    }

    public func focus(session: AgentSession) {
        let bundleIDs = ["com.google.antigravity", "com.google.antigravity.ide"]
        let appNames = ["Antigravity", "Antigravity IDE"]
        DesktopAppFocuser.focusApp(
            bundleIdentifiers: bundleIDs,
            appNames: appNames
        )
        DesktopAppFocuser.selectConversationByTitle(
            bundleIdentifiers: bundleIDs,
            appNames: appNames,
            title: session.title,
            prefix: "Conversation: "
        )
    }

    private func refresh() {
        queue.async { [weak self] in
            guard let self else { return }
            let sessions = self.scanSessions()
            self.onUpdate?(sessions)
        }
    }

    private func scanSessions() -> [AgentSession] {
        let brainDir = baseDir.appendingPathComponent("brain", isDirectory: true)
        guard FileManager.default.fileExists(atPath: brainDir.path) else {
            return []
        }

        let summariesByID = loadConversationSummaries()
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: brainDir,
            includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var transcripts: [(String, URL, Date)] = []
        for entry in entries {
            let convID = entry.lastPathComponent
            if summariesByID[convID]?.isSubagent == true {
                continue
            }
            let transcriptURL = entry
                .appendingPathComponent(".system_generated/logs/transcript.jsonl", isDirectory: false)
            guard FileManager.default.fileExists(atPath: transcriptURL.path) else { continue }
            let values = try? transcriptURL.resourceValues(forKeys: [.contentModificationDateKey])
            let modDate = values?.contentModificationDate ?? .distantPast
            transcripts.append((convID, transcriptURL, modDate))
        }

        transcripts.sort { $0.2 > $1.2 }

        var results: [AgentSession] = []
        let now = Date()
        for (convID, transcriptURL, modDate) in transcripts.prefix(12) {
            let summary = summariesByID[convID]
            var (state, unread) = resolveState(transcriptURL: transcriptURL, summary: summary)
            let isActivelyWorking = (state == .generating || state == .needsInput)
            if !isActivelyWorking && now.timeIntervalSince(modDate) > maxSessionAge {
                continue
            }
            if state == .done && modDate < startedAt {
                state = .bound
                unread = false
            }
            let rawTitle = summary?.title.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let title = rawTitle.isEmpty ? "Antigravity \(String(convID.prefix(8)))" : rawTitle

            results.append(
                AgentSession(
                    id: "antigravity:\(convID)",
                    provider: .antigravity,
                    nativeSessionId: convID,
                    title: title,
                    state: state,
                    unread: unread,
                    updatedAt: modDate
                )
            )
        }

        return results
    }

    private func loadConversationSummaries() -> [String: SummaryRow] {
        let dbURL = baseDir.appendingPathComponent("conversation_summaries.db")
        guard FileManager.default.fileExists(atPath: dbURL.path) else { return [:] }

        var db: OpaquePointer?
        guard sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db else {
            return [:]
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 200)

        var rows: [String: SummaryRow] = [:]
        let query = """
        SELECT conversation_id, title, status, not_fully_idle, parent_conversation_id
        FROM conversation_summaries;
        """
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, query, -1, &stmt, nil) == SQLITE_OK, let stmt {
            defer { sqlite3_finalize(stmt) }
            while sqlite3_step(stmt) == SQLITE_ROW {
                guard let idPtr = sqlite3_column_text(stmt, 0) else { continue }
                let id = String(cString: idPtr)
                let title = sqlite3_column_text(stmt, 1).map { String(cString: $0) } ?? ""
                let status = sqlite3_column_text(stmt, 2).map { String(cString: $0) } ?? ""
                let notFullyIdle = sqlite3_column_int(stmt, 3) != 0
                let parentID = sqlite3_column_text(stmt, 4).map { String(cString: $0) } ?? ""
                rows[id] = SummaryRow(
                    title: title,
                    status: status,
                    notFullyIdle: notFullyIdle,
                    isSubagent: !parentID.isEmpty
                )
            }
        }
        return rows
    }

    private func resolveState(transcriptURL: URL, summary: SummaryRow?) -> (SessionState, Bool) {
        if let summary {
            let upperStatus = summary.status.uppercased()
            if upperStatus.contains("WAITING") || upperStatus.contains("NEEDS_INPUT") || upperStatus.contains("APPROVAL") {
                return (.needsInput, true)
            }
            if upperStatus.contains("ERROR") || upperStatus.contains("FAILED") || upperStatus.contains("ABORT") {
                return (.aborted, true)
            }
            if upperStatus.contains("RUNNING") || summary.notFullyIdle {
                return (.generating, false)
            }
        }

        return parseTranscriptState(url: transcriptURL)
    }

    private func parseTranscriptState(url: URL) -> (SessionState, Bool) {
        guard let handle = try? FileHandle(forReadingFrom: url) else {
            return (.bound, false)
        }
        defer { try? handle.close() }

        let fileSize = (try? handle.seekToEnd()) ?? 0
        let readSize: UInt64 = min(fileSize, 32_768)
        try? handle.seek(toOffset: fileSize - readSize)
        guard let data = try? handle.readToEnd(),
              let text = String(data: data, encoding: .utf8) else {
            return (.bound, false)
        }

        let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        guard let lastLine = lines.last,
              let lineData = lastLine.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any] else {
            return (.bound, false)
        }

        let source = (obj["source"] as? String ?? "").uppercased()
        let type = (obj["type"] as? String ?? "").uppercased()
        let status = (obj["status"] as? String ?? "").uppercased()
        let toolCalls = obj["tool_calls"] as? [[String: Any]] ?? []

        if toolCalls.contains(where: { ($0["name"] as? String)?.lowercased() == "ask_question" }) {
            return (.needsInput, true)
        }
        if status.contains("ERROR") || status.contains("FAILED") || status.contains("CANCEL") {
            return (.aborted, true)
        }
        if source == "USER_EXPLICIT" || type == "USER_INPUT" || !toolCalls.isEmpty || status == "RUNNING" {
            return (.generating, false)
        }
        if source == "MODEL" && type == "PLANNER_RESPONSE" && status == "DONE" {
            return (.done, true)
        }
        return (.bound, false)
    }
}
