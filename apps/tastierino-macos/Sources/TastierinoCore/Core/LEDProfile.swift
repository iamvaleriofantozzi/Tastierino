import Foundation

public struct RGBColor: Codable, Equatable, Sendable {
    public var r: UInt8
    public var g: UInt8
    public var b: UInt8

    public init(_ r: UInt8, _ g: UInt8, _ b: UInt8) {
        self.r = r
        self.g = g
        self.b = b
    }

    public static let black = RGBColor(0, 0, 0)
}

public enum LEDAnimationMode: Codable, Equatable, Sendable {
    case off
    case solid
    case breath(periodMs: UInt16, minDivisor: UInt8)
}

public struct LEDStateStyle: Codable, Equatable, Sendable {
    public var color: RGBColor
    public var mode: LEDAnimationMode
    public var brightness: UInt8

    public init(color: RGBColor, mode: LEDAnimationMode, brightness: UInt8 = 255) {
        self.color = color
        self.mode = mode
        self.brightness = brightness
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.color = try c.decode(RGBColor.self, forKey: .color)
        self.mode = try c.decode(LEDAnimationMode.self, forKey: .mode)
        self.brightness = try c.decodeIfPresent(UInt8.self, forKey: .brightness) ?? 255
    }

    public var effectiveColor: RGBColor {
        guard mode != .off else { return .black }
        let scale = Double(brightness) / 255.0
        return RGBColor(
            UInt8((Double(color.r) * scale).rounded()),
            UInt8((Double(color.g) * scale).rounded()),
            UInt8((Double(color.b) * scale).rounded())
        )
    }
}

public struct NamedCustomProfile: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    public var profile: LEDProfile

    public init(id: UUID = UUID(), name: String, profile: LEDProfile) {
        self.id = id
        self.name = name
        self.profile = profile
    }
}

public enum LEDProfileID: String, Codable, CaseIterable, Sendable, Identifiable {
    case codexClassic
    case nightFocus
    case highContrastNeon
    case custom

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .codexClassic: return "Codex Classic"
        case .nightFocus: return "Night / Focus"
        case .highContrastNeon: return "High Contrast / Neon"
        case .custom: return "Custom"
        }
    }
}

public struct LEDProfile: Codable, Equatable, Sendable {
    public var id: LEDProfileID
    public var bound: LEDStateStyle
    public var generating: LEDStateStyle
    public var needsInput: LEDStateStyle
    public var done: LEDStateStyle
    public var aborted: LEDStateStyle

    public init(
        id: LEDProfileID,
        bound: LEDStateStyle,
        generating: LEDStateStyle,
        needsInput: LEDStateStyle,
        done: LEDStateStyle,
        aborted: LEDStateStyle
    ) {
        self.id = id
        self.bound = bound
        self.generating = generating
        self.needsInput = needsInput
        self.done = done
        self.aborted = aborted
    }

    public func style(for state: SessionState) -> LEDStateStyle {
        switch state {
        case .free: return LEDStateStyle(color: .black, mode: .off)
        case .bound: return bound
        case .generating: return generating
        case .needsInput: return needsInput
        case .done: return done
        case .aborted: return aborted
        }
    }

    public static func preset(for id: LEDProfileID) -> LEDProfile {
        switch id {
        case .codexClassic: return .codexClassic
        case .nightFocus: return .nightFocus
        case .highContrastNeon: return .highContrastNeon
        case .custom: return .codexClassic
        }
    }

    public static let codexClassic = LEDProfile(
        id: .codexClassic,
        bound: LEDStateStyle(color: .black, mode: .off),
        generating: LEDStateStyle(color: RGBColor(0, 180, 255), mode: .breath(periodMs: 1500, minDivisor: 8)),
        needsInput: LEDStateStyle(color: RGBColor(255, 140, 0), mode: .breath(periodMs: 800, minDivisor: 8)),
        done: LEDStateStyle(color: RGBColor(0, 200, 0), mode: .breath(periodMs: 2000, minDivisor: 8)),
        aborted: LEDStateStyle(color: RGBColor(220, 0, 0), mode: .solid)
    )

    public static let nightFocus = LEDProfile(
        id: .nightFocus,
        bound: LEDStateStyle(color: .black, mode: .off),
        generating: LEDStateStyle(color: RGBColor(100, 60, 220), mode: .breath(periodMs: 1800, minDivisor: 8)),
        needsInput: LEDStateStyle(color: RGBColor(255, 120, 40), mode: .breath(periodMs: 900, minDivisor: 8)),
        done: LEDStateStyle(color: RGBColor(0, 140, 90), mode: .breath(periodMs: 2200, minDivisor: 8)),
        aborted: LEDStateStyle(color: RGBColor(180, 30, 30), mode: .solid)
    )

    public static let highContrastNeon = LEDProfile(
        id: .highContrastNeon,
        bound: LEDStateStyle(color: .black, mode: .off),
        generating: LEDStateStyle(color: RGBColor(0, 255, 255), mode: .breath(periodMs: 1200, minDivisor: 8)),
        needsInput: LEDStateStyle(color: RGBColor(255, 180, 0), mode: .breath(periodMs: 650, minDivisor: 8)),
        done: LEDStateStyle(color: RGBColor(40, 255, 0), mode: .breath(periodMs: 1600, minDivisor: 8)),
        aborted: LEDStateStyle(color: RGBColor(255, 0, 40), mode: .solid)
    )
}
