import SwiftData
import SwiftUI
import PulsrackKit

enum LibraryKind: String, CaseIterable, Identifiable {
    case kit = "Kits"
    case pattern = "Patterns"
    case sound = "Sounds"
    var id: String { rawValue }
    var one: String { String(rawValue.dropLast()) }
}

/// One line of the library, whatever it holds.
struct LibraryRow: Identifiable {
    let id: PersistentIdentifier
    let kind: LibraryKind
    let title: String
    let detail: String
    let tags: String
    let rating: Int
    let isFavorite: Bool
}

/// Kits, Patterns and Sounds in one place, with tags, ratings and search.
extension AppModel {
    private func documents<T: PersistentModel>(_ type: T.Type) -> [T] {
        (try? container.mainContext.fetch(FetchDescriptor<T>())) ?? []
    }

    func libraryRows(kits: [KitDocument]? = nil, patterns: [PatternDocument]? = nil, sounds: [SoundDocument]? = nil) -> [LibraryRow] {
        var rows = (kits ?? documents(KitDocument.self)).map {
            LibraryRow(id: $0.persistentModelID, kind: .kit, title: $0.title, detail: $0.summary, tags: $0.tags, rating: $0.rating, isFavorite: $0.isFavorite)
        }
        rows += (patterns ?? documents(PatternDocument.self)).map {
            LibraryRow(id: $0.persistentModelID, kind: .pattern, title: $0.title, detail: "\(Int($0.bpm.rounded())) BPM", tags: $0.tags, rating: $0.rating, isFavorite: $0.isFavorite)
        }
        rows += (sounds ?? documents(SoundDocument.self)).map {
            LibraryRow(id: $0.persistentModelID, kind: .sound, title: $0.title, detail: "\($0.machine.name) · \($0.origin)", tags: $0.tags, rating: $0.rating, isFavorite: $0.isFavorite)
        }
        // Every word typed must appear somewhere in the line.
        let words = librarySearch.split(separator: " ").map(String.init)
        return rows.filter { row in
            (libraryKind == nil || row.kind == libraryKind) && (!libraryFavoritesOnly || row.isFavorite) && row.rating >= libraryMinRating
                && words.allSatisfy { word in [row.title, row.detail, row.tags].contains { $0.localizedStandardContains(word) } }
        }
        .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    func updateLibraryItem(_ id: PersistentIdentifier, title: String? = nil, tags: String? = nil, rating: Int? = nil, favorite: Bool? = nil) {
        let name = title?.trimmingCharacters(in: .whitespaces)
        switch container.mainContext.model(for: id) {
        case let doc as KitDocument:
            if let name, !name.isEmpty {
                var kit = doc.decodedKit
                kit.name = name
                doc.decodedKit = kit
                if selectedKitDocID == id { liveKit.name = kit.name }
            }
            doc.tags = tags ?? doc.tags
            doc.rating = rating ?? doc.rating
            doc.isFavorite = favorite ?? doc.isFavorite
        case let doc as PatternDocument:
            if let name, !name.isEmpty {
                var pattern = doc.decodedPattern
                pattern.name = name
                doc.decodedPattern = pattern
            }
            doc.tags = tags ?? doc.tags
            doc.rating = rating ?? doc.rating
            doc.isFavorite = favorite ?? doc.isFavorite
        case let doc as SoundDocument:
            if let name, !name.isEmpty, var sound = doc.sound {
                sound.name = String(name.prefix(15))
                sound.track.sound.name = sound.name
                doc.title = sound.name
                doc.fingerprint = sound.fingerprint
                doc.payloadJSON = (try? JSONEncoder().encode(sound)) ?? doc.payloadJSON
            }
            doc.tags = tags ?? doc.tags
            doc.rating = rating ?? doc.rating
            doc.isFavorite = favorite ?? doc.isFavorite
        default:
            return
        }
        saveLibrary()
    }

    func loadLibraryItem(_ id: PersistentIdentifier) {
        switch container.mainContext.model(for: id) {
        case let doc as KitDocument:
            keepVersion(kit: liveKit, reason: "Vor dem Laden eines anderen Kits")
            pushUndoSnapshot()
            loadKitDocument(doc)
        case let doc as PatternDocument:
            keepVersion(pattern: livePattern, reason: "Vor dem Laden eines anderen Patterns")
            pushUndoSnapshot()
            livePattern = doc.decodedPattern
            statusMessage = "Pattern geladen: \(livePattern.name)"
        case is SoundDocument:
            selectedSoundID = id
            loadSelectedSound()
        default:
            break
        }
    }

    func deleteLibraryItem(_ id: PersistentIdentifier) {
        if librarySelection == id { librarySelection = nil }
        switch container.mainContext.model(for: id) {
        case let doc as KitDocument: deleteKitDocument(doc)
        case let doc as SoundDocument: deleteSound(doc)
        case let doc as PatternDocument:
            container.mainContext.delete(doc)
            saveLibrary()
        default: break
        }
    }

    func saveCurrentPatternToLibrary() {
        var copy = livePattern
        copy.id = UUID()
        let doc = PatternDocument(pattern: copy)
        container.mainContext.insert(doc)
        saveLibrary()
        librarySelection = doc.persistentModelID
        statusMessage = "Pattern „\(copy.name)“ in der Bibliothek gespeichert"
    }

    func saveLibrary() {
        do { try container.mainContext.save() } catch { statusMessage = "Bibliothek konnte nicht gespeichert werden: \(error.localizedDescription)" }
    }
}

// MARK: - The page

struct LibraryWorkspaceView: View {
    @Environment(AppModel.self) private var model
    @Query private var kits: [KitDocument]
    @Query private var patterns: [PatternDocument]
    @Query private var sounds: [SoundDocument]
    @State private var pendingDelete: LibraryRow?

