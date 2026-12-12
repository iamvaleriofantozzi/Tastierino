import Foundation
import AppKit
import SQLite3

public final class CodexProvider: AgentProvider, @unchecked Sendable {
    public let id: ProviderID = .codex
    public var setupStatus: ProviderSetupStatus { .automaticReady }

    private let codexDir: URL
    private let queue = DispatchQueue(label: "com.tastierino.provider.codex", qos: .utility)
    private let maxSessionAge: TimeInterval = 3600
    private var startedAt = Date()
    private var watcher: FSEventsWatcher?
    private var onUpdate: (@Sendable ([AgentSession]) -> Void)?

    private struct CatalogRow {
        let threadID: String
        let title: String
        let updatedAt: Date
        let cwd: String?
    }

    public init(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.codexDir = homeDirectory.appendingPathComponent(".codex", isDirectory: true)
    }

    public func start(onUpdate: @escaping @Sendable ([AgentSession]) -> Void) {
        self.onUpdate = onUpdate
        self.startedAt = Date()
        let sessionsDir = codexDir.appendingPathComponent("sessions", isDirectory: true).path
        let sqliteDir = codexDir.appendingPathComponent("sqlite", isDirectory: true).path
        let pathsToWatch = [codexDir.path, sessionsDir, sqliteDir]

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
        if let url = URL(string: "codex://threads/\(session.nativeSessionId)") {
            DispatchQueue.main.async {
                if NSWorkspace.shared.open(url) {
                    return
                }
                DesktopAppFocuser.focusApp(
                    bundleIdentifiers: ["com.openai.codex", "com.openai.codex.desktop"],
                    appNames: ["Codex"]
                )
            }
            return
        }
        DesktopAppFocuser.focusApp(
            bundleIdentifiers: ["com.openai.codex", "com.openai.codex.desktop"],
            appNames: ["Codex"]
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
        let archivedIDs = loadArchivedThreadIDs()
        let (activeTurnIDs, catalogByID) = loadCodexSQLiteState()
        let now = Date()

        var byNativeID: [String: AgentSession] = [:]

        // 1. Active turns from codex.db (real-time thinking/generating)
        for threadID in activeTurnIDs {
            if archivedIDs.contains(threadID) { continue }
            let catalog = catalogByID[threadID]
            let title = catalog?.title.isEmpty == false ? catalog!.title : "Codex \(String(threadID.prefix(8)))"
            byNativeID[threadID] = AgentSession(
                id: "codex:\(threadID)",
                provider: .codex,
                nativeSessionId: threadID,
                title: title,
                state: .generating,
                unread: false,
                updatedAt: now,
                workingDirectory: catalog?.cwd
            )
        }

        // 2. Recent JSONL sessions
        let sessionsDir = codexDir.appendingPathComponent("sessions", isDirectory: true)
        if FileManager.default.fileExists(atPath: sessionsDir.path),
           let enumerator = FileManager.default.enumerator(
               at: sessionsDir,
               includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
               options: [.skipsHiddenFiles]
           ) {
            var jsonlFiles: [(URL, Date)] = []
            for case let fileURL as URL in enumerator {
                guard fileURL.pathExtension == "jsonl" else { continue }
                let values = try? fileURL.resourceValues(forKeys: [.contentModificationDateKey])
                let modDate = values?.contentModificationDate ?? .distantPast
                jsonlFiles.append((fileURL, modDate))
            }
            jsonlFiles.sort { $0.1 > $1.1 }

            for (fileURL, modDate) in jsonlFiles.prefix(12) {
                let nativeID = fileURL.deletingPathExtension().lastPathComponent
                if archivedIDs.contains(nativeID) { continue }
                if var parsed = parseSessionTail(fileURL: fileURL, nativeID: nativeID, fallbackDate: modDate) {
                    if let active = byNativeID[nativeID] {
                        parsed.state = active.state
                        parsed.unread = false
                        parsed.title = active.title
                    }
                    let isActivelyWorking = (parsed.state == .generating || parsed.state == .needsInput)
                    if !isActivelyWorking && now.timeIntervalSince(modDate) > maxSessionAge {
                        continue
                    }
                    if parsed.state == .done && modDate < startedAt {
                        parsed.state = .bound
                        parsed.unread = false
                    }
                    byNativeID[nativeID] = parsed
                }
            }
        }

        return Array(byNativeID.values).sorted { $0.updatedAt > $1.updatedAt }
    }

    private func loadCodexSQLiteState() -> (Set<String>, [String: CatalogRow]) {
        let dbURL = codexDir.appendingPathComponent("sqlite/codex.db")
        guard FileManager.default.fileExists(atPath: dbURL.path) else { return ([], [:]) }

        var db: OpaquePointer?
        guard sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db else {
            return ([], [:])
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 200)

        var activeIDs: Set<String> = []
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, "SELECT thread_id FROM active_chat_turns;", -1, &stmt, nil) == SQLITE_OK, let stmt {
            defer { sqlite3_finalize(stmt) }
            while sqlite3_step(stmt) == SQLITE_ROW {
                if let ptr = sqlite3_column_text(stmt, 0) {
                    activeIDs.insert(String(cString: ptr))
                }
            }
        }

        var catalog: [String: CatalogRow] = [:]
        var catStmt: OpaquePointer?
        let catQuery = """
        SELECT thread_id, display_title, source_updated_at, cwd
        FROM local_thread_catalog
        ORDER BY source_updated_at DESC
        LIMIT 30;
        """
        if sqlite3_prepare_v2(db, catQuery, -1, &catStmt, nil) == SQLITE_OK, let catStmt {
            defer { sqlite3_finalize(catStmt) }
            while sqlite3_step(catStmt) == SQLITE_ROW {
                guard let idPtr = sqlite3_column_text(catStmt, 0) else { continue }
                let id = String(cString: idPtr)
                let title = sqlite3_column_text(catStmt, 1).map { String(cString: $0) } ?? ""
                let updatedRaw = sqlite3_column_double(catStmt, 2)
                let updatedDate = updatedRaw > 1_000_000_000_000
                    ? Date(timeIntervalSince1970: updatedRaw / 1000.0)
                    : Date(timeIntervalSince1970: updatedRaw)
                let cwd = sqlite3_column_text(catStmt, 3).map { String(cString: $0) }
                catalog[id] = CatalogRow(threadID: id, title: title, updatedAt: updatedDate, cwd: cwd)
            }
        }

        return (activeIDs, catalog)
    }

