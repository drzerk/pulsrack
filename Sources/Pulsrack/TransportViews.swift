import SwiftUI
import PulsrackKit

/// Start, Stop, tempo and pattern in the top bar.
struct TransportControls: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button { model.togglePlayback() } label: {
            Label(model.transportState.isPlaying ? "Stopp" : "Start",
                  systemImage: model.transportState.isPlaying ? "stop.fill" : "play.fill")
                .labelStyle(.iconOnly)
        }
        .help("Rytm und Four starten oder stoppen (⌥⌘T)")

        Stepper(value: Binding(get: { model.livePattern.bpm }, set: { model.setTempo($0) }), in: MIDITempo.range, step: 1) {
            Text("\(model.livePattern.bpm.formatted(.number.precision(.fractionLength(0 ... 1)))) BPM")
                .font(.studio.monospacedDigit())
        }
        .fixedSize()
        .help("Tempo (⌥⌘↑ und ⌥⌘↓)")

        Menu(model.patternSlot.map(ProjectSlotItem.slotCode(for:)) ?? "Pattern") {
            PatternSlotMenu()
        }
        .fixedSize()
        .help("Auf beiden Geräten ein gespeichertes Pattern wählen")

        if model.otherClockHeard {
            Label("Zwei Taktgeber", systemImage: "exclamationmark.triangle.fill")
                .labelStyle(.iconOnly)
                .foregroundStyle(.orange)
                .help(AppModel.otherClockWarning)
        }
    }
}

private struct PatternSlotMenu: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ForEach(0 ..< 8, id: \.self) { bank in
            Menu("Bank \(ProjectSlotItem.slotCode(for: bank * 16).prefix(1))") {
                ForEach(bank * 16 ..< bank * 16 + 16, id: \.self) { slot in
                    Button(ProjectSlotItem.slotCode(for: slot)) { model.selectPattern(slot) }
                }
            }
        }
    }
}

/// Clock and program change in Settings > MIDI & Gerät.
struct TransportSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        Section("Takt und Transport") {
            Toggle("Pulsrack gibt den Takt (MIDI-Clock)", isOn: $model.clockMaster)
            Text(model.clockMaster
                 ? "An Rytm und Four unter MIDI CONFIG > SYNC: CLOCK RECEIVE und TRANSPORT RECEIVE an, CLOCK SEND und TRANSPORT SEND aus."
                 : "Die Geräte halten ihr eigenes Tempo. Start und Stopp wirken nur mit TRANSPORT RECEIVE am Gerät.")
                .font(.studio)
                .foregroundStyle(.secondary)
            if model.clockMaster && model.midiReadOnly {
                Text("Der Takt läuft erst, wenn „Nur Lesen“ aus ist.")
                    .font(.studio)
                    .foregroundStyle(.secondary)
            }
            if model.otherClockHeard {
                Label(AppModel.otherClockWarning, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
            Toggle("Pulsrack spielt den Four (Noten auf Kanal 1–4)", isOn: $model.playsFour)
            if model.playsFour {
                Text("Nur wenn Pulsrack den Takt gibt. Wähle am Four ein leeres Pattern, sonst spielt beides. Tracks 1–4 auf MIDI-Kanal 1–4, RECEIVE NOTES an.")
                    .font(.studio)
                    .foregroundStyle(.secondary)
            }
            Stepper("Program Change zum Rytm: Kanal \(Int(model.rytmProgramChannel) + 1)", value: $model.rytmProgramChannel, in: 0 ... 15)
                .monospacedDigit()
            Stepper("Program Change zum Four: Kanal \(Int(model.a4ProgramChannel) + 1)", value: $model.a4ProgramChannel, in: 0 ... 15)
                .monospacedDigit()
            Text("Wie am Gerät unter MIDI CONFIG > CHANNELS eingestellt, mit PRG CH RECEIVE an.")
                .font(.studio)
                .foregroundStyle(.secondary)
        }
    }
}

struct TransportCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandMenu("Transport") {
            Button("Start oder Stopp") { model.togglePlayback() }
                .keyboardShortcut("t", modifiers: [.command, .option])
            Button("Fortsetzen") { model.resumeSequencers() }
                .keyboardShortcut("c", modifiers: [.command, .option])
            Divider()
            Button("Tempo erhöhen") { model.setTempo(model.livePattern.bpm + 1) }
                .keyboardShortcut(.upArrow, modifiers: [.command, .option])
            Button("Tempo senken") { model.setTempo(model.livePattern.bpm - 1) }
                .keyboardShortcut(.downArrow, modifiers: [.command, .option])
            Divider()
            Button("Nächstes Pattern wählen") { model.stepPattern(1) }
                .keyboardShortcut(.rightArrow, modifiers: [.command, .option])
            Button("Voriges Pattern wählen") { model.stepPattern(-1) }
                .keyboardShortcut(.leftArrow, modifiers: [.command, .option])
            Divider()
            Toggle("Pulsrack gibt den Takt", isOn: Bindable(model).clockMaster)
                .keyboardShortcut("k", modifiers: [.command, .option])
        }
    }
}
