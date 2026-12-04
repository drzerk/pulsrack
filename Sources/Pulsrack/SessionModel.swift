import AppKit
import Foundation
import SwiftData
import PulsrackKit

/// Everything on screen that is not a library document: it must survive a restart.
struct SessionState: Codable, Equatable {
    var kit: RytmKit
    var pattern: RytmPattern
    var a4Kit: A4Kit
    var a4Pattern: A4Pattern
    var projectA: ElektronProject
    var projectB: ElektronProject
    var snapshots: RytmSnapshotBank
    var patternSnapshots: [RytmPattern?]
    var midi: RytmMIDIProfile
    var a4Output: Int32?
    var openKit: UUID?
    var root: MusicalRoot
    var scale: MusicalScale
    var limitResonance: Bool
}

extension AppModel {
    /// Beside the database, so tests with their own store never see the real session.
    var sessionURL: URL { Store.url.deletingPathExtension().appendingPathExtension("session.json") }

    var sessionState: SessionState {
        let open = selectedKitDocID.flatMap { id in
            (try? container.mainContext.fetch(FetchDescriptor<KitDocument>()))?.first { $0.persistentModelID == id }?.uuid
        }
        return SessionState(kit: liveKit, pattern: livePattern, a4Kit: liveA4Kit, a4Pattern: liveA4Pattern,
                            projectA: projectA, projectB: projectB, snapshots: liveBank, patternSnapshots: patternSnapshots,
                            midi: midiProfile, a4Output: a4MIDIOutputID, openKit: open, root: musicalRoot, scale: musicalScale,
                            limitResonance: limitFilterResonance)
    }

    func saveSession() {
        do {
            try JSONEncoder().encode(sessionState).write(to: sessionURL, options: .atomic)
        } catch {
            statusMessage = "Sitzung konnte nicht gespeichert werden: \(error.localizedDescription)"
        }
    }

    /// False when there is no session, or it cannot be read; the file is then set aside, not overwritten.
    @discardableResult
    func restoreSession() -> Bool {
        guard let data = try? Data(contentsOf: sessionURL) else { return false }
        guard let state = try? JSONDecoder().decode(SessionState.self, from: data) else {
            let aside = sessionURL.deletingPathExtension().appendingPathExtension("unreadable-\(Int(Date.now.timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: sessionURL, to: aside)
            statusMessage = "Die letzte Sitzung war nicht lesbar. Sie liegt als \(aside.lastPathComponent) bereit."
            return false
        }
        liveKit = state.kit.current
        livePattern = state.pattern
        liveA4Kit = state.a4Kit
        liveA4Pattern = state.a4Pattern
        projectA = state.projectA.current
        projectB = state.projectB.current
        liveBank = state.snapshots.current
        patternSnapshots = state.patternSnapshots
        midiProfile = state.midi
        a4MIDIOutputID = state.a4Output
        musicalRoot = state.root
        musicalScale = state.scale
        limitFilterResonance = state.limitResonance
        selectedKitDocID = state.openKit.flatMap { uuid in
            (try? container.mainContext.fetch(FetchDescriptor<KitDocument>()))?.first { $0.uuid == uuid }?.persistentModelID
        }
        return true
    }

    /// Kits saved in an older numbering are rewritten once, after a backup of how they were.
    func upgradeStoredKits() {
        let context = container.mainContext
        let kits = ((try? context.fetch(FetchDescriptor<KitDocument>())) ?? []).filter {
            (try? JSONDecoder().decode(RytmKit.self, from: $0.payloadJSON))?.needsUpgrade ?? false
        }
        let banks = ((try? context.fetch(FetchDescriptor<SnapshotBankDocument>())) ?? []).filter {
            (try? JSONDecoder().decode(RytmSnapshotBank.self, from: $0.payloadJSON))?.needsUpgrade ?? false
        }
        guard !kits.isEmpty || !banks.isEmpty else { return }
        do {
            try writeBackup()
        } catch {
            statusMessage = "Alte Kits bleiben unverändert, weil die Sicherung fehlschlug: \(error.localizedDescription)"
            return
        }
        let updated = kits.map(\.updatedAt)
        for (doc, date) in zip(kits, updated) {
            doc.decodedKit = doc.decodedKit
            doc.updatedAt = date
        }
        for doc in banks { doc.decodedBank = doc.decodedBank }
        saveLibrary()
        statusMessage = "\(kits.count) Kits und \(banks.count) Snapshot-Bänke auf die Nummern des Rytm umgerechnet. Der alte Stand liegt in der Sicherung."
    }

    /// Called once at launch: brings back the session, then keeps versions, the session and a backup going.
    func beginSession() {
        guard !Store.isOverridden else { return }
        restoreSession()
        backUpLibraryIfChanged()
        AppDelegate.onQuit = { [weak self] in
            self?.recorder.finishForQuit()
            self?.keepVersions(reason: "Beenden")
            self?.saveSession()
            self?.rack.save()
            self?.backUpLibraryIfChanged()
        }
        autosave = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                self?.keepVersions(reason: "Automatisch")
                self?.saveSession()
            }
        }
        if !UserDefaults.standard.bool(forKey: SetupAssistant.doneKey) { showSetupAssistant = true }
    }
}
