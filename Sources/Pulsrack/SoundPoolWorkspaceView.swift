import SwiftData
import SwiftUI
import PulsrackKit

// MARK: - Sound Pool: the library of single sounds

struct SoundPoolWorkspaceView: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \SoundDocument.title) private var sounds: [SoundDocument]
    @State private var pendingDelete: SoundDocument?

    var body: some View {
        HStack(spacing: Space.xs) {
            library
                .gridProbe("sounds-library", area: "sounds-page", edge: nil)
            inspector
                .frame(width: 344)
        }
        .padding(Space.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .gridArea("sounds-page", inset: Space.sm)
        .confirmationDialog("„\(pendingDelete?.title ?? "")“ aus dem Sound-Pool löschen?",
                            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })) {
            Button("Löschen", role: .destructive) {
                if let doc = pendingDelete { model.deleteSound(doc) }
                pendingDelete = nil
            }
        } message: {
            Text("Das lässt sich nicht widerrufen. Dateien und Rytm bleiben unverändert.")
        }
    }

    private var shown: [SoundDocument] { model.shownSounds(sounds) }

    private var library: some View {
        @Bindable var model = model
        let rows = shown
        return VStack(spacing: 0) {
            HStack(spacing: Space.sm) {
                Text("SOUND-POOL · \(rows.count) VON \(sounds.count)")
                    .font(.studio.weight(.heavy).monospacedDigit())
                Spacer(minLength: Space.sm)
                Toggle("Nur für T\(model.selectedDrumTrack.trackNumber) \(model.selectedDrumTrack.role.code)", isOn: $model.soundsFitTrackOnly)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                TextField("Name, Maschine, Herkunft suchen", text: $model.soundSearch)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                    .frame(width: 220)
                Button("Importieren…") { FilePanels.openSoundImport(into: model) }
                    .controlSize(.small)
                    .help(".arsnd-Presets, .syx-Dumps oder ganze Ordner importieren (⇧⌘O)")
            }
            .padding(Space.sm)
            .background(StudioSurface.cardHeader)

            if sounds.isEmpty {
                ContentUnavailableView {
                    Label("Noch keine Sounds", systemImage: "waveform.circle")
                } description: {
                    Text("Importiere .arsnd-Presets oder eine Projekt-.syx, speichere den Sound einer Spur oder lies den Pool vom Rytm.")
                } actions: {
                    Button("Sounds importieren…") { FilePanels.openSoundImport(into: model) }
                        .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if rows.isEmpty {
                ContentUnavailableView("No Matching Sounds", systemImage: "magnifyingglass",
                                       description: Text("Ändere die Suche oder zeige Sounds für alle Spuren."))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Table(rows, selection: $model.selectedSoundID) {
                    TableColumn("Name") { Text($0.title).fontWeight(.semibold) }
                    TableColumn("Maschine") { Text($0.machine.name) }
                    TableColumn("Herkunft") { Text($0.origin).foregroundStyle(.secondary) }
                }
                .contextMenu(forSelectionType: PersistentIdentifier.self) { ids in
                    if let doc = sounds.first(where: { ids.contains($0.persistentModelID) }) {
                        Button("Auf Spur \(model.selectedDrumTrack.trackNumber) laden") {
                            model.selectedSoundID = doc.persistentModelID
                            model.loadSelectedSound()
                        }
                        Button("Löschen…", role: .destructive) { pendingDelete = doc }
                    }
                } primaryAction: { ids in
                    model.selectedSoundID = ids.first
                    model.loadSelectedSound()
                }
                .onDeleteCommand { pendingDelete = sounds.first { $0.persistentModelID == model.selectedSoundID } }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(StudioSurface.card)
        .overlay(Rectangle().strokeBorder(StudioSurface.hairline, lineWidth: 1))
    }

    private var selected: SoundDocument? { sounds.first { $0.persistentModelID == model.selectedSoundID } }

    private var inspector: some View {
        VStack(spacing: Space.sm) {
            trackPicker
            actions
            Divider()
            if let doc = selected, let sound = doc.sound {
                details(doc, sound)
            } else {
                ContentUnavailableView("No Sound Selected", systemImage: "hand.point.up.left",
                                       description: Text("Wähle einen Sound, um seine Werte zu sehen. Doppelklick lädt ihn."))
                    .frame(maxHeight: .infinity)
            }
        }
        .padding(Space.sm)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(StudioSurface.card)
        .overlay(Rectangle().strokeBorder(StudioSurface.hairline, lineWidth: 1))
    }

    private var trackPicker: some View {
        VStack(spacing: 2) {
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: 2) {
                    ForEach(row * 6..<(row * 6 + 6), id: \.self) { i in
                        let track = model.liveKit.tracks[i]
                        let on = model.selectedDrumTrack.trackNumber == track.trackNumber
                        StudioTile(label: "\(track.trackNumber) \(track.role.code)", tint: StudioSurface.slate,
                                           isActive: on, filled: on) { model.selectedTrackNumber = track.trackNumber }
                    }
                }
                .frame(height: 28)
            }
        }
    }

    private var actions: some View {
        let track = model.selectedDrumTrack
        let fits = selected?.sound?.fits(track.role) ?? false
        return VStack(spacing: Space.xs) {
            Button { model.loadSelectedSound() } label: {
                Text("Auf T\(track.trackNumber) \(track.role.code) laden").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!fits)
            Button { model.saveTrackAsSound() } label: {
                Text("T\(track.trackNumber) „\(track.sound.name)“ in den Pool").lineLimit(1).frame(maxWidth: .infinity)
            }
            HStack(spacing: Space.xs) {
                Button { model.sendSelectedSoundToRytm() } label: { Text("An den Rytm senden").frame(maxWidth: .infinity) }
                    .disabled(!fits || model.isSysExBusy)
                    .help("Spielt den gewählten Sound auf dieser Spur des Rytm. Der jetzige Sound wird vorher gesichert.")
                Button { model.getTrackSoundFromRytm() } label: { Text("Spur holen").frame(maxWidth: .infinity) }
                    .disabled(model.isSysExBusy)
                    .help("Nimmt den Sound, den diese Spur am Rytm spielt, in den Pool auf")
            }
            if model.isReadingPool {
                Button { model.poolRead?.cancel() } label: { Text("Lesen stoppen").frame(maxWidth: .infinity) }
            } else {
                Button { model.getSoundPoolFromRytm() } label: { Text("Sound-Pool vom Rytm holen").frame(maxWidth: .infinity) }
                    .disabled(model.isSysExBusy)
            }
            if let doc = selected, !fits {
                Text("\(doc.machine.name) läuft nicht auf \(track.role.code).")
                    .font(.studio)
                    .foregroundStyle(.secondary)
            }
            Text(model.statusMessage)
                .font(.studio)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func details(_ doc: SoundDocument, _ sound: PoolSound) -> some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(doc.title).font(.headline).lineLimit(1)
                    Text("\(doc.machine.name) · \(doc.origin)").font(.studio).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Button("Löschen…", role: .destructive) { pendingDelete = doc }
                    .controlSize(.small)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Space.sm) {
                    ForEach([RytmPageKind.synth, .sample, .filter, .amp, .lfo], id: \.self) { kind in
                        if let page = sound.track.sound.page(for: kind) {
                            VStack(alignment: .leading, spacing: Space.xs) {
                                Text(kind.title.uppercased()).font(.studioSmall.weight(.heavy)).foregroundStyle(.secondary)
                                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.xs), count: 4), spacing: Space.xs) {
                                    ForEach(Array(page.parameters.enumerated()), id: \.offset) { _, parameter in
                                        VStack(spacing: 0) {
                                            Text(parameter.shortName).font(.studioSmall).foregroundStyle(.secondary)
                                            Text(parameter.displayValue(machine: sound.machine)).font(.callout.monospacedDigit().weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, Space.xs)
                                        .background(StudioSurface.tileDark)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}
