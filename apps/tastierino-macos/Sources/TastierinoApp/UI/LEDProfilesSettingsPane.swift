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

    private var currentProfile: LEDProfile {
        configStore.config.resolvedLEDProfile
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .center) {
                    ApplePageHeader(
                        title: "Luci LED",
                        subtitle: "Scegli un tema luminoso o crea il tuo profilo personalizzato."
                    )
                    Spacer()
                    Button("Testa luci") {
                        ledController.playTestWave()
                    }
                    .appleGlassButton()
                }

                // Live 5-state preview
                AppleSettingsGroup("Anteprima") {
                    HStack(spacing: 0) {
                        previewCell("Letto", style: currentProfile.bound)
                        previewCell("Al lavoro", style: currentProfile.generating)
                        previewCell("Attenzione", style: currentProfile.needsInput)
                        previewCell("Completato", style: currentProfile.done)
                        previewCell("Errore", style: currentProfile.aborted)
                    }
                    .padding(.vertical, 14)
                    .padding(.horizontal, 8)
                }

                // Profile & Brightness
                AppleSettingsGroup("Stile") {
                    AppleSettingsRow("Tema") {
                        Picker("", selection: $configStore.config.activeLEDProfileID) {
                            ForEach(LEDProfileID.allCases) { profileID in
                                Text(profileID.displayName).tag(profileID)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 190)
                        .onChange(of: configStore.config.activeLEDProfileID) { _, newValue in
                            if newValue == .custom {
                                ensureAtLeastOneCustomProfile()
                            }
                        }
                    }

                    AppleRowDivider()

                    HStack(spacing: 12) {
                        Text("Luminosità")
                            .font(.body)
                            .frame(width: 82, alignment: .leading)

                        Image(systemName: "sun.min")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Slider(
                            value: Binding(
                                get: { Double(configStore.config.globalBrightness) },
                                set: { configStore.config.globalBrightness = UInt8($0.rounded()) }
                            ),
                            in: 10...255,
                            step: 1
                        )

                        Image(systemName: "sun.max")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Text("\(Int(Double(configStore.config.globalBrightness) / 255.0 * 100))%")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 36, alignment: .trailing)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                }

                // Custom Profiles
                if configStore.config.activeLEDProfileID == .custom {
                    AppleSettingsGroup("Profili personalizzati") {
                        AppleSettingsRow("Profilo") {
                            HStack(spacing: 8) {
                                Picker("", selection: Binding<UUID?>(
                                    get: { configStore.config.selectedCustomProfileID },
                                    set: { configStore.config.selectedCustomProfileID = $0 }
                                )) {
                                    ForEach(configStore.config.customProfiles) { item in
                                        Text(item.name).tag(Optional(item.id))
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 160)

                                Button {
                                    createNewCustomProfile()
                                } label: {
                                    Image(systemName: "plus")
                                }
                                .controlSize(.small)
                                .appleGlassButton()
                                .help("Nuovo profilo")

                                Button(role: .destructive) {
                                    deleteSelectedCustomProfile()
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .controlSize(.small)
                                .appleGlassButton()
                                .disabled(configStore.config.customProfiles.count <= 1)
                                .help("Elimina profilo")
                            }
                        }

                        if let idx = activeCustomIndex {
                            AppleRowDivider()
                            AppleSettingsRow("Nome") {
                                TextField("Nome profilo", text: $configStore.config.customProfiles[idx].name)
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 224)
                            }
                        }
                    }

                    if let idx = activeCustomIndex {
                        AppleSettingsGroup("Colori ed effetti") {
                            stateRow("Letto", style: $configStore.config.customProfiles[idx].profile.bound)
                            AppleRowDivider()
                            stateRow("Al lavoro", style: $configStore.config.customProfiles[idx].profile.generating)
                            AppleRowDivider()
                            stateRow("Richiede attenzione", style: $configStore.config.customProfiles[idx].profile.needsInput)
                            AppleRowDivider()
                            stateRow("Completato", style: $configStore.config.customProfiles[idx].profile.done)
                            AppleRowDivider()
                            stateRow("Errore", style: $configStore.config.customProfiles[idx].profile.aborted)
                        }
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: 640, alignment: .leading)
            .animation(LiquidMotion.snappy, value: configStore.config.activeLEDProfileID)
        }
        .onAppear {
            if configStore.config.activeLEDProfileID == .custom {
                ensureAtLeastOneCustomProfile()
            }
        }
    }

    private func previewCell(_ label: String, style: LEDStateStyle) -> some View {
        VStack(spacing: 6) {
            LiquidLEDOrb(style: style, size: 12)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func stateRow(_ title: String, style: Binding<LEDStateStyle>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                LiquidLEDOrb(style: style.wrappedValue, size: 10)
                    .frame(width: 18)

                Text(title)
                    .font(.body)

                Spacer()

                if style.wrappedValue.mode != .off {
                    ColorPicker("", selection: colorBinding(for: style), supportsOpacity: false)
                        .labelsHidden()
                }

                Picker("", selection: modeTypeBinding(for: style)) {
                    Text("Spento").tag("off")
                    Text("Fisso").tag("solid")
                    Text("Onda").tag("breath")
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 186)
            }

            if style.wrappedValue.mode != .off {
                HStack(spacing: 10) {
                    Text("Intensità")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 60, alignment: .leading)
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
                        .frame(width: 36, alignment: .trailing)
                }
                .padding(.leading, 28)
            }

            if case .breath(let periodMs, let minDivisor) = style.wrappedValue.mode {
                HStack(spacing: 10) {
                    Text("Velocità")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 60, alignment: .leading)
                    Slider(
                        value: Binding(
                            get: { Double(periodMs) },
                            set: { style.wrappedValue.mode = .breath(periodMs: UInt16($0.rounded()), minDivisor: minDivisor) }
                        ),
                        in: 500...3000,
                        step: 50
                    )
                    Text(String(format: "%.1fs", Double(periodMs) / 1000.0))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 36, alignment: .trailing)
                }
                .padding(.leading, 28)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private func ensureAtLeastOneCustomProfile() {
        if configStore.config.customProfiles.isEmpty {
            let initial = NamedCustomProfile(name: "Personale 1", profile: configStore.config.customLEDProfile)
            configStore.config.customProfiles = [initial]
            configStore.config.selectedCustomProfileID = initial.id
        } else if configStore.config.selectedCustomProfileID == nil || activeCustomIndex == nil {
            configStore.config.selectedCustomProfileID = configStore.config.customProfiles.first?.id
        }
    }

    private func createNewCustomProfile() {
        let count = configStore.config.customProfiles.count + 1
        let baseProfile = activeCustomIndex.map { configStore.config.customProfiles[$0].profile } ?? .codexClassic
        let newProfile = NamedCustomProfile(name: "Personale \(count)", profile: baseProfile)
        configStore.config.customProfiles.append(newProfile)
        configStore.config.selectedCustomProfileID = newProfile.id
    }

    private func deleteSelectedCustomProfile() {
        guard let idx = activeCustomIndex, configStore.config.customProfiles.count > 1 else { return }
        configStore.config.customProfiles.remove(at: idx)
        configStore.config.selectedCustomProfileID = configStore.config.customProfiles.first?.id
    }

    private func colorBinding(for style: Binding<LEDStateStyle>) -> Binding<Color> {
        Binding<Color>(
            get: { style.wrappedValue.color.swiftUIColor },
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
