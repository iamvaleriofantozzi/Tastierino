import SwiftUI
import TastierinoCore

struct ProvidersSlotsSettingsPane: View {
    @ObservedObject var configStore: ConfigStore
    @State private var openCodeInstalled = FileManager.default.fileExists(atPath: ProviderInstaller.openCodePluginURL().path)
    @State private var claudeInstalled = ProviderInstaller.isClaudeHooksInstalled()
    @State private var statusMessage: String?

    var body: some View {
        Form {
            Section("Assegnazione Tasti (Slot 1–3)") {
                slotPicker(index: 0, label: "Tasto 1 (F13)")
                slotPicker(index: 1, label: "Tasto 2 (F14)")
                slotPicker(index: 2, label: "Tasto 3 (F15)")
            }

            Section("Provider Desktop") {
                providerRow(
                    provider: .codex,
                    badge: "Automatico",
                    badgeColor: .green,
                    actionTitle: nil,
                    action: nil
                )
                providerRow(
                    provider: .antigravity,
                    badge: "Automatico",
                    badgeColor: .green,
                    actionTitle: nil,
                    action: nil
                )
                providerRow(
                    provider: .opencode,
                    badge: openCodeInstalled ? "Installato" : "Non installato",
                    badgeColor: openCodeInstalled ? .green : .orange,
                    actionTitle: openCodeInstalled ? "Rimuovi Plugin" : "Installa Plugin",
                    action: toggleOpenCodePlugin
                )
                VStack(alignment: .leading, spacing: 6) {
                    providerRow(
                        provider: .claude,
                        badge: claudeInstalled ? "Installato" : "Non installato",
                        badgeColor: claudeInstalled ? .green : .orange,
                        actionTitle: claudeInstalled ? "Rimuovi Hook" : "Installa Hook",
                        action: toggleClaudeHooks
                    )
                    Label(
                        "Supporta i tab locali Code / Cowork; le chat puramente cloud non espongono hook locali.",
                        systemImage: "info.circle"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }

            if let statusMessage {
                Section {
                    Text(statusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Slot & Provider")
    }

    private func slotPicker(index: Int, label: String) -> some View {
        Picker(label, selection: Binding<String>(
            get: {
                let mode = configStore.config.slotModes[index]
                switch mode {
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
            Text("Dinamico (tutti i provider)").tag("dynamic")
            Divider()
            ForEach(ProviderID.allCases) { provider in
                Text("Pinnato su \(provider.displayName)").tag(provider.rawValue)
            }
        }
    }

    private func providerRow(
        provider: ProviderID,
        badge: String,
        badgeColor: Color,
        actionTitle: String?,
        action: (() -> Void)?
    ) -> some View {
        HStack {
            Toggle(isOn: Binding(
                get: { configStore.config.enabledProviders.contains(provider) },
                set: { enabled in
                    if enabled {
                        configStore.config.enabledProviders.insert(provider)
                    } else {
                        configStore.config.enabledProviders.remove(provider)
                    }
                }
            )) {
                Label(provider.displayName, systemImage: provider.sfSymbol)
            }

            Spacer()

            Text(badge)
                .font(.caption.weight(.medium))
                .foregroundStyle(badgeColor)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(badgeColor.opacity(0.12), in: Capsule())

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .controlSize(.small)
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
                statusMessage = "Plugin OpenCode installato in ~/.config/opencode/plugins/tastierino.ts."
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
                statusMessage = "Hook Claude Desktop rimossi."
            } else {
                try ProviderInstaller.installClaudeHooks(port: configStore.config.localServerPort)
                claudeInstalled = true
                statusMessage = "Hook Claude Desktop installati in ~/.claude/settings.json."
            }
        } catch {
            statusMessage = "Errore Claude Desktop: \(error.localizedDescription)"
        }
    }
}
