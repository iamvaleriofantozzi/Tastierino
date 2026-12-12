import SwiftUI
import TastierinoCore

struct EncoderSettingsPane: View {
    @ObservedObject var configStore: ConfigStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                ApplePageHeader(
                    title: "Manopola e Gesti",
                    subtitle: "Controllo del volume, livello di ragionamento e azioni dei tasti."
                )

                AppleSettingsGroup("Manopola rotativa") {
                    AppleSettingsRow("Azione principale") {
                        Text("Volume e Muto")
                            .foregroundStyle(.secondary)
                    }

                    AppleRowDivider()

                    AppleSettingsRow(
                        "Cambia livello di ragionamento",
                        subtitle: "Tieni premuto il tasto scelto mentre ruoti la manopola."
                    ) {
                        Toggle("", isOn: $configStore.config.encoderReasoningEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    if configStore.config.encoderReasoningEnabled {
                        AppleRowDivider()

                        AppleSettingsRow("Tasto modificatore") {
                            Picker("", selection: $configStore.config.encoderReasoningModifier) {
                                ForEach(EncoderModifier.allCases) { modifier in
                                    Text(modifier.displayName).tag(modifier)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 170)
                        }
                    }
                }

                AppleSettingsGroup("Gesti dei tasti") {
                    AppleSettingsRow(
                        "Un tocco",
                        subtitle: "Porta l'app in primo piano e segna la sessione come letta."
                    ) {
                        Text("Apri e leggi")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    AppleRowDivider()

                    AppleSettingsRow(
                        "Pressione prolungata",
                        subtitle: "Fa focus sulla sessione e registra audio nell'app finché tieni premuto. Al rilascio invia dopo 3s."
                    ) {
                        Text("Audio (Push-to-Talk)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    AppleRowDivider()

                    AppleSettingsRow(
                        "Doppio tocco (entro 3s)",
                        subtitle: "Annulla l'invio automatico dopo la dettatura mantenendo il testo."
                    ) {
                        Text("Annulla invio")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                AppleSettingsGroup("Trigger Audio per Applicazione") {
                    ForEach(Array(ProviderID.allCases.enumerated()), id: \.element.id) { idx, provider in
                        if idx > 0 {
                            AppleRowDivider()
                        }
                        let binding = Binding<VoiceShortcut>(
                            get: { configStore.config.voiceShortcuts[provider] ?? VoiceShortcut.defaultPerProvider[provider] ?? .defaultShortcut },
                            set: { configStore.config.voiceShortcuts[provider] = $0 }
                        )
                        AppleSettingsRow(provider.displayName) {
                            HStack(spacing: 8) {
                                Picker("", selection: Binding<String>(
                                    get: { binding.wrappedValue.displayString },
                                    set: { selected in
                                        var updated = binding.wrappedValue
                                        switch selected {
                                        case "⌥M":
                                            updated.keyCode = 46; updated.modifiers = [.option]
                                        case "⌃⇧D":
                                            updated.keyCode = 2; updated.modifiers = [.control, .shift]
                                        case "⌃⇧V":
                                            updated.keyCode = 9; updated.modifiers = [.control, .shift]
                                        case "⇪ Caps Lock":
                                            updated.keyCode = 57; updated.modifiers = []
                                        case "⌃M":
                                            updated.keyCode = 46; updated.modifiers = [.control]
                                        case "⌥Space":
                                            updated.keyCode = 49; updated.modifiers = [.option]
                                        default:
                                            break
                                        }
                                        binding.wrappedValue = updated
                                    }
                                )) {
                                    Text("⌥M").tag("⌥M")
                                    Text("⌃⇧D").tag("⌃⇧D")
                                    Text("⌃⇧V").tag("⌃⇧V")
                                    Text("⇪ Caps Lock").tag("⇪ Caps Lock")
                                    Text("⌃M").tag("⌃M")
                                    Text("⌥Space").tag("⌥Space")
                                }
                                .labelsHidden()
                                .frame(width: 115)

                                Picker("", selection: binding.mode) {
                                    ForEach(VoiceTriggerMode.allCases) { mode in
                                        Text(mode.displayName).tag(mode)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 160)
                            }
                        }
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: 640, alignment: .leading)
            .animation(LiquidMotion.snappy, value: configStore.config.encoderReasoningEnabled)
        }
    }
}
