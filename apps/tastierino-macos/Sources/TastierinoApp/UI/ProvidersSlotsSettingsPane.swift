import SwiftUI
import TastierinoCore

struct ProvidersSlotsSettingsPane: View {
    @ObservedObject var configStore: ConfigStore
    @State private var openCodeInstalled = FileManager.default.fileExists(atPath: ProviderInstaller.openCodePluginURL().path)
    @State private var claudeInstalled = ProviderInstaller.isClaudeHooksInstalled()
    @State private var statusMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                ApplePageHeader(
                    title: "Tasti e App",
                    subtitle: "Scegli quali app collegare e come assegnare i 3 tasti del tastierino."
                )

                AppleSettingsGroup(
                    "Assegnazione tasti",
                    footer: "In modalità Automatico ogni tasto si adatta all'app attiva. Puoi bloccare un tasto su un'app specifica."
                ) {
                    slotRow(index: 0, title: "Tasto 1")
                    AppleRowDivider()
                    slotRow(index: 1, title: "Tasto 2")
                    AppleRowDivider()
                    slotRow(index: 2, title: "Tasto 3")
                }

                AppleSettingsGroup(
                    "App collegate",
                    footer: "Claude Desktop supporta le sessioni locali Code e Cowork."
                ) {
                    providerRow(
                        provider: .codex,
                        statusText: "Integrato",
                        actionTitle: nil,
                        action: nil
                    )
                    AppleRowDivider()
                    providerRow(
                        provider: .antigravity,
                        statusText: "Integrato",
                        actionTitle: nil,
                        action: nil
                    )
                    AppleRowDivider()
                    providerRow(
                        provider: .opencode,
                        statusText: openCodeInstalled ? "Plugin attivo" : "Richiede plugin",
                        actionTitle: openCodeInstalled ? "Rimuovi" : "Installa",
                        action: toggleOpenCodePlugin
                    )
                    AppleRowDivider()
                    providerRow(
                        provider: .claude,
                        statusText: claudeInstalled ? "Hook attivi" : "Richiede configurazione",
                        actionTitle: claudeInstalled ? "Rimuovi" : "Configura",
                        action: toggleClaudeHooks
                    )
                }

                if let statusMessage {
                    Text(statusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }
            }
            .padding(28)
            .frame(maxWidth: 640, alignment: .leading)
        }
    }

    private func slotRow(index: Int, title: String) -> some View {
        AppleSettingsRow(title) {
            Picker("", selection: Binding<String>(
                get: {
                    switch configStore.config.slotModes[index] {
                    case .dynamic: return "dynamic"
                    case .pinned(let provider): return provider.rawValue
                    }
                },
                set: { newValue in
                    if newValue == "dynamic" {
                        configStore.config.slotModes[index] = .dynamic
                    } else if let provider = ProviderID(rawValue: newValue) {
                        configStore.config.slotModes[index] = .pinned(provider)
                    }
                }
            )) {
                Text("Automatico").tag("dynamic")
                Divider()
                ForEach(ProviderID.allCases) { provider in
                    Text("Solo \(provider.displayName)").tag(provider.rawValue)
                }
            }
            .labelsHidden()
            .frame(width: 170)
        }
    }

    private func providerRow(
        provider: ProviderID,
        statusText: String,
        actionTitle: String?,
        action: (() -> Void)?
    ) -> some View {
        AppleSettingsRow(provider.displayName, subtitle: statusText) {
            HStack(spacing: 10) {
                if let actionTitle, let action {
                    Button(actionTitle, action: action)
                        .controlSize(.small)
                        .appleGlassButton()
                }

                Toggle("", isOn: Binding(
                    get: { configStore.config.enabledProviders.contains(provider) },
                    set: { enabled in
                        if enabled {
                            configStore.config.enabledProviders.insert(provider)
                        } else {
                            configStore.config.enabledProviders.remove(provider)
                        }
                    }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
            }
        }
    }

    private func toggleOpenCodePlugin() {
        do {
            if openCodeInstalled {
                try ProviderInstaller.uninstallOpenCodePlugin()
                openCodeInstalled = false
                statusMessage = "Plugin OpenCode rimosso."
            } else {
                try ProviderInstaller.installOpenCodePlugin(port: configStore.config.localServerPort)
                openCodeInstalled = true
                statusMessage = "Plugin OpenCode installato."
            }
        } catch {
            statusMessage = "Errore OpenCode: \(error.localizedDescription)"
        }
    }

    private func toggleClaudeHooks() {
        do {
            if claudeInstalled {
                try ProviderInstaller.uninstallClaudeHooks()
                claudeInstalled = false
                statusMessage = "Configurazione Claude Desktop rimossa."
            } else {
                try ProviderInstaller.installClaudeHooks(port: configStore.config.localServerPort)
                claudeInstalled = true
                statusMessage = "Claude Desktop configurato."
            }
        } catch {
            statusMessage = "Errore Claude Desktop: \(error.localizedDescription)"
        }
    }
}
