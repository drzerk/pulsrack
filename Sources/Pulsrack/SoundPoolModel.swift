import Foundation
import SwiftData
import PulsrackKit

/// The Sound Pool library, and sounds to and from tracks and the Rytm.
extension AppModel {
    func allSounds() -> [SoundDocument] {
        (try? container.mainContext.fetch(FetchDescriptor<SoundDocument>(sortBy: [SortDescriptor(\.title)]))) ?? []
    }

    /// The sounds the page shows, after search and the track filter.
    func shownSounds(_ sounds: [SoundDocument]? = nil) -> [SoundDocument] {
        let search = soundSearch.trimmingCharacters(in: .whitespaces)
        let allowed = selectedDrumTrack.role.allowedMachines
        return (sounds ?? allSounds()).filter { doc in
            (!soundsFitTrackOnly || allowed.contains(doc.machine))
                && (search.isEmpty || [doc.title, doc.machine.name, doc.origin].contains { $0.localizedStandardContains(search) })
        }
    }

    /// The drum track sounds go to and come from. The FX track has no sound.
    var selectedDrumTrack: RytmTrack { liveKit.tracks[min(max(selectedTrackNumber, 1), 12) - 1] }

    var selectedSound: SoundDocument? {
        guard let id = selectedSoundID else { return nil }
        return container.mainContext.model(for: id) as? SoundDocument
    }

    /// Adds what is not there yet. Returns how many were new.
    @discardableResult
    func addSounds(_ sounds: [PoolSound]) -> Int {
        var known = Set(allSounds().map(\.fingerprint))
        var added = 0
        for sound in sounds where known.insert(sound.fingerprint).inserted {
            container.mainContext.insert(SoundDocument(sound: sound))
            added += 1
        }
        if added > 0 { saveSounds() }
        return added
    }

    private func saveSounds() {
        do { try container.mainContext.save() } catch { statusMessage = "Sound-Pool konnte nicht gespeichert werden: \(error.localizedDescription)" }
    }

    func importSounds(from urls: [URL]) {
        var sounds: [PoolSound] = []
        var files = 0
        func read(_ url: URL) {
            guard SoundFiles.extensions.contains(url.pathExtension.lowercased()), let data = try? Data(contentsOf: url) else { return }
            files += 1
            sounds += SoundFiles.sounds(in: data, origin: url.pathExtension.lowercased() == "arsnd"
                ? url.deletingLastPathComponent().lastPathComponent : url.deletingPathExtension().lastPathComponent)
        }
        for url in urls {
            if url.hasDirectoryPath {
                let inside = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
                while let file = inside?.nextObject() as? URL { read(file) }
            } else {
                read(url)
            }
        }
        let added = addSounds(sounds)
        statusMessage = sounds.isEmpty
            ? "Keine Sounds gefunden. Pulsrack liest .arsnd-Presets und .syx-Dumps."
            : "\(added) neue Sounds aus \(files) Dateien (\(sounds.count - added) schon vorhanden)"
    }

    func saveTrackAsSound() {
        let index = selectedDrumTrack.trackNumber - 1
        // With a Kit from the device, its bytes make the sound exportable and complete.
        let template = deviceKit.flatMap { RytmDeviceKit(raw: $0.raw)?.writing(liveKit).soundRaw(track: index) }
        var sound = PoolSound(track: liveKit.tracks[index], origin: liveKit.name)
        if let template, let device = RytmDeviceSound(raw: template) { sound.deviceRaw = device.raw }
        let added = addSounds([sound])
        selectedSoundID = allSounds().first { $0.fingerprint == sound.fingerprint }?.persistentModelID
        statusMessage = added == 1 ? "„\(sound.name)“ im Sound-Pool gespeichert" : "Diesen Sound hat der Sound-Pool schon"
    }

    func loadSelectedSound() {
        guard let sound = selectedSound?.sound else { return }
        let track = selectedDrumTrack
        guard !liveKit.isLocked, !track.isLocked else {
            statusMessage = "Spur \(track.trackNumber) \(track.role.code) ist gesperrt. Nichts geändert."
            return
        }
        guard sound.fits(track.role) else {
            statusMessage = "\(sound.machine.name) läuft nicht auf Spur \(track.trackNumber) \(track.role.code). Nichts geändert."
            return
        }
        pushUndoSnapshot()
        liveKit.tracks[track.trackNumber - 1] = sound.applied(to: track)
        persistActiveKitIfBound()
        statusMessage = "„\(sound.name)“ liegt auf Spur \(track.trackNumber) \(track.role.code)"
    }

