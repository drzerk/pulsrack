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
            case .appearance: AppearanceSettings()
            }
        }
        .formStyle(.grouped)
        .fitsContent()
        .frame(width: 540)
    }
}

enum SettingsTab: String, CaseIterable, Identifiable {
    case general
    case midi
    case appearance

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .midi: "MIDI & Hardware"
        case .appearance: "Appearance"
        }
    }

    var symbol: String {
        switch self {
        case .general: "slider.horizontal.3"
        case .midi: "pianokeys"
        case .appearance: "paintpalette"
        }
    }
}

struct GeneralSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        Section("Generator Guardrails") {
            Toggle("Limit Master & Track Filter Resonance (Speaker Protection)", isOn: $model.limitFilterResonance)
            Toggle("Allow Flavors to Swap Synthesis Machines", isOn: $model.flavorChangesMachines)
        }

        Section("Collider Archive Compatibility") {
            LabeledContent("Supported Formats", value: ".imazingapp, NSKeyedArchiver, .syx")
            Button("Import Collider Archive…") {
                FilePanels.openImportPanel(into: model)
            }
        }
    }
}

struct MIDISettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        Section("Analog Rytm Hardware (OS 1.70+)") {
            Picker("Hardware Model", selection: $model.midiProfile.hardwareModel) {
                ForEach(RytmHardwareModel.allCases) { hw in
                    Text(hw.rawValue).tag(hw)
                }
            }
            Toggle("Prefer 14-Bit NRPN Over 7-Bit CC", isOn: $model.midiProfile.useNRPN)
        }

        Section("CoreMIDI Endpoints") {
            Picker("MIDI Output (To Rytm)", selection: $model.midiProfile.selectedOutputID) {
                Text("Offline (No Output)").tag(Int32?.none)
                ForEach(model.midiOutputs) { ep in
                    Text(ep.isOverbridgePort ? "\(ep.name) (Overbridge)" : ep.name)
                        .tag(Int32?.some(ep.id))
                }
            }

            Picker("MIDI Input (From Rytm)", selection: $model.midiProfile.selectedInputID) {
                Text("None").tag(Int32?.none)
                ForEach(model.midiInputs) { ep in
                    Text(ep.name).tag(Int32?.some(ep.id))
                }
            }

            HStack {
                Text("Use USB-MIDI mode, or connect DIN MIDI alongside Overbridge audio.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Rescan Ports") {
                    model.refreshMIDIPorts()
                }
                .controlSize(.small)
            }
        }

        Section("Channels & SysEx Pacing") {
            Stepper("FX Channel: \(Int(model.midiProfile.fxChannel) + 1)", value: $model.midiProfile.fxChannel, in: 0...15)
                .monospacedDigit()
            Stepper("Auto Channel: \(Int(model.midiProfile.autoChannel) + 1)", value: $model.midiProfile.autoChannel, in: 0...15)
                .monospacedDigit()
            Stepper("Performance Channel: \(Int(model.midiProfile.perfChannel) + 1)", value: $model.midiProfile.perfChannel, in: 0...15)
                .monospacedDigit()
            Stepper("SysEx Pacing Delay: \(model.midiProfile.sysexPacingMs) ms", value: $model.midiProfile.sysexPacingMs, in: 0...250, step: 10)
                .monospacedDigit()
        }
    }
}
