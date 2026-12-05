import SwiftData
import SwiftUI
import PulsrackKit

/// Live sets: songs in order, each with its own Kit, Pattern and notes.
extension AppModel {
    var activeSetlist: SetlistDocument? {
        let lists = (try? container.mainContext.fetch(FetchDescriptor<SetlistDocument>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
        return lists.first { $0.persistentModelID == activeSetlistID } ?? lists.first
    }

    @discardableResult
    func createSetlist() -> SetlistDocument {
        let list = SetlistDocument(title: "Setlist \(Date.now.formatted(date: .abbreviated, time: .omitted))")
        container.mainContext.insert(list)
        saveLibrary()
        activeSetlistID = list.persistentModelID
        setEntrySelection = nil
        return list
    }

    func changeSetlist(_ change: (inout [SetEntry]) -> Void) {
        let list = activeSetlist ?? createSetlist()
        var entries = list.entries
        change(&entries)
        list.entries = entries
        saveLibrary()
    }

    func addCurrentToSetlist() {
        let entry = SetEntry(title: livePattern.name, kit: liveKit, pattern: livePattern)
        changeSetlist { $0.append(entry) }
        setEntrySelection = entry.id
        statusMessage = "„\(entry.title)“ zur Setlist hinzugefügt"
    }

    /// Puts an entry's Kit and Pattern on screen. The Rytm only gets them when you send.
    func loadSetEntry(_ id: UUID) {
        guard let entry = activeSetlist?.entries.first(where: { $0.id == id }) else { return }
        pushUndoSnapshot()
        setEntrySelection = id
        selectedKitDocID = nil
        liveKit = entry.kit
        livePattern = entry.pattern
        // Shown and, if Pulsrack plays the Four, played from the next bar. Sounds are only sent on request.
        if let kit = entry.a4Kit { liveA4Kit = kit }
        if let pattern = entry.a4Pattern {
            liveA4Pattern = pattern
            liveA4Pattern.bpm = entry.pattern.bpm
        }
        // Counted from the next full bar, where the Four's new notes begin.
        entryBar = songBar.map { $0 + 1 } ?? 0
        statusMessage = "Set: \(entry.title)"
    }

    func stepSetlist(_ delta: Int) {
        guard let entries = activeSetlist?.entries, !entries.isEmpty else { return }
        let current = entries.firstIndex { $0.id == setEntrySelection } ?? (delta > 0 ? -1 : entries.count)
        loadSetEntry(entries[min(max(current + delta, 0), entries.count - 1)].id)
    }

    func startPerforming() {
        guard let entries = activeSetlist?.entries, !entries.isEmpty else {
            statusMessage = "Die Setlist ist leer. Füge zuerst das aktuelle Kit und Pattern hinzu."
            return
        }
        loadSetEntry(entries.first { $0.id == setEntrySelection }?.id ?? entries[0].id)
        isPerforming = true
    }
}

struct SetlistWorkspaceView: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \SetlistDocument.createdAt) private var lists: [SetlistDocument]
    @State private var confirmingDelete = false

    private var list: SetlistDocument? { lists.first { $0.persistentModelID == model.activeSetlistID } ?? lists.first }

