import SwiftUI
import ColliderKit

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.settingsTab) {
            ForEach(SettingsTab.allCases) { tab in
                page(tab)
                    .tabItem { Label(tab.title, systemImage: tab.symbol) }
                    .tag(tab)
            }
        }
        .noInitialFocus()
    }

    @ViewBuilder
    private func page(_ tab: SettingsTab) -> some View {
        Form {
            switch tab {
            case .general: GeneralSettings()
            case .midi: MIDISettings()
            case .ai: AISettingsView()
            case .backup: BackupSettings()
            case .appearance: AppearanceSettings()
            }
        }
        .formStyle(.grouped)
        .fitsContent()
        .frame(width: 560)
    }
}

enum SettingsTab: String, CaseIterable, Identifiable {
    case general
    case midi
    case ai
    case backup
    case appearance

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .midi: "MIDI & Rig"
        case .ai: "AI Co-Pilot"
        case .backup: "Backup"
        case .appearance: "Appearance"
        }
    }

    var symbol: String {
        switch self {
        case .general: "slider.horizontal.3"
        case .midi: "pianokeys"
        case .ai: "sparkles"
        case .backup: "externaldrive.badge.timemachine"
        case .appearance: "paintpalette"
        }
    }
}

struct GeneralSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        Section("Live-Act Guardrails") {
            Toggle("Limit Master & Track Filter Resonance (Speaker Protection)", isOn: $model.limitFilterResonance)
            Toggle("Allow Flavors to Swap Synthesis Machines", isOn: $model.flavorChangesMachines)
            Toggle("Chromatic Filter Frequency Follows Note", isOn: $model.filterFollowsNote)
        }

        Section("Archive & Elektron Project Compatibility") {
            LabeledContent("Supported Formats", value: ".colliderproj, .syx (Rytm & A4), .imazingapp")
            Button("Import Archive or Elektron .syx…") {
                FilePanels.openImportPanel(into: model)
            }
        }
    }
}

struct MIDISettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        Section("Dual Hardware Rig (Analog Rytm + Analog Four)") {
            Picker("Rytm Generation", selection: $model.midiProfile.hardwareModel) {
                ForEach(RytmHardwareModel.allCases) { hw in
                    Text(hw.rawValue).tag(hw)
                }
            }
            Toggle("Prefer 14-Bit NRPN Over 7-Bit CC", isOn: $model.midiProfile.useNRPN)
        }

        Section("CoreMIDI Endpoints") {
            Picker("Analog Rytm MIDI Out", selection: $model.midiProfile.selectedOutputID) {
                Text("Offline").tag(Int32?.none)
                ForEach(model.midiOutputs) { ep in
                    Text(ep.isOverbridgePort ? "\(ep.name) (Overbridge)" : ep.name).tag(Int32?.some(ep.id))
                }
            }
            Picker("Analog Rytm MIDI In", selection: $model.midiProfile.selectedInputID) {
                Text("None").tag(Int32?.none)
                ForEach(model.midiInputs) { ep in
                    Text(ep.name).tag(Int32?.some(ep.id))
                }
            }
            Picker("Analog Four MIDI Out", selection: $model.a4MIDIOutputID) {
                Text("Offline / Same Interface").tag(Int32?.none)
                ForEach(model.midiOutputs) { ep in
                    Text(ep.name).tag(Int32?.some(ep.id))
                }
            }
            HStack {
                Text("Supports USB-MIDI or DIN MIDI alongside Overbridge multitrack audio.")
                    .font(.studio)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Rescan Ports") { model.refreshMIDIPorts() }
                    .controlSize(.small)
            }
        }

        Section("Channels & SysEx Pacing") {
            Stepper("Rytm FX Channel: \(Int(model.midiProfile.fxChannel) + 1)", value: $model.midiProfile.fxChannel, in: 0...15).monospacedDigit()
            Stepper("Rytm Auto Channel: \(Int(model.midiProfile.autoChannel) + 1)", value: $model.midiProfile.autoChannel, in: 0...15).monospacedDigit()
            Stepper("Rytm Perf Channel: \(Int(model.midiProfile.perfChannel) + 1)", value: $model.midiProfile.perfChannel, in: 0...15).monospacedDigit()
            Stepper("SysEx Pacing Delay: \(model.midiProfile.sysexPacingMs) ms", value: $model.midiProfile.sysexPacingMs, in: 0...250, step: 10).monospacedDigit()
        }
    }
}

struct AISettingsView: View {
    private var ai = AICoPilotController.shared

    var body: some View {
        @Bindable var ai = ai

        Section("Integrated AI Live-Act Co-Pilot") {
            Picker("Provider", selection: Binding(
                get: { ai.provider },
                set: { ai.switchProvider($0) }
            )) {
                ForEach(AIProviderKind.allCases) { p in
                    Text(p.rawValue).tag(p)
                }
            }

            TextField("Model Name", text: $ai.modelName)
            TextField("Endpoint URL", text: $ai.endpointURL)

            if ai.provider != .ollama {
                SecureField("API Key (\(ai.provider.envKeyName))", text: $ai.apiKey)
            } else {
                Text("Local Ollama / LM Studio needs no API key (e.g. http://127.0.0.1:11434/v1/chat/completions).")
                    .font(.studio)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
