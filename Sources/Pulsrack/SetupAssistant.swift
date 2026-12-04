import SwiftUI
import PulsrackKit

/// The first minutes: connect the Rytm, prove that it answers, and learn what is safe.
struct SetupAssistant: View {
    static let doneKey = "setup.done"

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var step = 0
    @State private var testResult = ""
    @State private var testing = false

    private let titles = ["Willkommen", "Rytm verbinden", "Verbindung testen", "Fertig"]

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: Space.lg) {
            Text("Schritt \(step + 1) von \(titles.count)").font(.studio).foregroundStyle(.secondary)
            Text(titles[step]).font(.title2.weight(.semibold))
            Group {
                switch step {
                case 0:
                    VStack(alignment: .leading, spacing: Space.md) {
                        Label("Kits, Patterns und Sounds auf großem Bildschirm bearbeiten", systemImage: "dial.medium")
                        Label("Mischen, aufnehmen und ein Live-Set fahren", systemImage: "slider.vertical.3")
                        Label("Pulsrack schreibt nie in einen gespeicherten Platz am Rytm. Es sendet in den Arbeitsspeicher und sichert vorher.", systemImage: "checkmark.shield")
                    }
                case 1:
                    Form {
                        Picker("MIDI zum Rytm", selection: $model.midiProfile.selectedOutputID) {
                            Text("Keine").tag(Int32?.none)
                            ForEach(model.midiOutputs) { Text($0.name).tag(Int32?.some($0.id)) }
                        }
                        Picker("MIDI vom Rytm", selection: $model.midiProfile.selectedInputID) {
                            Text("Keine").tag(Int32?.none)
                            ForEach(model.midiInputs) { Text($0.name).tag(Int32?.some($0.id)) }
                        }
                        Button("Erneut suchen") { model.refreshMIDIPorts() }
                    }
                    .formStyle(.grouped)
                    .scrollContentBackground(.hidden)
                case 2:
                    VStack(alignment: .leading, spacing: Space.md) {
                        Text("Pulsrack fragt den Rytm nach dem Kit im Arbeitsspeicher. Das liest nur; nichts ändert sich.")
                        Button("Rytm fragen") { test() }
                            .buttonStyle(.borderedProminent)
                            .disabled(testing || model.isSysExBusy || model.midiProfile.selectedInputID == nil || model.midiProfile.selectedOutputID == nil)
                        Text(testResult.isEmpty ? "Noch kein Test. Du kannst ihn auch überspringen und später verbinden." : testResult)
                            .foregroundStyle(.secondary)
                    }
                default:
                    VStack(alignment: .leading, spacing: Space.md) {
                        Label("Speichere dein Rytm-Projekt, bevor du zum ersten Mal etwas sendest.", systemImage: "externaldrive")
                        Label("⌘Z macht rückgängig. Der Verlauf behält frühere Versionen. Einstellungen > Sicherung stellt die Bibliothek wieder her.", systemImage: "clock.arrow.circlepath")
                        Label("Hilfe > Pulsrack-Hilfe zeigt die Tastenkürzel.", systemImage: "questionmark.circle")
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 216, alignment: .topLeading)
            HStack {
                Button("Überspringen") { finish() }.keyboardShortcut(.cancelAction)
                Spacer()
                if step > 0 { Button("Zurück") { step -= 1 } }
                Button(step == titles.count - 1 ? "Fertig" : "Weiter") {
                    if step == titles.count - 1 { finish() } else { step += 1 }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(Space.xxl)
        .frame(width: 560)
        .noInitialFocus()
    }

    private func test() {
        guard model.canTransfer else {
            testResult = model.statusMessage
            return
        }
        model.isSysExBusy = true
        testing = true
        testResult = "Warte auf den Rytm…"
        Task {
            defer { testing = false; model.isSysExBusy = false }
            guard let dump = await model.fetchWorking(.kit) else {
                testResult = "Keine Antwort. Prüfe USB-Kabel, die beiden MIDI-Anschlüsse oben und ob ein anderes Programm sie belegt."
                return
            }
            if let kit = RytmDeviceKit(raw: dump.raw) {
                testResult = "Der Rytm hat geantwortet: Kit „\(kit.kit().name)“, Format \(kit.formatName)."
            } else {
                testResult = "Der Rytm hat geantwortet, aber mit einem Kit-Format, das Pulsrack nicht kennt."
            }
        }
    }

    private func finish() {
        if !Store.isOverridden { UserDefaults.standard.set(true, forKey: Self.doneKey) }
        model.saveSession()
        dismiss()
    }
}

struct HelpSheet: View {
    @Environment(\.dismiss) private var dismiss

    private let rows: [(String, String)] = [
        ("⌘1 … ⌘9, ⌘B, ⌘0, ⌘Y", "Seiten in der Reihenfolge der Leiste"),
        ("⇧⌘G / ⇧⌘P", "Kit holen / senden"),
        ("⌘Z / ⇧⌘Z", "Widerrufen / wiederholen"),
        ("⌥⌘R", "Aufnahme starten oder stoppen"),
        ("⌥⌘M", "Auto-Mix für Live"),
        ("⇧⌘F", "Bühnenansicht; Pfeile wechseln den Eintrag, Esc verlässt sie"),
        ("⇧⌘O", "Sounds importieren"),
        ("⌥⌘I", "MIDI-Datei ins Pattern importieren; oder aufs Fenster ziehen"),
        ("⌘U", "Plugins: Audio Units und MIDI-Dateien pro Spur"),
        ("⌘K", "KI-Co-Pilot"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            Text("Pulsrack-Hilfe").font(.title2.weight(.semibold))
            Grid(alignment: .leading, horizontalSpacing: Space.lg, verticalSpacing: Space.sm) {
                ForEach(rows, id: \.0) { key, text in
                    GridRow {
                        Text(key).font(.body.monospaced())
                        Text(text)
                    }
                }
            }
            Divider()
            Text("Senden ändert nur den Arbeitsspeicher des Rytm; zum Behalten am Gerät speichern. Vor jedem Senden landet der vorherige Stand im Ordner „Backups“. VU-Meter, Auto-Mix und Einzelspur-Aufnahme brauchen je Spur einen Audio-Eingang, den der Rytm mit Overbridge bietet.")
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Schließen") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(Space.xxl)
        .frame(width: 600)
        .noInitialFocus()
    }
}