    var body: some View {
        @Bindable var model = model
        let entries = list?.entries ?? []
        HStack(spacing: Space.xs) {
            VStack(spacing: 0) {
                HStack(spacing: Space.sm) {
                    Picker("Set", selection: Binding(get: { list?.persistentModelID }, set: { model.activeSetlistID = $0; model.setEntrySelection = nil })) {
                        ForEach(lists) { Text($0.title).tag(PersistentIdentifier?.some($0.persistentModelID)) }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 280)
                    Button("Neue Setlist") { model.createSetlist() }
                    Menu("Live-Set bauen", systemImage: "wand.and.stars") {
                        Button("Show: 80 Minuten, Rytm und Four") { model.buildShowFromCurrent() }
                        Button("Show: 120 Minuten, Rytm und Four") { model.buildShowFromCurrent(minutes: 120) }
                        Divider()
                        Button("Ein Bogen: 7 Teile") { model.buildSetFromCurrent() }
                        Button("Wellen: langes Set, 25 Teile") { model.buildSetFromCurrent(arc: .waves) }
                    }
                    .fixedSize()
                    .help("Neues Set aus dem aktuellen Kit und Pattern (Ein Bogen ⌥⌘B, Wellen ⇧⌥⌘B)")
                    Menu("Bearbeiten", systemImage: "ellipsis.circle") {
                        Button("Aktuelles Kit und Pattern hinzufügen") { model.addCurrentToSetlist() }
                        Button("Setlist löschen…", role: .destructive) { confirmingDelete = true }.disabled(list == nil)
                    }
                    Spacer()
                    Button("Auftreten", systemImage: "play.fill") { model.startPerforming() }
                        .buttonStyle(.borderedProminent)
                        .disabled(entries.isEmpty)
                        .help("Bühnenansicht im ganzen Fenster (⇧⌘F)")
                }
                .controlSize(.small)
                .padding(Space.sm)
                .background(StudioSurface.cardHeader)

                if entries.isEmpty {
                    ContentUnavailableView {
                        Label("Leere Setlist", systemImage: "list.number")
                    } description: {
                        Text("Baue Kit und Pattern und füge sie hier hinzu. Jeder Eintrag behält seine eigene Kopie.")
                    } actions: {
                        Button("Show bauen: 80 Minuten, Rytm und Four") { model.buildShowFromCurrent() }.buttonStyle(.borderedProminent)
                        Button("Live-Set aus aktuellem Pattern bauen") { model.buildSetFromCurrent() }
                        Button("Wellen-Set bauen") { model.buildSetFromCurrent(arc: .waves) }
                        Button("Aktuelles Kit und Pattern hinzufügen") { model.addCurrentToSetlist() }
                    }
                    .frame(maxHeight: .infinity)
                } else {
                    List(selection: $model.setEntrySelection) {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                            HStack(spacing: Space.md) {
                                Text("\(index + 1)").font(.title3.monospacedDigit().weight(.bold)).frame(width: 32, alignment: .trailing)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.title).font(.headline)
                                    Text("\(entry.kit.name) · \(Int(entry.pattern.bpm.rounded())) BPM").font(.studio).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(entry.note.components(separatedBy: .newlines).first ?? "")
                                    .font(.studio).foregroundStyle(.secondary).lineLimit(1)
                                    .help(entry.note)
                            }
                            .padding(.vertical, Space.xs)
                            .tag(entry.id)
                        }
                        .onMove { from, to in model.changeSetlist { $0.move(fromOffsets: from, toOffset: to) } }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(StudioSurface.card)
            .gridProbe("setlist-list", area: "setlist-page", edge: nil)

            inspector(entries)
                .frame(width: 360)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(StudioSurface.card)
        }
        .padding(Space.sm)
        .gridArea("setlist-page", inset: Space.sm)
        .confirmationDialog("Setlist „\(list?.title ?? "")“ löschen?", isPresented: $confirmingDelete) {
            Button("Setlist löschen", role: .destructive) {
                if let list {
                    model.container.mainContext.delete(list)
                    model.saveLibrary()
                    model.activeSetlistID = nil
                }
            }
        }
    }

    @ViewBuilder
    private func inspector(_ entries: [SetEntry]) -> some View {
        if let list {
            Form {
                Section("Set") {
                    TextField("Name", text: Binding(get: { list.title }, set: { list.title = $0; model.saveLibrary() }))
                }
                if entries.count > 1 {
                    Section("Dramaturgie") {
                        let hints = AppModel.review(entries)
                        if hints.isEmpty {
                            Label("Der Bogen passt", systemImage: "checkmark.circle")
                        } else {
                            ForEach(hints, id: \.self) { Label($0, systemImage: "exclamationmark.triangle") }
                        }
                    }
                }
                if let entry = entries.first(where: { $0.id == model.setEntrySelection }) {
                    Section("Eintrag") {
                        TextField("Titel", text: binding(entry.id, \.title))
                        TextField("Bühnennotizen", text: binding(entry.id, \.note), axis: .vertical).lineLimit(3...8)
                    }
                    if entry.a4Kit != nil {
                        Section("Analog Four") {
                            Toggle("Pulsrack spielt den Four", isOn: Bindable(model).playsFour)
                            Button("Four-Sounds senden") {
                                model.loadSetEntry(entry.id)
                                model.sendFourSounds()
                            }
                            Text("Überschreibt die Sounds der Spuren 1–4 im Arbeitsspeicher. Vorher das Projekt am Four speichern.")
                                .font(.studio)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Section {
                        Button("Laden") { model.loadSetEntry(entry.id) }
                        Button("Durch aktuelles Kit und Pattern ersetzen") {
                            model.changeSetlist { all in
                                guard let i = all.firstIndex(where: { $0.id == entry.id }) else { return }
                                all[i].kit = model.liveKit
                                all[i].pattern = model.livePattern
                            }
                        }
                        Button("Aus der Setlist entfernen", role: .destructive) {
                            model.changeSetlist { $0.removeAll { $0.id == entry.id } }
                            model.setEntrySelection = nil
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
        } else {
            ContentUnavailableView("No Set", systemImage: "list.number")
        }
    }

    private func binding(_ id: UUID, _ key: WritableKeyPath<SetEntry, String>) -> Binding<String> {
        Binding(
            get: { list?.entries.first { $0.id == id }?[keyPath: key] ?? "" },
            set: { value in model.changeSetlist { all in
                guard let i = all.firstIndex(where: { $0.id == id }) else { return }
                all[i][keyPath: key] = value
            } })
    }
}

/// The stage view: big, quiet, and driven by the arrow keys.
struct PerformView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let entries = model.activeSetlist?.entries ?? []
        let index = entries.firstIndex { $0.id == model.setEntrySelection } ?? 0
        VStack(spacing: Space.xxl) {
            HStack {
                Text("\(model.activeSetlist?.title ?? "") · \(min(index + 1, entries.count)) von \(entries.count)")
                    .font(.title3).foregroundStyle(.secondary)
                Spacer()
                TimelineView(.everyMinute) { Text($0.date.formatted(date: .omitted, time: .shortened)).font(.title.monospacedDigit()) }
                Button("Bühnenansicht verlassen") { model.isPerforming = false }
                    .keyboardShortcut(.cancelAction)
            }
            HStack(spacing: Space.lg) {
                Label(model.midiProfile.selectedOutputID == nil ? "Rytm nicht verbunden" : "Rytm gewählt", systemImage: "drum")
                Label(model.a4MIDIOutputID == nil ? "Four nicht verbunden" : "Four gewählt", systemImage: "pianokeys")
                Label(model.midiReadOnly ? "Nur Lesen" : "Senden erlaubt", systemImage: model.midiReadOnly ? "lock.fill" : "lock.open")
                Label(model.transportState.isClockRunning ? "Pulsrack gibt Takt" : "Pulsrack-Takt aus", systemImage: "metronome")
                if model.otherClockHeard { Label("Zweiter Taktgeber!", systemImage: "exclamationmark.triangle.fill") }
                Spacer()
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            Spacer()
            if entries.indices.contains(index) {
                let entry = entries[index]
                Text(entry.title).font(.system(size: 72, weight: .bold)).lineLimit(2).minimumScaleFactor(0.4).multilineTextAlignment(.center)
                Text("\(entry.kit.name) · \(Int(entry.pattern.bpm.rounded())) BPM").font(.system(size: 32)).foregroundStyle(.secondary)
                Text(entry.note).font(.system(size: 24)).multilineTextAlignment(.center).lineLimit(6)
                if let progress = model.entryProgress(bars: entry.bars) {
                    Text(progress).font(.system(size: 32, weight: .semibold).monospacedDigit())
                }
            }
            Spacer()
            Text(entries.indices.contains(index + 1) ? "Als Nächstes: \(entries[index + 1].title)" : "Letzter Eintrag")
                .font(.title).foregroundStyle(.secondary)
            if entries.indices.contains(index + 1) {
                Text(entries[index + 1].changes(after: entries[index])).font(.title2)
            }
            HStack(spacing: Space.lg) {
                Button { model.stepSetlist(-1) } label: { Label("Zurück", systemImage: "chevron.left").frame(width: 120) }
                    .keyboardShortcut(.leftArrow, modifiers: [])
                    .disabled(index == 0)
                Button { model.togglePlayback() } label: {
                    Label(model.transportState.isPlaying ? "Stopp" : "Start", systemImage: model.transportState.isPlaying ? "stop.fill" : "play.fill")
                        .frame(width: 120)
                }
                Button { model.pushKitToRytmWorkbuffer() } label: { Text("Kit senden").frame(width: 120) }
                    .disabled(model.isSysExBusy)
                Button { model.pushPatternToRytmWorkbuffer() } label: { Text("Pattern senden").frame(width: 120) }
                    .disabled(model.isSysExBusy)
                Button { model.stepSetlist(1) } label: { Label("Weiter", systemImage: "chevron.right").frame(width: 120) }
                    .keyboardShortcut(.rightArrow, modifiers: [])
                    .buttonStyle(.borderedProminent)
                    .disabled(index >= entries.count - 1)
            }
            .controlSize(.extraLarge)
            Text(model.statusMessage).font(.title3).foregroundStyle(.secondary).lineLimit(1)
        }
        .padding(Space.section)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(StudioSurface.chassis)
    }
}
