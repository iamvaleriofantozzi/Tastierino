import SwiftUI
import TastierinoCore

struct HardwareDiagnosticsPane: View {
    @ObservedObject var container: AppContainer
    @ObservedObject var orchestrator: SlotOrchestrator
    @ObservedObject var configStore: ConfigStore

    var body: some View {
        Form {
            Section("Macropad CH552 (Raw HID v7)") {
                LabeledContent("Stato connessione") {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(orchestrator.isHardwareConnected ? Color.green : Color.orange)
                            .frame(width: 8, height: 8)
                        Text(orchestrator.isHardwareConnected ? "Connesso" : "Disconnesso")
                    }
                }

                LabeledContent("USB VID : PID") {
                    Text("1189 : 8890 (UsagePage 0xFF60)")
                        .font(.body.monospaced())
                        .foregroundStyle(.secondary)
                }

                LabeledContent("Firmware") {
                    Text(orchestrator.firmwareVersion ?? "—")
                        .font(.body.monospaced())
                        .foregroundStyle(.secondary)
                }

                HStack {
                    Button("Ping Hardware") {
                        container.pingHardware()
                    }
                    .disabled(!orchestrator.isHardwareConnected)

                    Button("Test Wave LED") {
                        container.testLEDWave()
                    }
                    .disabled(!orchestrator.isHardwareConnected)
                }

                if let ping = container.lastPingResult {
                    Text("Ping: \(ping)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Permessi macOS") {
                permissionRow(
                    title: "Monitoraggio Input (F13–F15 & Encoder)",
                    granted: PermissionsManager.hasInputMonitoring,
                    actionTitle: "Apri Impostazioni di Sistema",
                    action: { PermissionsManager.requestInputMonitoring() }
                )
                permissionRow(
                    title: "Accessibilità (Focus finestre)",
                    granted: PermissionsManager.hasAccessibility,
                    actionTitle: "Apri Impostazioni di Sistema",
                    action: { PermissionsManager.openAccessibilitySettings() }
                )
                HStack {
                    Text("Notifiche macOS")
                    Spacer()
                    Button("Richiedi / Apri Impostazioni") {
                        container.notificationManager.requestAuthorization()
                        PermissionsManager.openNotificationSettings()
                    }
                    .controlSize(.small)
                }
            }

            Section("Endpoint Eventi Locale & CLI") {
                LabeledContent("Stato server") {
                    Text(container.isLocalServerRunning ? "Attivo" : "Non attivo")
                        .foregroundStyle(container.isLocalServerRunning ? .green : .red)
                }
                LabeledContent("URL") {
                    Text("http://127.0.0.1:\(configStore.config.localServerPort)/v1/events")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
                LabeledContent("CLI") {
                    Text("tastierino-cli status")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
            }

            Section("Debug & Logging") {
                Toggle("Abilita Debug Logging", isOn: $configStore.config.debugLoggingEnabled)
                LabeledContent("File di log") {
                    Text(TastierinoLogger.shared.logFileURL.path)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                HStack {
                    Button("Apri file di log") {
                        let url = TastierinoLogger.shared.logFileURL
                        if !FileManager.default.fileExists(atPath: url.path) {
                            TastierinoLogger.shared.log(.app, "Log file opened from Settings", force: true)
                        }
                        NSWorkspace.shared.open(url)
                    }
                    Button("Pulisci log") {
                        TastierinoLogger.shared.clear()
                    }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Hardware & Diagnostica")
    }

    private func permissionRow(
        title: String,
        granted: Bool,
        actionTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(granted ? "Concesso" : "Mancante")
                .font(.caption.weight(.medium))
                .foregroundStyle(granted ? .green : .orange)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background((granted ? Color.green : Color.orange).opacity(0.12), in: Capsule())
            if !granted {
                Button(actionTitle, action: action)
                    .controlSize(.small)
            }
        }
    }
}
