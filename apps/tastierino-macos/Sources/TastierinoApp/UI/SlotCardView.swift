import SwiftUI
import TastierinoCore

struct SlotCardView: View {
    let slot: SlotState
    let profile: LEDProfile
    let onFocus: () -> Void
    let onUnbind: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var keyLabel: String {
        switch slot.index {
        case 0: return "F13"
        case 1: return "F14"
        case 2: return "F15"
        default: return "F\(13 + slot.index)"
        }
    }

    private var style: LEDStateStyle {
        profile.style(for: slot.effectiveState)
    }

    private var swiftUIColor: Color {
        switch style.mode {
        case .off:
            return Color.secondary.opacity(0.25)
        case .solid, .breath:
            return Color(
                red: Double(style.color.r) / 255.0,
                green: Double(style.color.g) / 255.0,
                blue: Double(style.color.b) / 255.0
            )
        }
    }

    private var breathingPeriodSeconds: Double? {
        if case .breath(let periodMs, _) = style.mode {
            return max(Double(periodMs) / 1000.0, 0.5)
        }
        return nil
    }

    private var stateLabel: String {
        switch slot.effectiveState {
        case .free: return "Libero"
        case .bound: return "Collegato"
        case .generating: return "In elaborazione…"
        case .needsInput: return "Richiede input"
        case .done: return "Completato"
        case .aborted: return "Interrotto"
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            ledIndicator
                .frame(width: 16, height: 16)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(keyLabel)
                        .font(.caption2.monospaced().weight(.semibold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 4, style: .continuous))

                    if let session = slot.session {
                        Label(session.provider.displayName, systemImage: session.provider.sfSymbol)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Libero")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }

                    if case .pinned = slot.mode {
                        Image(systemName: "pin.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .help("Slot pinnato")
                    }

                    Spacer(minLength: 4)

                    if slot.session?.unread == true {
                        Circle()
                            .fill(Color.accentColor)
                            .frame(width: 6, height: 6)
                    }
                }

                if let session = slot.session {
                    Text(session.title)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text(stateLabel)
                        .font(.caption2)
                        .foregroundStyle(slot.effectiveState.triggersNotification ? .orange : .secondary)
                } else {
                    Text("Nessuna sessione attiva")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }

            if slot.session != nil {
                Button(action: onUnbind) {
                    Image(systemName: "xmark.circle.fill")
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Scollega slot")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .onTapGesture {
            if slot.session != nil {
                onFocus()
            }
        }
    }

    @ViewBuilder
    private var ledIndicator: some View {
        if let period = breathingPeriodSeconds, !reduceMotion {
            TimelineView(.periodic(from: .now, by: 0.05)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let wave = 0.5 * (1.0 + sin((2.0 * .pi / period) * t))
                let opacity = 0.3 + 0.7 * wave
                Circle()
                    .fill(swiftUIColor)
                    .frame(width: 11, height: 11)
                    .opacity(opacity)
                    .shadow(color: swiftUIColor.opacity(0.6 * opacity), radius: 3)
            }
        } else {
            Circle()
                .fill(swiftUIColor)
                .frame(width: 11, height: 11)
                .shadow(color: style.mode == .off ? .clear : swiftUIColor.opacity(0.6), radius: 3)
        }
    }
}
