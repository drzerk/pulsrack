import SwiftUI
import PulsrackKit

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
        case .general: "Allgemein"
        case .midi: "MIDI & Gerät"
        case .ai: "KI-Co-Pilot"
        case .backup: "Sicherung"
        case .appearance: "Erscheinungsbild"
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

        Section("Schutz für den Live-Betrieb") {
            Toggle("Filter-Resonanz begrenzen (Boxenschutz)", isOn: $model.limitFilterResonance)
            Toggle("Flavors dürfen Synth-Maschinen tauschen", isOn: $model.flavorChangesMachines)
            Toggle("Chromatische Filterfrequenz folgt der Note", isOn: $model.filterFollowsNote)
        }

        Section("Archive und Elektron-Projekte") {
            LabeledContent("Unterstützte Formate", value: ".pulsrackproj, .syx (Rytm & A4), .imazingapp")
            Button("Archiv oder Elektron-.syx importieren…") {
                FilePanels.openImportPanel(into: model)
            }
        }
    }
}

struct MIDISettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        DeviceSettings()

        TransportSettings()

        Section("Zwei Geräte (Analog Rytm + Analog Four)") {
            Picker("Rytm-Generation", selection: $model.midiProfile.hardwareModel) {
                ForEach(RytmHardwareModel.allCases) { hw in
                    Text(hw.rawValue).tag(hw)
                }
            }
            Toggle("14-Bit-NRPN statt 7-Bit-CC bevorzugen", isOn: $model.midiProfile.useNRPN)
        }

        Section("MIDI-Anschlüsse") {
            Picker("Analog Rytm MIDI-Ausgang", selection: $model.midiProfile.selectedOutputID) {
                Text("Offline").tag(Int32?.none)
                ForEach(model.midiOutputs) { ep in
                    Text(ep.isOverbridgePort ? "\(ep.name) (Overbridge)" : ep.name).tag(Int32?.some(ep.id))
                }
            }
            Picker("Analog Rytm MIDI-Eingang", selection: $model.midiProfile.selectedInputID) {
                Text("Keine").tag(Int32?.none)
                ForEach(model.midiInputs) { ep in
                    Text(ep.name).tag(Int32?.some(ep.id))
                }
            }
            Picker("Analog Four MIDI-Ausgang", selection: $model.a4MIDIOutputID) {
                Text("Offline / gleiches Interface").tag(Int32?.none)
                ForEach(model.midiOutputs) { ep in
                    Text(ep.name).tag(Int32?.some(ep.id))
                }
            }
            HStack {
                Text("USB-MIDI oder DIN-MIDI neben Overbridge-Mehrspur-Audio.")
                    .font(.studio)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Anschlüsse neu suchen") { model.refreshMIDIPorts() }
                    .controlSize(.small)
            }
        }

        Section("Kanäle und SysEx-Tempo") {
            Stepper("Rytm FX-Kanal: \(Int(model.midiProfile.fxChannel) + 1)", value: $model.midiProfile.fxChannel, in: 0...15).monospacedDigit()
            Stepper("Rytm Auto-Kanal: \(Int(model.midiProfile.autoChannel) + 1)", value: $model.midiProfile.autoChannel, in: 0...15).monospacedDigit()
            Stepper("Rytm Perf-Kanal: \(Int(model.midiProfile.perfChannel) + 1)", value: $model.midiProfile.perfChannel, in: 0...15).monospacedDigit()
            Stepper("SysEx-Pause: \(model.midiProfile.sysexPacingMs) ms", value: $model.midiProfile.sysexPacingMs, in: 0...250, step: 10).monospacedDigit()
        }
    }
}

struct AISettingsView: View {
    private var ai = AICoPilotController.shared

    var body: some View {
        @Bindable var ai = ai

        Section("KI-Co-Pilot für Live") {
            Picker("Anbieter", selection: Binding(
                get: { ai.provider },
                set: { ai.switchProvider($0) }
            )) {
                ForEach(AIProviderKind.allCases) { p in
                    Text(p.rawValue).tag(p)
                }
            }

            TextField("Modellname", text: $ai.modelName)
            TextField("Adresse des Endpunkts", text: $ai.endpointURL)

            if ai.provider != .ollama {
                SecureField("API-Key (\(ai.provider.envKeyName))", text: $ai.apiKey)
                if ai.provider == .openai {
                    Link("Bei OpenAI anmelden und API-Key erstellen", destination: URL(string: "https://platform.openai.com/api-keys")!)
                }
                Text(ai.keyProblem ?? "Der API-Key liegt im macOS-Schlüsselbund.")
                    .font(.studio)
                    .foregroundStyle(.secondary)
            } else {
                Text("Lokales Ollama / LM Studio braucht keinen API-Key (z. B. http://127.0.0.1:11434/v1/chat/completions).")
                    .font(.studio)
                    .foregroundStyle(.secondary)
            }
        }

        CoPilotBriefSettings()
    }
}
