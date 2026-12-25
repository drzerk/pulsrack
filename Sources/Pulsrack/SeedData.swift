import Foundation
import SwiftData
import PulsrackKit

/// Sample studio data for `APP_SEED=1` snapshot runs (only ever touches `/tmp` stores).
@MainActor
enum SeedData {
    static func insertIfRequested(into model: AppModel) {
        guard ProcessInfo.processInfo.environment["APP_SEED"] == "1" else { return }
        guard Store.isOverridden else {
            print("APP_SEED ignored: APP_STORE must be a file in /tmp")
            return
        }
        let context = model.container.mainContext
        guard ((try? context.fetchCount(FetchDescriptor<KitDocument>())) ?? 0) == 0 else { return }

        // If the user's real Collider.imazingapp is readable, load its authentic presets into the snapshot store!
        let archiveURL = URL(fileURLWithPath: "/Users/a/Documents/elektron collider/Collider.imazingapp")
        if FileManager.default.isReadableFile(atPath: archiveURL.path),
           let imported = try? ColliderArchiveImporter.importFromURL(archiveURL),
           !imported.kits.isEmpty {
            model.insertImportedResult(imported)
        } else {
            let specs: [(String, KitFlavor, UInt64)] = [
                ("Berlin Warehouse 1.70", .subs, 11),
                ("DVCO Acid Line", .tonal, 22),
                ("Transient Electro", .snap, 33),
                ("Overdriven Industrial", .dirty, 44),
                ("Dub Chord Space", .dark, 55),
                ("HH Lab Shimmer", .sparkle, 66),
            ]
            var createdDocs: [KitDocument] = []
            for (title, flavor, seed) in specs {
                var kit = GeneratorEngine.applyFlavor(flavor, to: RytmKit(name: title), limitFilterResonance: true, seed: seed)
                kit = GeneratorEngine.randomizeScenes(in: kit, seed: seed)
                kit = GeneratorEngine.randomizePerformances(in: kit, seed: seed + 1)
                let doc = KitDocument(kit: kit)
                context.insert(doc)
                createdDocs.append(doc)
            }
            try? context.save()
            if let first = createdDocs.first {
                model.loadKitDocument(first)
            }
        }

        // Real presets if this Mac has them, else the sounds of the seeded Kit.
        let presets = URL(fileURLWithPath: "/Users/a/Documents/ELEKTRON PROJEKTE - ANOTHER MASCHINES/BERLIN KIT AR/Berlin Kit Sounds")
        if FileManager.default.isReadableFile(atPath: presets.path) {
            model.importSounds(from: [presets])
        } else {
            model.addSounds(model.liveKit.tracks.map { PoolSound(track: $0, origin: model.liveKit.name) })
        }
        model.selectedSoundID = model.allSounds().first?.persistentModelID

        // A set, versions and tags so the new pages show something.
        model.saveCurrentPatternToLibrary()
        model.addCurrentToSetlist()
        model.addCurrentToSetlist()
        model.changeSetlist { entries in
            entries[0].title = "Opening"
            entries[0].note = "Filter closed, bring the kick in after 16 bars."
            entries[1].title = "Peak"
        }
        model.setEntrySelection = model.activeSetlist?.entries.first?.id
        model.keepVersion(kit: model.liveKit, reason: "Kept by hand")
        model.liveKit.tracks[1].level = 96
        model.historySelection = model.versions().first?.persistentModelID
        // Two sends for the History page: one can be taken back, one has lost its backup file.
        if Store.isOverridden,
           let backup = try? model.backUp(ElektronSysEx.Dump(object: .kit, isWorking: true, number: 0, raw: [0])) {
            model.log(.verified, object: .pattern, number: 0, backup: backup.appendingPathExtension("missing"))
            model.log(.verified, object: .kit, number: 0, backup: backup)
        }
        if let row = model.libraryRows().first {
            model.updateLibraryItem(row.id, tags: "techno, live", rating: 4, favorite: true)
            model.librarySelection = row.id
        }

        // Showcase an OS 1.70 machine & locks + macros for rich, realistic snapshots
        model.liveKit.tracks[0].isLocked = true
        model.liveKit.tracks[1].sound.filterPage.parameters[4].isLocked = true
        model.liveKit = GeneratorEngine.randomizeScenes(in: model.liveKit, seed: 77)
        model.liveKit = GeneratorEngine.randomizePerformances(in: model.liveKit, seed: 88)
        model.liveKit.scenes[0].isLocked = true
        model.liveKit.performances[0].isLocked = true
        model.liveKit.performances[0].depth = 72
        model.liveKit.performances[2].depth = 44
        model.liveKit.activeSceneIndex = 0
        model.livePattern = GeneratorEngine.applyDillaHumanize(
            to: GeneratorEngine.applyGroove(.techno, to: RytmPattern(name: "Warehouse A01"), seed: 12),
            seed: 19
        )
    }
}
