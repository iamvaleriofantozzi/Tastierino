import SwiftUI
import TastierinoCore

struct MenuBarPopoverView: View {
    @EnvironmentObject private var container: AppContainer
    @ObservedObject var orchestrator: SlotOrchestrator
    @ObservedObject var configStore: ConfigStore
    let onOpenSettings: () -> Void

    @State private var hoveredFooter: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack(alignment: .center) {
                Text("Tastierino")
                    .font(.headline.weight(.semibold))
                    .tracking(-0.2)

                Spacer()

                HStack(spacing: 6) {
                    Circle()
                        .fill(orchestrator.isHardwareConnected ? Color.green : Color.orange)
                        .frame(width: 7, height: 7)
                    Text(orchestrator.isHardwareConnected ? "Connesso" : "Disconnesso")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 12)

            Divider()
                .padding(.horizontal, 12)

            // 3 Slot Rows
            VStack(spacing: 2) {
                ForEach(orchestrator.slots) { slot in
                    SlotCardView(
                        slot: slot,
                        profile: configStore.config.resolvedLEDProfile,
                        onFocus: {
                            orchestrator.handleSingleTap(slot: slot.index)
                        },
                        onUnbind: {
                            orchestrator.unbindSlot(slot: slot.index)
                        }
                    )
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)

            Divider()
                .padding(.horizontal, 12)

            // Footer
            HStack(spacing: 6) {
                Button(action: onOpenSettings) {
                    HStack(spacing: 6) {
                        Image(systemName: "gearshape")
                            .font(.subheadline)
                        Text("Impostazioni…")
                            .font(.subheadline)
                    }
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(hoveredFooter == "settings" ? Color.primary.opacity(0.08) : Color.clear)
                    )
                }
                .buttonStyle(.plain)
                .onHover { hoveredFooter = $0 ? "settings" : nil }
                .keyboardShortcut(",", modifiers: .command)

                Spacer()

                Button {
                    NSApp.terminate(nil)
                } label: {
                    Text("Esci")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(hoveredFooter == "quit" ? Color.primary.opacity(0.08) : Color.clear)
                        )
                }
                .buttonStyle(.plain)
                .onHover { hoveredFooter = $0 ? "quit" : nil }
                .keyboardShortcut("q", modifiers: .command)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
        }
        .frame(width: 316)
        .fixedSize(horizontal: false, vertical: true)
    }
}