    func deleteSound(_ doc: SoundDocument) {
        if selectedSoundID == doc.persistentModelID { selectedSoundID = nil }
        container.mainContext.delete(doc)
        saveSounds()
    }

    // MARK: - Rytm

    func getTrackSoundFromRytm() {
        guard canTransfer else { return }
        let track = selectedDrumTrack
        isSysExBusy = true
        statusMessage = "Sound von Spur \(track.trackNumber) wird geholt…"
        Task {
            defer { isSysExBusy = false }
            guard let dump = await fetchWorking(.sound, number: UInt8(track.trackNumber - 1)) else {
                statusMessage = "Keine Antwort vom Rytm."
                return
            }
            guard let sound = RytmDeviceSound(raw: dump.raw)?.poolSound(origin: "Rytm T\(track.trackNumber)") else {
                return refuseFormat(.sound)
            }
            statusMessage = addSounds([sound]) == 1 ? "„\(sound.name)“ in den Sound-Pool aufgenommen" : "Der Sound-Pool hat „\(sound.name)“ schon"
        }
    }

    /// Reads the 128 slots of the project's pool on the device. Nothing there changes.
    func getSoundPoolFromRytm() {
        guard canTransfer else { return }
        isSysExBusy = true
        isReadingPool = true
        poolRead = Task {
            defer { isSysExBusy = false; isReadingPool = false }
            var added = 0
            for slot in 0..<128 {
                if Task.isCancelled { break }
                statusMessage = "Lese Sound-Pool-Platz \(slot + 1) von 128…"
                let number = UInt8(slot)
                guard let dump = await fetch(ElektronSysEx.storedRequest(.sound, number: number), object: .sound, isWorking: false, number: number) else {
                    statusMessage = "Der Rytm antwortet ab Platz \(slot + 1) nicht mehr. \(added) Sounds aufgenommen."
                    return
                }
                if let sound = RytmDeviceSound(raw: dump.raw)?.poolSound(origin: "Rytm Pool") { added += addSounds([sound]) }
            }
            statusMessage = "\(added) neue Sounds aus dem Sound-Pool des Rytm"
        }
    }

    /// Plays the sound on a track's working memory, after saving the sound that was there.
    func sendSelectedSoundToRytm() {
        guard let sound = selectedSound?.sound else { return }
        sendSound(sound, toTrack: selectedDrumTrack.trackNumber)
    }

    func sendSound(_ sound: PoolSound, toTrack number: Int, overwrite: Bool = false) {
        guard mayWrite, canTransfer, liveKit.tracks.indices.contains(number - 1) else { return }
        let track = liveKit.tracks[number - 1]
        guard sound.fits(track.role) else {
            statusMessage = "\(sound.machine.name) läuft nicht auf Spur \(track.trackNumber) \(track.role.code). Nichts gesendet."
            return
        }
        isSysExBusy = true
        statusMessage = "Lese zuerst Spur \(track.trackNumber) am Rytm…"
        Task {
            defer { isSysExBusy = false }
            guard let current = await fetchWorking(.sound, number: UInt8(track.trackNumber - 1)) else {
                statusMessage = "Keine Antwort vom Rytm. Nichts gesendet."
                return
            }
            guard let there = RytmDeviceSound(raw: current.raw) else { return refuseFormat(.sound) }
            // The sound's own device data is the most complete; across formats, write over what is there.
            let base = sound.deviceRaw.flatMap { $0.count == current.raw.count ? RytmDeviceSound(raw: $0) : nil } ?? there
            var next = current
            next.number = UInt8(track.trackNumber - 1)
            next.raw = base.writing(sound).raw
            if !overwrite, VerifiedWrite.changedSinceSeen(current, next: next, seen: seen("Sound \(next.number)")) {
                statusMessage = "Am Rytm wurde etwas geändert. Nichts gesendet."
                soundQuestion = (sound, track.trackNumber)
                overwriteQuestion = .sound
                return
            }
            let backup: URL
            do {
                backup = try backUp(current)
            } catch {
                statusMessage = "Nicht gesendet: Sichern fehlgeschlagen (\(error.localizedDescription))."
                return
            }
            var previous = current
            previous.number = UInt8(track.trackNumber - 1)
            let outcome = await verifiedSend(previous: previous, next: next)
            report(outcome, sent: "„\(sound.name)“ an Spur \(track.trackNumber)")
            log(outcome, object: .sound, number: UInt8(track.trackNumber - 1), backup: backup)
        }
    }
}
