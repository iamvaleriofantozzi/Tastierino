import SwiftUI
import ServiceManagement
import TastierinoCore

struct GeneralSettingsPane: View {
    @ObservedObject var configStore: ConfigStore
    @State private var loginItemError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                ApplePageHeader(
                    title: "Generale",
                    subtitle: "Comportamento di avvio e preferenze di notifica."
                )

                AppleSettingsGroup("Sistema") {
                    AppleSettingsRow(
                        "Apri al login",
                        subtitle: "Avvia automaticamente Tastierino quando accendi il Mac."
                    ) {
                        Toggle("", isOn: Binding(
                            get: { configStore.config.launchAtLogin },
                            set: { newValue in
                                configStore.config.launchAtLogin = newValue
                                updateLoginItem(enabled: newValue)
                            }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                    }

                    if let loginItemError {
                        AppleRowDivider()
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.red)
                            Text(loginItemError)
                                .font(.caption)
                                .foregroundStyle(.red)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    }
                }

                AppleSettingsGroup(
                    "Notifiche",
                    footer: "Le notifiche macOS appaiono solo quando un assistente richiede attenzione o si interrompe. Il completamento rimane silenzioso tramite i LED."
                ) {
                    AppleSettingsRow(
                        "Notifiche intelligenti",
                        subtitle: "Avvisa solo quando è richiesto il tuo intervento."
                    ) {
                        Toggle("", isOn: $configStore.config.notificationsEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: 640, alignment: .leading)
        }
    }

    private func updateLoginItem(enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginItemError = nil
        } catch {
            loginItemError = "Impossibile aggiornare l'avvio al login: \(error.localizedDescription)"
        }
    }
}
