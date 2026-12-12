import Foundation
import Combine

public enum EncoderModifier: String, Codable, CaseIterable, Sendable, Identifiable {
    case command
    case option
    case control
    case shift

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .command: return "⌘ Command"
        case .option: return "⌥ Option"
        case .control: return "⌃ Control"
        case .shift: return "⇧ Shift"
        }
    }

    public var shortSymbol: String {
        switch self {
        case .command: return "⌘"
        case .option: return "⌥"
        case .control: return "⌃"
        case .shift: return "⇧"
        }
    }
}

public enum VoiceTriggerMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case toggle
    case hold

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .toggle: return "Toggle (premi / premi)"
        case .hold: return "Hold (tieni premuto)"
        }
    }
}

public struct VoiceShortcut: Codable, Equatable, Sendable {
    public var keyCode: UInt16
    public var modifiers: [EncoderModifier]
    public var mode: VoiceTriggerMode

    public init(keyCode: UInt16, modifiers: [EncoderModifier], mode: VoiceTriggerMode = .toggle) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.mode = mode
    }

    public static let defaultShortcut = VoiceShortcut(keyCode: 46, modifiers: [.control], mode: .toggle) // ⌃M

    public static var defaultPerProvider: [ProviderID: VoiceShortcut] {
        [
            .antigravity: VoiceShortcut(keyCode: 46, modifiers: [.control], mode: .toggle),            // ⌃M
            .codex: VoiceShortcut(keyCode: 2, modifiers: [.control, .shift], mode: .toggle),          // ⌃⇧D
            .claude: VoiceShortcut(keyCode: 57, modifiers: [], mode: .toggle),                        // ⇪ Caps Lock
            .opencode: VoiceShortcut(keyCode: 46, modifiers: [.control], mode: .toggle)               // ⌃M
        ]
    }

    public var displayString: String {
        let mods = modifiers.map(\.shortSymbol).joined()
        return "\(mods)\(Self.keyName(for: keyCode))"
    }

    public static func keyName(for keyCode: UInt16) -> String {
        switch keyCode {
        case 46: return "M"
        case 49: return "Space"
        case 9: return "V"
        case 2: return "D"
        case 15: return "R"
        case 36: return "Return"
        case 57: return "⇪ Caps Lock"
        default: return "Key(\(keyCode))"
        }
    }
}

