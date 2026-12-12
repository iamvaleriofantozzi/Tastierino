import SwiftUI
import ServiceManagement
import TastierinoCore

struct GeneralSettingsPane: View {
    @ObservedObject var configStore: ConfigStore
    @State private var loginItemError: String?

    var body: some View {
        Form {
            Section("Avvio") {
                Toggle("Avvia Tastierino al login", isOn: Binding(
                    get: { configStore.config.launchAtLogin },
                    set: { newValue in
                        configStore.config.launchAtLogin = newValue
                        updateLoginItem(enabled: newValue)
                    }
                ))
                if let loginItemError {
                    Text(loginItemError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section("Notifiche macOS") {
                Toggle("Abilita notifiche selettive", isOn: $configStore.config.notificationsEnabled)
                Text("Attive solo per Richiede Input e Errore; Completato resta silenzioso via LED.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Server Eventi Locale") {
                LabeledContent("Indirizzo") {
                    Text("127.0.0.1:\(configStore.config.localServerPort)")
                        .font(.body.monospaced())
                        .foregroundStyle(.secondary)
                }
                Text("Usato dal plugin OpenCode e dagli hook Claude Desktop. Solo loopback locale.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Generale")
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
            loginItemError = "Impossibile aggiornare l'elemento di login: \(error.localizedDescription)"
        }
    }
}
