import SwiftUI
import TastierinoCore

struct SlotCardView: View {
    let slot: SlotState
    let profile: LEDProfile
    let onFocus: () -> Void
    let onUnbind: () -> Void

    @State private var isHovered = false
    @State private var isPressed = false

    private var style: LEDStateStyle {
        profile.style(for: slot.effectiveState)
    }

    private var stateLabel: String {
        switch slot.effectiveState {
        case .free: return "Disponibile"
        case .bound: return "Letto"
        case .generating: return "Al lavoro…"
        case .needsInput: return "Richiede attenzione"
        case .done: return "Completato"
        case .aborted: return "Interrotto"
        }
    }

    private var stateAccentColor: Color {
        switch slot.effectiveState {
        case .needsInput: return .orange
        case .aborted: return .red
        case .done: return .green
        default: return .secondary
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            // Fixed-width aligned LED column
            LiquidLEDOrb(style: style, size: 10)
                .frame(width: 22, height: 22)

            // Clean two-line text stack
            VStack(alignment: .leading, spacing: 2) {
                if let session = slot.session {
                    Text(session.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    HStack(spacing: 4) {
                        Text(session.provider.displayName)
                            .foregroundStyle(.secondary)
                        Text("·")
                            .foregroundStyle(.tertiary)
                        Text(stateLabel)
                            .foregroundStyle(stateAccentColor)

                        if case .pinned = slot.mode {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 8.5))
                                .foregroundStyle(.tertiary)
                                .padding(.leading, 2)
                        }
                    }
                    .font(.caption)
                    .lineLimit(1)
                } else {
                    Text("Tasto \(slot.index + 1)")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                    Text("Disponibile")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer(minLength: 8)

            // Fixed trailing slot for unread dot or hover dismiss
            ZStack {
                if slot.session != nil && isHovered {
                    Button(action: onUnbind) {
                        Image(systemName: "xmark")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 20, height: 20)
                            .background(Color.primary.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Scollega")
                } else if slot.session?.unread == true {
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: 7, height: 7)
                }
            }
            .frame(width: 22, height: 22)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(isHovered && slot.session != nil ? Color.primary.opacity(0.065) : Color.clear)
        )
        .scaleEffect(isPressed ? 0.985 : 1.0)
        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .onTapGesture {
            guard slot.session != nil else { return }
            withAnimation(LiquidMotion.interactive) { isPressed = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                withAnimation(LiquidMotion.interactive) { isPressed = false }
            }
            onFocus()
        }
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovered = hovering
            }
        }
    }
}
