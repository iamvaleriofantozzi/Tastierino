import SwiftUI
import TastierinoCore

enum SettingsSection: String, CaseIterable, Identifiable {
    case general = "Generale"
    case providersSlots = "Slot & Provider"
    case ledProfiles = "LED & Profili"
    case encoder = "Encoder & Scorciatoie"
    case hardware = "Hardware & Diagnostica"

    var id: String { rawValue }

    var sfSymbol: String {
        switch self {
        case .general: return "gearshape"
        case .providersSlots: return "square.grid.3x1.below.line.grid.1x2"
        case .ledProfiles: return "lightbulb.led"
        case .encoder: return "dial.medium"
        case .hardware: return "cpu"
        }
    }
}

struct SettingsWindowView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var selectedSection: SettingsSection = .general

    var body: some View {
        NavigationSplitView {
            List(SettingsSection.allCases, selection: $selectedSection) { section in
                Label(section.rawValue, systemImage: section.sfSymbol)
                    .tag(section)
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 200, max: 230)
            .listStyle(.sidebar)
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
        .frame(minWidth: 760, minHeight: 540)
    }
}