    private func loadArchivedThreadIDs() -> Set<String> {
        let dbURL = codexDir.appendingPathComponent(".codex-global-state.sqlite")
        guard FileManager.default.fileExists(atPath: dbURL.path) else { return [] }

        var db: OpaquePointer?
        guard sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db else {
            return []
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 200)

        var archived: Set<String> = []
        let query = "SELECT id FROM threads WHERE archived = 1;"
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, query, -1, &stmt, nil) == SQLITE_OK, let stmt {
            defer { sqlite3_finalize(stmt) }
            while sqlite3_step(stmt) == SQLITE_ROW {
                if let cStr = sqlite3_column_text(stmt, 0) {
                    archived.insert(String(cString: cStr))
                }
            }
        }
        return archived
    }

    private func parseSessionTail(fileURL: URL, nativeID: String, fallbackDate: Date) -> AgentSession? {
        guard let handle = try? FileHandle(forReadingFrom: fileURL) else { return nil }
        defer { try? handle.close() }

        let fileSize = (try? handle.seekToEnd()) ?? 0
        let readSize: UInt64 = min(fileSize, 32_768)
        try? handle.seek(toOffset: fileSize - readSize)
        guard let data = try? handle.readToEnd(),
              let text = String(data: data, encoding: .utf8) else {
            return nil
        }

        let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        var state: SessionState = .bound
        var title = nativeID
        var unread = false

        for line in lines.suffix(40) {
            guard let lineData = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any] else {
                continue
            }
            if let t = obj["title"] as? String, !t.isEmpty {
                title = t
            }
            let typeStr = (obj["type"] as? String ?? "").lowercased()
            let payload = obj["payload"] as? [String: Any]
            let payloadType = (payload?["type"] as? String ?? "").lowercased()
            let combined = "\(typeStr) \(payloadType)"

            if combined.contains("approval") || combined.contains("permission") || combined.contains("request_user_input") {
                state = .needsInput
                unread = true
            } else if combined.contains("turn_aborted") || combined.contains("error") {
                state = .aborted
                unread = true
            } else if combined.contains("task_complete") || combined.contains("turn_complete") || combined.contains("agent_message") {
                state = .done
                unread = true
            } else if combined.contains("task_started") || combined.contains("turn_started") || combined.contains("user_message") || combined.contains("reasoning") {
                state = .generating
                unread = false
            }
        }

        return AgentSession(
            id: "codex:\(nativeID)",
            provider: .codex,
            nativeSessionId: nativeID,
            title: title,
            state: state,
            unread: unread,
            updatedAt: fallbackDate
        )
    }
}
