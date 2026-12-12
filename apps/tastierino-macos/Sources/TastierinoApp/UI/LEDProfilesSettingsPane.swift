import SwiftUI
import AppKit
import TastierinoCore

struct LEDProfilesSettingsPane: View {
    @ObservedObject var configStore: ConfigStore
    let ledController: LEDController

    private var activeCustomIndex: Int? {
        guard let selectedID = configStore.config.selectedCustomProfileID else { return nil }
        return configStore.config.customProfiles.firstIndex(where: { $0.id == selectedID })
    }

    var body: some View {
        Form {
            Section("Profilo Attivo") {
                Picker("Profilo LED", selection: $configStore.config.activeLEDProfileID) {
                    ForEach(LEDProfileID.allCases) { profileID in
                        Text(profileID.displayName).tag(profileID)
                    }
                }
                .onChange(of: configStore.config.activeLEDProfileID) { _, newValue in
                    if newValue == .custom {
                        ensureAtLeastOneCustomProfile()
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Luminosità Globale")
                        Spacer()
                        Text("\(Int(Double(configStore.config.globalBrightness) / 255.0 * 100))%")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Slider(
                        value: Binding(
                            get: { Double(configStore.config.globalBrightness) },
                            set: { configStore.config.globalBrightness = UInt8($0.rounded()) }
                        ),
                        in: 10...255,
                        step: 1
                    )
                }

                HStack {
                    Button("Testa sui LED") {
                        ledController.playTestWave()
                    }
                    Spacer()
                }
            }

            if configStore.config.activeLEDProfileID == .custom {
                Section("Profili Custom Salvati") {
                    HStack {
                        Picker("Profilo Custom", selection: Binding<UUID?>(
                            get: { configStore.config.selectedCustomProfileID },
                            set: { configStore.config.selectedCustomProfileID = $0 }
                        )) {
                            ForEach(configStore.config.customProfiles) { item in
                                Text(item.name).tag(Optional(item.id))
                            }
                        }

                        Button {
                            createNewCustomProfile()
                        } label: {
                            Image(systemName: "plus")
                        }
                        .help("Crea nuovo profilo custom")

                        Button(role: .destructive) {
                            deleteSelectedCustomProfile()
                        } label: {
                            Image(systemName: "trash")
                        }
                        .disabled(configStore.config.customProfiles.count <= 1)
                        .help("Elimina profilo custom")
                    }

                    if let idx = activeCustomIndex {
                        TextField("Nome profilo", text: $configStore.config.customProfiles[idx].name)
                    }
                }

                if let idx = activeCustomIndex {
                    Section("Personalizzazione Stati — \(configStore.config.customProfiles[idx].name)") {
                        stateEditor(title: "Collegato / Letto (BOUND)", style: $configStore.config.customProfiles[idx].profile.bound)
                        stateEditor(title: "In elaborazione (GENERATING)", style: $configStore.config.customProfiles[idx].profile.generating)
                        stateEditor(title: "Richiede input (NEEDS_INPUT)", style: $configStore.config.customProfiles[idx].profile.needsInput)
                        stateEditor(title: "Completato (DONE)", style: $configStore.config.customProfiles[idx].profile.done)
                        stateEditor(title: "Interrotto (ABORTED)", style: $configStore.config.customProfiles[idx].profile.aborted)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("LED & Profili")
        .onAppear {
            if configStore.config.activeLEDProfileID == .custom {
                ensureAtLeastOneCustomProfile()
            }
        }
    }

    private func ensureAtLeastOneCustomProfile() {
        if configStore.config.customProfiles.isEmpty {
            let initial = NamedCustomProfile(name: "Custom 1", profile: configStore.config.customLEDProfile)
            configStore.config.customProfiles = [initial]
            configStore.config.selectedCustomProfileID = initial.id
        } else if configStore.config.selectedCustomProfileID == nil || activeCustomIndex == nil {
            configStore.config.selectedCustomProfileID = configStore.config.customProfiles.first?.id
        }
    }

    private func createNewCustomProfile() {
        let count = configStore.config.customProfiles.count + 1
        let baseProfile = activeCustomIndex.map { configStore.config.customProfiles[$0].profile } ?? .codexClassic
        let newProfile = NamedCustomProfile(name: "Custom \(count)", profile: baseProfile)
        configStore.config.customProfiles.append(newProfile)
        configStore.config.selectedCustomProfileID = newProfile.id
    }

    private func deleteSelectedCustomProfile() {
        guard let idx = activeCustomIndex, configStore.config.customProfiles.count > 1 else { return }
        configStore.config.customProfiles.remove(at: idx)
        configStore.config.selectedCustomProfileID = configStore.config.customProfiles.first?.id
    }

    private func stateEditor(title: String, style: Binding<LEDStateStyle>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.medium))
                Spacer()
                if style.wrappedValue.mode != .off {
                    ColorPicker("", selection: colorBinding(for: style), supportsOpacity: false)
                        .labelsHidden()
                }
                Picker("Modalità", selection: modeTypeBinding(for: style)) {
                    Text("Spento").tag("off")
                    Text("Fisso").tag("solid")
                    Text("Breathing").tag("breath")
                }
                .labelsHidden()
                .frame(width: 110)
            }

            if style.wrappedValue.mode != .off {
                HStack {
                    Text("Luminosità")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Slider(
                        value: Binding(
                            get: { Double(style.wrappedValue.brightness) },
                            set: { style.wrappedValue.brightness = UInt8($0.rounded()) }
                        ),
                        in: 15...255,
                        step: 1
                    )
                    Text("\(Int(Double(style.wrappedValue.brightness) / 255.0 * 100))%")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 42, alignment: .trailing)
                }
            }

            if case .breath(let periodMs, let minDivisor) = style.wrappedValue.mode {
                HStack {
                    Text("Periodo")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Slider(
                        value: Binding(
                            get: { Double(periodMs) },
                            set: { style.wrappedValue.mode = .breath(periodMs: UInt16($0.rounded()), minDivisor: minDivisor) }
                        ),
                        in: 500...3000,
                        step: 50
                    )
                    Text("\(periodMs) ms")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 58, alignment: .trailing)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func colorBinding(for style: Binding<LEDStateStyle>) -> Binding<Color> {
        Binding<Color>(
            get: {
                let c = style.wrappedValue.color
                return Color(red: Double(c.r) / 255.0, green: Double(c.g) / 255.0, blue: Double(c.b) / 255.0)
            },
            set: { newColor in
                let ns = NSColor(newColor).usingColorSpace(.sRGB) ?? NSColor.white
                style.wrappedValue.color = RGBColor(
                    UInt8((ns.redComponent * 255).rounded()),
                    UInt8((ns.greenComponent * 255).rounded()),
                    UInt8((ns.blueComponent * 255).rounded())
                )
            }
        )
    }

    private func modeTypeBinding(for style: Binding<LEDStateStyle>) -> Binding<String> {
        Binding<String>(
            get: {
                switch style.wrappedValue.mode {
                case .off: return "off"
                case .solid: return "solid"
                case .breath: return "breath"
                }
            },
            set: { newValue in
                switch newValue {
                case "off":
                    style.wrappedValue.mode = .off
                case "breath":
                    style.wrappedValue.mode = .breath(periodMs: 1500, minDivisor: 8)
                default:
                    style.wrappedValue.mode = .solid
                }
            }
        )
    }
}
