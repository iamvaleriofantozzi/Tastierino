import SwiftUI
import AppKit
import TastierinoCore

struct HardwareDiagnosticsPane: View {
    @ObservedObject var container: AppContainer
    @ObservedObject var orchestrator: SlotOrchestrator
    @ObservedObject var configStore: ConfigStore

    @State private var showTechnicalDetails = false
    @State private var copiedCLI = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                ApplePageHeader(
                    title: "Dispositivo",
                    subtitle: "Stato del tastierino e autorizzazioni di macOS."
                )

                AppleSettingsGroup("Tastierino") {
                    AppleSettingsRow("Connessione") {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(orchestrator.isHardwareConnected ? Color.green : Color.orange)
                                .frame(width: 7, height: 7)
                            Text(orchestrator.isHardwareConnected ? "Connesso" : "Disconnesso")
                                .foregroundStyle(.secondary)
                        }
                    }

                    AppleRowDivider()

                    AppleSettingsRow("Verifica dispositivo") {
                        HStack(spacing: 8) {
                            Button("Testa luci") {
                                container.testLEDWave()
                            }
                            .controlSize(.small)
                            .appleGlassButton()
                            .disabled(!orchestrator.isHardwareConnected)

                            Button("Ping") {
                                container.pingHardware()
                            }
                            .controlSize(.small)
                            .appleGlassButton()
                            .disabled(!orchestrator.isHardwareConnected)
                        }
                    }

                    if let ping = container.lastPingResult {
                        AppleRowDivider()
                        AppleSettingsRow("Ultima risposta") {
                            Text(ping)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                AppleSettingsGroup("Permessi macOS") {
                    permissionRow(
                        title: "Monitoraggio Input",
                        subtitle: "Necessario per intercettare i tasti del tastierino.",
                        granted: PermissionsManager.hasInputMonitoring,
                        action: { PermissionsManager.requestInputMonitoring() }
                    )

                    AppleRowDivider()

                    permissionRow(
                        title: "Accessibilità",
                        subtitle: "Necessario per riportare le finestre in primo piano.",
                        granted: PermissionsManager.hasAccessibility,
                        action: { PermissionsManager.openAccessibilitySettings() }
                    )

                    AppleRowDivider()

                    AppleSettingsRow(
                        "Notifiche",
                        subtitle: "Gestisci gli avvisi nelle Impostazioni di Sistema."
                    ) {
                        Button("Apri") {
                            container.notificationManager.requestAuthorization()
                            PermissionsManager.openNotificationSettings()
                        }
                        .controlSize(.small)
                        .appleGlassButton()
                    }
                }

                // Technical & Debug details neatly tucked away
                DisclosureGroup("Dettagli tecnici e debug", isExpanded: $showTechnicalDetails) {
                    VStack(alignment: .leading, spacing: 14) {
                        AppleSettingsGroup {
                            AppleSettingsRow("Firmware") {
                                Text(orchestrator.firmwareVersion ?? "—")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                            AppleRowDivider()
                            AppleSettingsRow("Identificativo USB") {
                                Text("1189 : 8890")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                            AppleRowDivider()
                            AppleSettingsRow("Server locale") {
                                Text(container.isLocalServerRunning ? "127.0.0.1:\(configStore.config.localServerPort)" : "Non attivo")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(container.isLocalServerRunning ? Color.secondary : Color.red)
                            }
                            AppleRowDivider()
                            AppleSettingsRow("Strumento CLI") {
                                HStack(spacing: 6) {
                                    Text("tastierino-cli status")
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                    Button {
                                        NSPasteboard.general.clearContents()
                                        NSPasteboard.general.setString("tastierino-cli status", forType: .string)
                                        copiedCLI = true
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                            copiedCLI = false
                                        }
                                    } label: {
                                        Image(systemName: copiedCLI ? "checkmark" : "doc.on.doc")
                                    }
                                    .controlSize(.small)
                                    .appleGlassButton()
                                    .help("Copia comando")
                                }
                            }
                            AppleRowDivider()
                            AppleSettingsRow("Registrazione log di debug") {
                                Toggle("", isOn: $configStore.config.debugLoggingEnabled)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                            }
                            AppleRowDivider()
                            AppleSettingsRow("File di log") {
                                HStack(spacing: 8) {
                                    Button("Apri log") {
                                        let url = TastierinoLogger.shared.logFileURL
                                        if !FileManager.default.fileExists(atPath: url.path) {
                                            TastierinoLogger.shared.log(.app, "Log opened from Settings", force: true)
                                        }
                                        NSWorkspace.shared.open(url)
                                    }
                                    .controlSize(.small)
                                    .appleGlassButton()

                                    Button("Pulisci") {
                                        TastierinoLogger.shared.clear()
                                    }
                                    .controlSize(.small)
                                    .appleGlassButton()
                                }
                            }
                        }
                    }
                    .padding(.top, 10)
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
            }
            .padding(28)
            .frame(maxWidth: 640, alignment: .leading)
        }
    }

    private func permissionRow(
        title: String,
        subtitle: String,
        granted: Bool,
        action: @escaping () -> Void
    ) -> some View {
        AppleSettingsRow(title, subtitle: subtitle) {
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(granted ? Color.green : Color.orange)
                        .frame(width: 6, height: 6)
                    Text(granted ? "Attivo" : "Richiesto")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if !granted {
                    Button("Abilita", action: action)
                        .controlSize(.small)
                        .appleGlassButton()
                }
            }
        }
    }
}
