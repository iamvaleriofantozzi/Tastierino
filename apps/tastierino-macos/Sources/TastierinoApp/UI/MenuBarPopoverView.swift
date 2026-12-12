import SwiftUI
import TastierinoCore

struct MenuBarPopoverView: View {
    @EnvironmentObject private var container: AppContainer
    @ObservedObject var orchestrator: SlotOrchestrator
    @ObservedObject var configStore: ConfigStore
    let onOpenSettings: () -> Void

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerView

            Divider()

            VStack(spacing: 8) {
                ForEach(orchestrator.slots) { slot in
                    SlotCardView(
                        slot: slot,
                        profile: configStore.config.resolvedLEDProfile,
                        onFocus: {
                            orchestrator.handleSingleTap(slot: slot.index)
                        },
                        onUnbind: {
                            orchestrator.handleLongPress(slot: slot.index)
                        }
                    )
                }
            }

            Divider()

            footerView
        }
        .padding(14)
        .frame(width: 340)
        .fixedSize(horizontal: false, vertical: true)
        .background {
            if reduceTransparency {
                Color(nsColor: .windowBackgroundColor)
            } else {
                Rectangle().fill(.regularMaterial)
            }
        }
    }

    private var headerView: some View {
        HStack(spacing: 8) {
            Image(systemName: "keyboard.badge.ellipsis")
                .symbolRenderingMode(.hierarchical)
                .font(.title3)
                .foregroundStyle(.primary)

            Text("Tastierino")
                .font(.headline)

            Spacer()

            HStack(spacing: 5) {
                Circle()
                    .fill(orchestrator.isHardwareConnected ? Color.green : Color.orange)
                    .frame(width: 7, height: 7)
                if orchestrator.isHardwareConnected {
                    if let fw = orchestrator.firmwareVersion {
                        Text("Connesso • v\(fw)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Connesso")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("Disconnesso")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color.primary.opacity(0.06), in: Capsule())
        }
    }

    private var footerView: some View {
        HStack {
            Button(action: onOpenSettings) {
                Label("Impostazioni…", systemImage: "gearshape")
            }
            .buttonStyle(.bordered)
            .keyboardShortcut(",", modifiers: .command)

            Spacer()

            Button("Esci") {
                NSApp.terminate(nil)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .keyboardShortcut("q", modifiers: .command)
        }
    }
}