public struct AppConfig: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var enabledProviders: Set<ProviderID>
    public var slotModes: [SlotAssignmentMode]
    public var activeLEDProfileID: LEDProfileID
    public var customLEDProfile: LEDProfile
    public var customProfiles: [NamedCustomProfile]
    public var selectedCustomProfileID: UUID?
    public var globalBrightness: UInt8
    public var notificationsEnabled: Bool
    public var encoderReasoningModifier: EncoderModifier
    public var encoderReasoningEnabled: Bool
    public var localServerPort: UInt16
    public var launchAtLogin: Bool
    public var debugLoggingEnabled: Bool
    public var voiceShortcuts: [ProviderID: VoiceShortcut]
    public var voiceAutoSendDelay: TimeInterval

    public init(
        schemaVersion: Int = 1,
        enabledProviders: Set<ProviderID> = Set(ProviderID.allCases),
        slotModes: [SlotAssignmentMode] = [.dynamic, .dynamic, .dynamic],
        activeLEDProfileID: LEDProfileID = .codexClassic,
        customLEDProfile: LEDProfile = .codexClassic,
        customProfiles: [NamedCustomProfile] = [],
        selectedCustomProfileID: UUID? = nil,
        globalBrightness: UInt8 = 255,
        notificationsEnabled: Bool = true,
        encoderReasoningModifier: EncoderModifier = .command,
        encoderReasoningEnabled: Bool = true,
        localServerPort: UInt16 = 47321,
        launchAtLogin: Bool = false,
        debugLoggingEnabled: Bool = false,
        voiceShortcuts: [ProviderID: VoiceShortcut] = VoiceShortcut.defaultPerProvider,
        voiceAutoSendDelay: TimeInterval = 3.0
    ) {
        self.schemaVersion = schemaVersion
        self.enabledProviders = enabledProviders
        self.slotModes = Self.normalizedSlotModes(slotModes)
        self.activeLEDProfileID = activeLEDProfileID
        self.customLEDProfile = customLEDProfile
        self.customProfiles = customProfiles
        self.selectedCustomProfileID = selectedCustomProfileID
        self.globalBrightness = globalBrightness
        self.notificationsEnabled = notificationsEnabled
        self.encoderReasoningModifier = encoderReasoningModifier
        self.encoderReasoningEnabled = encoderReasoningEnabled
        self.localServerPort = localServerPort
        self.launchAtLogin = launchAtLogin
        self.debugLoggingEnabled = debugLoggingEnabled
        self.voiceShortcuts = voiceShortcuts
        self.voiceAutoSendDelay = voiceAutoSendDelay
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppConfig.default
        self.schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? d.schemaVersion
        self.enabledProviders = try c.decodeIfPresent(Set<ProviderID>.self, forKey: .enabledProviders) ?? d.enabledProviders
        let rawModes = try c.decodeIfPresent([SlotAssignmentMode].self, forKey: .slotModes) ?? d.slotModes
        self.slotModes = Self.normalizedSlotModes(rawModes)
        self.activeLEDProfileID = try c.decodeIfPresent(LEDProfileID.self, forKey: .activeLEDProfileID) ?? d.activeLEDProfileID
        self.customLEDProfile = try c.decodeIfPresent(LEDProfile.self, forKey: .customLEDProfile) ?? d.customLEDProfile
        self.customProfiles = try c.decodeIfPresent([NamedCustomProfile].self, forKey: .customProfiles) ?? d.customProfiles
        self.selectedCustomProfileID = try c.decodeIfPresent(UUID.self, forKey: .selectedCustomProfileID) ?? d.selectedCustomProfileID
        self.globalBrightness = try c.decodeIfPresent(UInt8.self, forKey: .globalBrightness) ?? d.globalBrightness
        self.notificationsEnabled = try c.decodeIfPresent(Bool.self, forKey: .notificationsEnabled) ?? d.notificationsEnabled
        self.encoderReasoningModifier = try c.decodeIfPresent(EncoderModifier.self, forKey: .encoderReasoningModifier) ?? d.encoderReasoningModifier
        self.encoderReasoningEnabled = try c.decodeIfPresent(Bool.self, forKey: .encoderReasoningEnabled) ?? d.encoderReasoningEnabled
        self.localServerPort = try c.decodeIfPresent(UInt16.self, forKey: .localServerPort) ?? d.localServerPort
        self.launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? d.launchAtLogin
        self.debugLoggingEnabled = try c.decodeIfPresent(Bool.self, forKey: .debugLoggingEnabled) ?? d.debugLoggingEnabled
        self.voiceShortcuts = try c.decodeIfPresent([ProviderID: VoiceShortcut].self, forKey: .voiceShortcuts) ?? d.voiceShortcuts
        self.voiceAutoSendDelay = try c.decodeIfPresent(TimeInterval.self, forKey: .voiceAutoSendDelay) ?? d.voiceAutoSendDelay
    }

    public static let `default` = AppConfig()

    public var resolvedLEDProfile: LEDProfile {
        switch activeLEDProfileID {
        case .codexClassic: return .codexClassic
        case .nightFocus: return .nightFocus
        case .highContrastNeon: return .highContrastNeon
        case .custom:
            if let selectedID = selectedCustomProfileID,
               let match = customProfiles.first(where: { $0.id == selectedID }) {
                return match.profile
            }
            return customLEDProfile
        }
    }

    public static func normalizedSlotModes(_ modes: [SlotAssignmentMode]) -> [SlotAssignmentMode] {
        if modes.count == 3 {
            return modes
        }
        var result = Array(modes.prefix(3))
        while result.count < 3 {
            result.append(.dynamic)
        }
        return result
    }

    public mutating func normalize() {
        slotModes = Self.normalizedSlotModes(slotModes)
        if schemaVersion < 1 {
            schemaVersion = 1
        }
        if localServerPort == 0 {
            localServerPort = 47321
        }
    }
}

@MainActor
public final class ConfigStore: ObservableObject {
    @Published public var config: AppConfig {
        didSet {
            var normalized = config
            normalized.normalize()
            if normalized != config {
                config = normalized
                return
            }
            save()
        }
    }

    public let fileURL: URL

    nonisolated public static var defaultURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("Tastierino", isDirectory: true)
            .appendingPathComponent("config.json", isDirectory: false)
    }

    public init(fileURL: URL = ConfigStore.defaultURL) {
        self.fileURL = fileURL
        self.config = Self.loadOrCreate(at: fileURL)
    }

    private static func loadOrCreate(at url: URL) -> AppConfig {
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) {
            do {
                let data = try Data(contentsOf: url)
                var decoded = try JSONDecoder().decode(AppConfig.self, from: data)
                decoded.normalize()
                return decoded
            } catch {
                let corruptURL = url.appendingPathExtension("corrupt")
                try? fm.removeItem(at: corruptURL)
                try? fm.moveItem(at: url, to: corruptURL)
                let fallback = AppConfig.default
                Self.write(fallback, to: url)
                return fallback
            }
        } else {
            let initial = AppConfig.default
            Self.write(initial, to: url)
            return initial
        }
    }

    public func save() {
        Self.write(config, to: fileURL)
    }

    private static func write(_ config: AppConfig, to url: URL) {
        let fm = FileManager.default
        let dir = url.deletingLastPathComponent()
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(config) {
            try? data.write(to: url, options: .atomic)
        }
    }
}