    var body: some View {
        @Bindable var model = model
        let rows = model.libraryRows(kits: kits, patterns: patterns, sounds: sounds)
        HStack(spacing: Space.xs) {
            VStack(spacing: 0) {
                HStack(spacing: Space.sm) {
                    Picker("Art", selection: $model.libraryKind) {
                        Text("Alle").tag(LibraryKind?.none)
                        ForEach(LibraryKind.allCases) { Text($0.rawValue).tag(LibraryKind?.some($0)) }
                    }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                    Toggle("Favoriten", isOn: $model.libraryFavoritesOnly).toggleStyle(.checkbox)
                    Picker("Bewertung", selection: $model.libraryMinRating) {
                        Text("Jede Bewertung").tag(0)
                        ForEach(1...5, id: \.self) { Text(String(repeating: "★", count: $0) + " und mehr").tag($0) }
                    }
                    .labelsHidden().fixedSize()
                    TextField("Namen, Tags, Maschinen suchen", text: $model.librarySearch)
                        .textFieldStyle(.roundedBorder)
                    Menu("Hinzufügen") {
                        Button("Aktuelles Pattern") { model.saveCurrentPatternToLibrary() }
                        Button("Kopie des aktuellen Kits") { model.duplicateActiveKit() }
                        Button("Sound der gewählten Spur") { model.saveTrackAsSound() }
                        Divider()
                        Button("Sounds importieren…") { FilePanels.openSoundImport(into: model) }
                        Button("Archiv oder .syx importieren…") { FilePanels.openImportPanel(into: model) }
                    }
                    .fixedSize()
                }
                .controlSize(.small)
                .padding(Space.sm)
                .background(StudioSurface.cardHeader)

                if rows.isEmpty {
                    ContentUnavailableView("Nothing Found", systemImage: "books.vertical",
                                           description: Text("Ändere Suche oder Filter, oder füge etwas hinzu."))
                        .frame(maxHeight: .infinity)
                } else {
                    Table(rows, selection: $model.librarySelection) {
                        TableColumn("★") { row in
                            Button {
                                model.updateLibraryItem(row.id, favorite: !row.isFavorite)
                            } label: {
                                Image(systemName: row.isFavorite ? "star.fill" : "star")
                                    .foregroundStyle(row.isFavorite ? StudioSurface.amber : .secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Favorit")
                        }
                        .width(24)
                        TableColumn("Name") { Text($0.title).fontWeight(.semibold) }
                        TableColumn("Art") { Text($0.kind.one) }.width(64)
                        TableColumn("Details") { Text($0.detail).foregroundStyle(.secondary).lineLimit(1) }
                        TableColumn("Tags") { Text($0.tags) }
                        TableColumn("Bewertung") { Text(String(repeating: "★", count: $0.rating)).foregroundStyle(StudioSurface.amber) }.width(80)
                    }
                    .contextMenu(forSelectionType: PersistentIdentifier.self) { ids in
                        if let row = rows.first(where: { ids.contains($0.id) }) {
                            Button("Laden") { model.loadLibraryItem(row.id) }
                            Button("Löschen…", role: .destructive) { pendingDelete = row }
                        }
                    } primaryAction: { ids in
                        if let id = ids.first { model.loadLibraryItem(id) }
                    }
                    .onDeleteCommand { pendingDelete = rows.first { $0.id == model.librarySelection } }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(StudioSurface.card)
            .gridProbe("library-list", area: "library-page", edge: nil)

            Group {
                if let row = rows.first(where: { $0.id == model.librarySelection }) {
                    LibraryInspector(row: row) { pendingDelete = row }.id(row.id)
                } else {
                    ContentUnavailableView("Nothing Selected", systemImage: "tag",
                                           description: Text("Wähle eine Zeile, um sie zu benennen, zu taggen und zu bewerten."))
                }
            }
            .frame(width: 320)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(StudioSurface.card)
        }
        .padding(Space.sm)
        .gridArea("library-page", inset: Space.sm)
        .confirmationDialog("„\(pendingDelete?.title ?? "")“ aus der Bibliothek löschen?",
                            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })) {
            Button("Löschen", role: .destructive) {
                if let row = pendingDelete { model.deleteLibraryItem(row.id) }
                pendingDelete = nil
            }
        } message: {
            Text("Eine Sicherung unter Einstellungen > Sicherung holt es zurück. Der Rytm bleibt unverändert.")
        }
    }
}

private struct LibraryInspector: View {
    @Environment(AppModel.self) private var model
    let row: LibraryRow
    let onDelete: () -> Void
    @State private var name = ""
    @State private var tags = ""

    var body: some View {
        Form {
            Section(row.kind.one) {
                TextField("Name", text: $name).onSubmit { model.updateLibraryItem(row.id, title: name) }
                TextField("Tags", text: $tags, prompt: Text("techno, dark, live"))
                    .onChange(of: tags) { model.updateLibraryItem(row.id, tags: tags) }
                Picker("Bewertung", selection: Binding(get: { row.rating }, set: { model.updateLibraryItem(row.id, rating: $0) })) {
                    Text("Keine").tag(0)
                    ForEach(1...5, id: \.self) { Text(String(repeating: "★", count: $0)).tag($0) }
                }
                Toggle("Favorit", isOn: Binding(get: { row.isFavorite }, set: { model.updateLibraryItem(row.id, favorite: $0) }))
                Text(row.detail).font(.studio).foregroundStyle(.secondary)
            }
            Section {
                Button(row.kind == .sound ? "Auf Spur \(model.selectedDrumTrack.trackNumber) laden" : "Laden") { model.loadLibraryItem(row.id) }
                Button("Löschen…", role: .destructive, action: onDelete)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .onAppear { name = row.title; tags = row.tags }
        .onDisappear { if name != row.title, !name.isEmpty { model.updateLibraryItem(row.id, title: name) } }
    }
}
