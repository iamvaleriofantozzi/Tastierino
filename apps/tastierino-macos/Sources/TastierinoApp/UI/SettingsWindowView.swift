import SwiftUI
import TastierinoCore

enum SettingsSection: String, CaseIterable, Identifiable {
    case general = "Generale"
    case providersSlots = "Tasti e App"
    case ledProfiles = "Luci LED"
    case encoder = "Manopola e Gesti"
    case hardware = "Dispositivo"

    var id: String { rawValue }

    var sfSymbol: String {
        switch self {
        case .general: return "gearshape.fill"
        case .providersSlots: return "square.grid.2x2.fill"
        case .ledProfiles: return "sun.max.fill"
        case .encoder: return "dial.medium.fill"
        case .hardware: return "keyboard.fill"
        }
    }

    var badgeColor: Color {
        switch self {
        case .general: return .gray
        case .providersSlots: return .blue
        case .ledProfiles: return .orange
        case .encoder: return .purple
        case .hardware: return .green
        }
    }
}

struct SettingsWindowView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var selectedSection: SettingsSection = .general

    var body: some View {
        NavigationSplitView {
            List(SettingsSection.allCases, selection: $selectedSection) { section in
                HStack(spacing: 9) {
                    AppleSidebarBadge(
                        systemName: section.sfSymbol,
                        color: section.badgeColor
                    )
                    Text(section.rawValue)
                        .font(.body)
                }
                .padding(.vertical, 2)
                .tag(section)
            }
            .navigationSplitViewColumnWidth(min: 205, ideal: 215, max: 240)
            .listStyle(.sidebar)
            .safeAreaInset(edge: .bottom) {
                SidebarConnectionStatus(orchestrator: container.orchestrator)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
            }
        } detail: {
            Group {
                switch selectedSection {
                case .general:
                    GeneralSettingsPane(configStore: container.configStore)
                case .providersSlots:
                    ProvidersSlotsSettingsPane(configStore: container.configStore)
                case .ledProfiles:
                    LEDProfilesSettingsPane(
                        configStore: container.configStore,
                        ledController: container.ledController
                    )
                case .encoder:
                    EncoderSettingsPane(configStore: container.configStore)
                case .hardware:
                    HardwareDiagnosticsPane(
                        container: container,
                        orchestrator: container.orchestrator,
                        configStore: container.configStore
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 740, minHeight: 540)
    }
}

private struct SidebarConnectionStatus: View {
    @ObservedObject var orchestrator: SlotOrchestrator

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(orchestrator.isHardwareConnected ? Color.green : Color.orange)
                .frame(width: 7, height: 7)
            Text(orchestrator.isHardwareConnected ? "Tastierino connesso" : "Tastierino disconnesso")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
    }
}
