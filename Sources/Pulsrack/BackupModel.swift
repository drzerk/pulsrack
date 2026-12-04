import AppKit
import SwiftData
import SwiftUI
import PulsrackKit

/// The whole library and session in one file.
struct LibraryBackup: Codable {
    struct Item: Codable, Equatable {
        var uuid: UUID
        var title: String
        var payload: Data
        var tags: String = ""
        var rating: Int = 0
        var isFavorite: Bool = false
    }
    var format = 1
    var createdAt = Date.now
    var kits: [Item] = []
    var patterns: [Item] = []
    var sounds: [Item] = []
    var banks: [Item] = []
    var setlists: [Item] = []
    var session: SessionState?

    /// Equal apart from the time it was made.
    func holdsTheSame(as other: LibraryBackup) -> Bool {
        kits == other.kits && patterns == other.patterns && sounds == other.sounds && banks == other.banks
            && setlists == other.setlists && session == other.session
    }

    var isEmpty: Bool { kits.isEmpty && patterns.isEmpty && sounds.isEmpty && setlists.isEmpty }
}

struct BackupFile: Identifiable {
    var url: URL
    var date: Date
    var size: Int
    var id: URL { url }
}

extension AppModel {
    static let backupsKept = 30

    var libraryBackupFolder: URL {
        Store.url.deletingLastPathComponent()
            .appending(path: Store.isOverridden ? "Pulsrack-test-library-backups" : "Bibliotheks-Sicherungen", directoryHint: .isDirectory)
    }

    func makeBackup() throws -> LibraryBackup {
        let context = container.mainContext
        func all<T: PersistentModel>(_ type: T.Type) throws -> [T] { try context.fetch(FetchDescriptor<T>()) }
        var backup = LibraryBackup()
        backup.kits = try all(KitDocument.self).map { .init(uuid: $0.uuid, title: $0.title, payload: $0.payloadJSON, tags: $0.tags, rating: $0.rating, isFavorite: $0.isFavorite) }
        backup.patterns = try all(PatternDocument.self).map { .init(uuid: $0.uuid, title: $0.title, payload: $0.payloadJSON, tags: $0.tags, rating: $0.rating, isFavorite: $0.isFavorite) }
        backup.sounds = try all(SoundDocument.self).map { .init(uuid: $0.uuid, title: $0.title, payload: $0.payloadJSON, tags: $0.tags, rating: $0.rating, isFavorite: $0.isFavorite) }
        backup.banks = try all(SnapshotBankDocument.self).map { .init(uuid: $0.uuid, title: $0.title, payload: $0.payloadJSON) }
        backup.setlists = try all(SetlistDocument.self).map { .init(uuid: $0.uuid, title: $0.title, payload: $0.payloadJSON) }
        for list in [\LibraryBackup.kits, \.patterns, \.sounds, \.banks, \.setlists] { backup[keyPath: list].sort { $0.uuid.uuidString < $1.uuid.uuidString } }
        backup.session = sessionState
        return backup
    }

    func backupFiles() -> [BackupFile] {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
        let urls = (try? FileManager.default.contentsOfDirectory(at: libraryBackupFolder, includingPropertiesForKeys: Array(keys))) ?? []
        return urls.filter { ["pulsrackbackup", "colliderbackup"].contains($0.pathExtension) }.map {
            let values = try? $0.resourceValues(forKeys: keys)
            return BackupFile(url: $0, date: values?.contentModificationDate ?? .distantPast, size: values?.fileSize ?? 0)
        }
        .sorted { $0.url.lastPathComponent > $1.url.lastPathComponent }
    }

    static func readBackup(_ url: URL) throws -> LibraryBackup {
        try JSONDecoder().decode(LibraryBackup.self, from: Data(contentsOf: url))
    }

