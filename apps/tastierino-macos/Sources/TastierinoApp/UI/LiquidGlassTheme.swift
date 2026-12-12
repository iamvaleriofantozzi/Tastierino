import SwiftUI
import TastierinoCore

// MARK: - Apple Fluid Motion

enum LiquidMotion {
    static let snappy = Animation.spring(response: 0.28, dampingFraction: 1.0)
    static let interactive = Animation.spring(response: 0.22, dampingFraction: 0.9)
}

// MARK: - Native Liquid Glass Button Helper (macOS 26+ with clean fallback)

extension View {
    @ViewBuilder
    func appleGlassButton(prominent: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            if prominent {
                self.buttonStyle(.glassProminent)
            } else {
                self.buttonStyle(.glass)
            }
        } else {
            if prominent {
                self.buttonStyle(.borderedProminent)
            } else {
                self.buttonStyle(.bordered)
            }
        }
    }
}

// MARK: - Clean Apple Settings Group Card (Single-layer, high legibility)

struct AppleSettingsGroup<Content: View>: View {
    let title: String?
    let footer: String?
    @ViewBuilder let content: Content

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    init(
        _ title: String? = nil,
        footer: String? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.footer = footer
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let title {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }

            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.08),
                        lineWidth: 0.75
                    )
            )

            if let footer {
                Text(footer)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
        }
    }

    @ViewBuilder
    private var cardBackground: some View {
        if reduceTransparency {
            Color(nsColor: .controlBackgroundColor)
        } else {
            Color(nsColor: .controlBackgroundColor)
                .opacity(colorScheme == .dark ? 0.55 : 0.78)
        }
    }
}

// MARK: - Consistent Settings Row & Divider

struct AppleSettingsRow<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder let trailing: Trailing

    init(
        _ title: String,
        subtitle: String? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(.primary)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 16)

            trailing
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }
}

struct AppleRowDivider: View {
    var inset: CGFloat = 14

    var body: some View {
        Divider()
            .padding(.leading, inset)
    }
}

// MARK: - Subtle Apple Settings Page Header

struct ApplePageHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.title2.weight(.semibold))
                .tracking(-0.3)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 4)
    }
}

// MARK: - Sidebar Icon Badge (macOS System Settings style)

struct AppleSidebarBadge: View {
    let systemName: String
    let color: Color

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                .fill(color.gradient)
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: 20, height: 20)
    }
}

// MARK: - Crisp Diffused LED Indicator

struct LiquidLEDOrb: View {
    let style: LEDStateStyle
    var size: CGFloat = 10

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private var isOff: Bool {
        style.mode == .off
    }

    private var baseColor: Color {
        if isOff {
            return Color.primary.opacity(colorScheme == .dark ? 0.18 : 0.14)
        }
        let c = style.effectiveColor
        return Color(
            red: Double(c.r) / 255.0,
            green: Double(c.g) / 255.0,
            blue: Double(c.b) / 255.0
        )
    }

    private var breathingPeriod: Double? {
        if case .breath(let periodMs, _) = style.mode {
            return max(Double(periodMs) / 1000.0, 0.5)
        }
        return nil
    }

    var body: some View {
        if let period = breathingPeriod, !reduceMotion {
            TimelineView(.periodic(from: .now, by: 0.05)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let wave = 0.5 * (1.0 + sin((2.0 * .pi / period) * t))
                let intensity = 0.35 + 0.65 * wave
                orb(intensity: intensity)
            }
        } else {
            orb(intensity: isOff ? 0.0 : 1.0)
        }
    }

    private func orb(intensity: Double) -> some View {
        ZStack {
            if !isOff {
                Circle()
                    .fill(baseColor.opacity(0.32 * intensity))
                    .frame(width: size * 1.8, height: size * 1.8)
                    .blur(radius: size * 0.28)
            }
            Circle()
                .fill(isOff ? baseColor : baseColor.opacity(max(0.45, intensity)))
                .frame(width: size, height: size)
                .overlay(
                    Circle()
                        .strokeBorder(
                            isOff ? Color.primary.opacity(0.12) : Color.white.opacity(0.35 * intensity),
                            lineWidth: 0.5
                        )
                )
        }
        .frame(width: size * 1.8, height: size * 1.8)
    }
}

// MARK: - Helpers

extension TastierinoCore.RGBColor {
    var swiftUIColor: Color {
        Color(
            red: Double(r) / 255.0,
            green: Double(g) / 255.0,
            blue: Double(b) / 255.0
        )
    }
}

extension ProviderID {
    var accentColor: Color {
        switch self {
        case .codex: return .indigo
        case .antigravity: return .blue
        case .opencode: return .teal
        case .claude: return .orange
        }
    }
}
