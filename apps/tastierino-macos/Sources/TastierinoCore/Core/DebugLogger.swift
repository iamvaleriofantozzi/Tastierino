import Foundation
import os

public enum LogCategory: String, Codable, Sendable {
    case app
    case hid
    case led
    case input
    case provider
    case server
    case orchestrator
    case notify
    case cli
}

public struct LogEntry: Codable, Equatable, Sendable {
    public let timestamp: String
    public let category: LogCategory
    public let message: String

    public init(timestamp: String, category: LogCategory, message: String) {
        self.timestamp = timestamp
        self.category = category
        self.message = message
    }
}

public final class TastierinoLogger: @unchecked Sendable {
    public static let shared = TastierinoLogger()

    private let lock = NSLock()
    private let osLogger = Logger(subsystem: "com.tastierino.macos", category: "debug")
    private var _isEnabled: Bool = false
    private var entries: [LogEntry] = []
    private let maxEntries: Int = 500
    private let maxFileBytes: UInt64 = 2 * 1024 * 1024
    public let logFileURL: URL

    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    public var isEnabled: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _isEnabled
        }
        set {
            lock.lock()
            _isEnabled = newValue
            lock.unlock()
        }
    }

    public init(logFileURL: URL? = nil) {
        if let logFileURL {
            self.logFileURL = logFileURL
        } else {
            let logsDir = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Logs/Tastierino", isDirectory: true)
            self.logFileURL = logsDir.appendingPathComponent("tastierino.log", isDirectory: false)
        }
    }

    public func log(_ category: LogCategory, _ message: String, force: Bool = false) {
        lock.lock()
        let enabled = _isEnabled || force
        guard enabled else {
            lock.unlock()
            return
        }

        let ts = Self.isoFormatter.string(from: Date())
        let entry = LogEntry(timestamp: ts, category: category, message: message)
        entries.append(entry)
        if entries.count > maxEntries {
            entries.removeFirst(entries.count - maxEntries)
        }
        let line = "[\(ts)] [\(category.rawValue.uppercased())] \(message)\n"
        lock.unlock()

        osLogger.debug("[\(category.rawValue, privacy: .public)] \(message, privacy: .public)")
        appendToFile(line)
    }

    public func recentEntries(limit: Int = 100) -> [LogEntry] {
        lock.lock()
        defer { lock.unlock() }
        let clamped = max(1, min(limit, maxEntries))
        return Array(entries.suffix(clamped))
    }

    public func clear() {
        lock.lock()
        entries.removeAll()
        lock.unlock()
        try? "".write(to: logFileURL, atomically: true, encoding: .utf8)
    }

    private func appendToFile(_ line: String) {
        let fm = FileManager.default
        let dir = logFileURL.deletingLastPathComponent()
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)

        if let attrs = try? fm.attributesOfItem(atPath: logFileURL.path),
           let size = attrs[.size] as? UInt64,
           size > maxFileBytes {
            try? "".write(to: logFileURL, atomically: true, encoding: .utf8)
        }

        guard let data = line.data(using: .utf8) else { return }
        if !fm.fileExists(atPath: logFileURL.path) {
            try? data.write(to: logFileURL, options: .atomic)
        } else if let handle = try? FileHandle(forWritingTo: logFileURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        }
    }
}