    @discardableResult
    func writeBackup() throws -> URL {
        try FileManager.default.createDirectory(at: libraryBackupFolder, withIntermediateDirectories: true)
        let stamp = Date.now.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: true).timeSeparator(.omitted))
        let url = libraryBackupFolder.appending(path: "Library \(stamp).pulsrackbackup")
        try JSONEncoder().encode(makeBackup()).write(to: url, options: .atomic)
        for old in backupFiles().dropFirst(Self.backupsKept) { try? FileManager.default.removeItem(at: old.url) }
        return url
    }

    /// An empty library never replaces history: nothing is written for it.
    func backUpLibraryIfChanged() {
        do {
            let now = try makeBackup()
            guard !now.isEmpty else { return }
            if let last = backupFiles().first, let before = try? Self.readBackup(last.url), now.holdsTheSame(as: before) { return }
            try writeBackup()
        } catch {
            statusMessage = "Automatische Sicherung fehlgeschlagen: \(error.localizedDescription)"
        }
    }

    /// Only adds. What is missing comes back; what has since changed comes back as a second copy.
    func restoreBackup(_ url: URL) {
        let backup: LibraryBackup
        do { backup = try Self.readBackup(url) } catch {
            statusMessage = "Diese Sicherung ist nicht lesbar. Nichts geändert."
            return
        }
        let context = container.mainContext
        var added = 0
        func items<T: PersistentModel>(_ type: T.Type) -> [T] { (try? context.fetch(FetchDescriptor<T>())) ?? [] }
        let suffix = " (restored)"
        /// What an entry says, however it was written: key order, identity and the restore suffix do not count.
        func content(_ payload: Data) -> Data {
            guard var object = try? JSONSerialization.jsonObject(with: payload, options: .fragmentsAllowed) else { return payload }
            if var fields = object as? [String: Any] {
                fields["id"] = nil
                if let name = fields["name"] as? String { fields["name"] = name.replacingOccurrences(of: suffix, with: "") }
                object = fields
            }
            return (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .fragmentsAllowed])) ?? payload
        }
        func missing(_ list: [LibraryBackup.Item], _ have: [(UUID, Data)]) -> [(item: LibraryBackup.Item, isCopy: Bool)] {
            let known = Set(have.map { content($0.1) }), ids = Set(have.map(\.0))
            return list.filter { !known.contains(content($0.payload)) }.map { ($0, ids.contains($0.uuid)) }
        }
        for (item, isCopy) in missing(backup.kits, items(KitDocument.self).map { ($0.uuid, $0.payloadJSON) }) {
            guard var kit = (try? JSONDecoder().decode(RytmKit.self, from: item.payload))?.current else { continue }
            if isCopy { kit.id = UUID(); kit.name += suffix }
            let doc = KitDocument(kit: kit, isFavorite: item.isFavorite)
            doc.tags = item.tags; doc.rating = item.rating
            context.insert(doc); added += 1
        }
        for (item, isCopy) in missing(backup.patterns, items(PatternDocument.self).map { ($0.uuid, $0.payloadJSON) }) {
            guard var pattern = try? JSONDecoder().decode(RytmPattern.self, from: item.payload) else { continue }
            if isCopy { pattern.id = UUID(); pattern.name += suffix }
            let doc = PatternDocument(pattern: pattern)
            doc.tags = item.tags; doc.rating = item.rating; doc.isFavorite = item.isFavorite
            context.insert(doc); added += 1
        }
        let sounds = backup.sounds.compactMap { item in (try? JSONDecoder().decode(PoolSound.self, from: item.payload)).map { (item, $0) } }
        var known = Set(items(SoundDocument.self).map(\.fingerprint))
        for (item, sound) in sounds where known.insert(sound.fingerprint).inserted {
            let doc = SoundDocument(sound: sound)
            doc.tags = item.tags; doc.rating = item.rating; doc.isFavorite = item.isFavorite
            context.insert(doc); added += 1
        }
        for (item, _) in missing(backup.banks, items(SnapshotBankDocument.self).map { ($0.uuid, $0.payloadJSON) }) {
            guard let bank = (try? JSONDecoder().decode(RytmSnapshotBank.self, from: item.payload))?.current else { continue }
            context.insert(SnapshotBankDocument(bank: bank)); added += 1
        }
        for (item, isCopy) in missing(backup.setlists, items(SetlistDocument.self).map { ($0.uuid, $0.payloadJSON) }) {
            guard let entries = try? JSONDecoder().decode([SetEntry].self, from: item.payload) else { continue }
            let doc = SetlistDocument(title: isCopy ? item.title + suffix : item.title, entries: entries)
            if !isCopy { doc.uuid = item.uuid }
            context.insert(doc); added += 1
        }
        saveLibrary()
        statusMessage = added == 0 ? "Alles aus dieser Sicherung ist schon in der Bibliothek." : "\(added) Einträge aus der Sicherung wiederhergestellt"
    }
}

struct BackupSettings: View {
    @Environment(AppModel.self) private var model
    @State private var files: [BackupFile] = []
    @State private var chosen: URL?

    var body: some View {
        Section {
            Text("Pulsrack sichert Bibliothek und Sitzung beim Start und beim Beenden, wenn sich etwas geändert hat. Die letzten \(AppModel.backupsKept) bleiben erhalten.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Picker("Sicherung", selection: $chosen) {
                if files.isEmpty { Text("Noch keine").tag(URL?.none) }
                ForEach(files) { file in
                    Text("\(file.date.formatted(date: .abbreviated, time: .shortened)) · \(file.size.formatted(.byteCount(style: .file)))")
                        .tag(URL?.some(file.url))
                }
            }
            HStack {
                Button("Jetzt sichern") {
                    do { try model.writeBackup(); model.statusMessage = "Bibliothek gesichert" } catch { model.statusMessage = "Sicherung fehlgeschlagen: \(error.localizedDescription)" }
                    reload()
                }
                Button("Wiederherstellen") { if let chosen { model.restoreBackup(chosen) } }
                    .disabled(chosen == nil)
                    .help("Ergänzt, was fehlt. Nichts in der Bibliothek wird entfernt oder überschrieben.")
                Button("Im Finder zeigen") {
                    try? FileManager.default.createDirectory(at: model.libraryBackupFolder, withIntermediateDirectories: true)
                    NSWorkspace.shared.activateFileViewerSelecting([chosen ?? model.libraryBackupFolder])
                }
                Button("Aus Datei wiederherstellen…") {
                    let panel = NSOpenPanel()
                    panel.title = "Pulsrack-Sicherung wiederherstellen"
                    if panel.runModal() == .OK, let url = panel.url { model.restoreBackup(url) }
                }
            }
        } header: {
            Text("Bibliotheks-Sicherungen")
        } footer: {
            Text(model.statusMessage)
        }
        .onAppear { reload() }
    }

    private func reload() {
        files = model.backupFiles()
        chosen = files.first?.url
    }
}
