import SwiftUI
import TastierinoCore

struct EncoderSettingsPane: View {
    @ObservedObject var configStore: ConfigStore

    var body: some View {
        Form {
            Section("Encoder Rotativo") {
                LabeledContent("Comportamento predefinito") {
                    Text("Volume di sistema / Mute")
                        .foregroundStyle(.secondary)
                }

                Toggle("Modificatore + Rotazione per cambiare Reasoning Level", isOn: $configStore.config.encoderReasoningEnabled)

                Picker("Tasto modificatore", selection: $configStore.config.encoderReasoningModifier) {
                    ForEach(EncoderModifier.allCases) { modifier in
                        Text(modifier.displayName).tag(modifier)
                    }
                }
                .disabled(!configStore.config.encoderReasoningEnabled)
            }

            Section("Interazioni Tasti (F13 / F14 / F15)") {
                LabeledContent("1 Tap") {
                    Text("Apre l'app / sessione e la segna come letta (LED verde → dimmato)")
                        .foregroundStyle(.secondary)
                }
                LabeledContent("Hold ≥ 2s") {
                    Text("Scollega manualmente lo slot (feedback rosso 500ms)")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Encoder & Scorciatoie")
    }
}
