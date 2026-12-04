import SwiftUI
import ColliderKit

/// The first minutes: connect the Rytm, prove that it answers, and learn what is safe.
struct SetupAssistant: View {
    static let doneKey = "setup.done"

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var step = 0
    @State private var testResult = ""
    @State private var testing = false

    private let titles = ["Welcome", "Connect the Rytm", "Test the Connection", "Ready"]

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: Space.lg) {
            Text("Step \(step + 1) of \(titles.count)").font(.studio).foregroundStyle(.secondary)
            Text(titles[step]).font(.title2.weight(.semibold))
            Group {
                switch step {
                case 0:
                    VStack(alignment: .leading, spacing: Space.md) {
                        Label("Edit Kits, Patterns and Sounds on a large screen", systemImage: "dial.medium")
                        Label("Mix, record and run a live set", systemImage: "slider.vertical.3")
                        Label("Collider never writes a saved slot on the Rytm. It sends to working memory and saves a backup first.", systemImage: "checkmark.shield")
                    }
                case 1:
                    Form {
                        Picker("MIDI to the Rytm", selection: $model.midiProfile.selectedOutputID) {
                            Text("None").tag(Int32?.none)
                            ForEach(model.midiOutputs) { Text($0.name).tag(Int32?.some($0.id)) }
                        }
                        Picker("MIDI from the Rytm", selection: $model.midiProfile.selectedInputID) {
                            Text("None").tag(Int32?.none)
                            ForEach(model.midiInputs) { Text($0.name).tag(Int32?.some($0.id)) }
                        }
                        Button("Search Again") { model.refreshMIDIPorts() }
                    }
                    .formStyle(.grouped)
                    .scrollContentBackground(.hidden)
                case 2:
                    VStack(alignment: .leading, spacing: Space.md) {
                        Text("Collider asks the Rytm for the Kit in its working memory. This only reads; nothing changes.")
                        Button("Ask the Rytm") { test() }
                            .buttonStyle(.borderedProminent)
                            .disabled(testing || model.midiProfile.selectedInputID == nil || model.midiProfile.selectedOutputID == nil)
                        Text(testResult.isEmpty ? "No test yet. You can also skip this and connect later." : testResult)
                            .foregroundStyle(.secondary)
                    }
                default:
                    VStack(alignment: .leading, spacing: Space.md) {
                        Label("Save your Rytm project before you send anything for the first time.", systemImage: "externaldrive")
                        Label("⌘Z undoes. History keeps earlier versions. Settings > Backup restores the library.", systemImage: "clock.arrow.circlepath")
                        Label("Help > Collider Help lists the shortcuts.", systemImage: "questionmark.circle")
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 216, alignment: .topLeading)
            HStack {
                Button("Skip Setup") { finish() }.keyboardShortcut(.cancelAction)
                Spacer()
                if step > 0 { Button("Back") { step -= 1 } }
                Button(step == titles.count - 1 ? "Done" : "Continue") {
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
        testing = true
        testResult = "Waiting for the Rytm…"
        Task {
            defer { testing = false }
            guard let dump = await model.fetchWorking(.kit) else {
                testResult = "No answer. Check the USB cable, the two MIDI ports above, and that no other program holds them."
                return
            }
            if let kit = RytmDeviceKit(raw: dump.raw) {
                testResult = "The Rytm answered: Kit “\(kit.kit().name)”, format \(kit.formatName)."
            } else {
                testResult = "The Rytm answered, but with a Kit format Collider does not know."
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
        ("⌘1 … ⌘9, ⌘B, ⌘0, ⌘Y", "Pages, in the order of the rail"),
        ("⇧⌘G / ⇧⌘P", "Get / send the Kit"),
        ("⌘Z / ⇧⌘Z", "Undo / redo"),
        ("⌥⌘R", "Start or stop recording"),
        ("⌥⌘M", "Auto Mix for live"),
        ("⇧⌘F", "Stage view; arrows change the entry, Esc leaves"),
        ("⇧⌘O", "Import sounds"),
        ("⌥⌘I", "Import a MIDI file into the Pattern; or drop it on the window"),
        ("⌘U", "Plugins: Audio Units and MIDI files per track"),
        ("⌘K", "AI Co-Pilot"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            Text("Collider Help").font(.title2.weight(.semibold))
            Grid(alignment: .leading, horizontalSpacing: Space.lg, verticalSpacing: Space.sm) {
                ForEach(rows, id: \.0) { key, text in
                    GridRow {
                        Text(key).font(.body.monospaced())
                        Text(text)
                    }
                }
            }
            Divider()
            Text("Sending changes only the Rytm's working memory; save on the device to keep it. Before each send, the previous state is written to the Backups folder. VU meters, Auto Mix and recording of single tracks need an audio input per track, which the Rytm offers with Overbridge.")
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(Space.xxl)
        .frame(width: 600)
        .noInitialFocus()
    }
}
