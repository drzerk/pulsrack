import Foundation
import SwiftData
import ColliderKit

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
        return allSounds().first { $0.persistentModelID == id }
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
        do { try container.mainContext.save() } catch { statusMessage = "Could not save the Sound Pool: \(error.localizedDescription)" }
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
            ? "No Sounds found. Collider reads .arsnd presets and .syx dumps."
            : "Added \(added) new Sounds from \(files) files (\(sounds.count - added) already there)"
    }

    func saveTrackAsSound() {
        let index = selectedDrumTrack.trackNumber - 1
        // With a Kit from the device, its bytes make the sound exportable and complete.
        let template = deviceKit.flatMap { RytmDeviceKit(raw: $0.raw)?.writing(liveKit).soundRaw(track: index) }
        var sound = PoolSound(track: liveKit.tracks[index], origin: liveKit.name)
        if let template, let device = RytmDeviceSound(raw: template) { sound.deviceRaw = device.raw }
        let added = addSounds([sound])
        selectedSoundID = allSounds().first { $0.fingerprint == sound.fingerprint }?.persistentModelID
        statusMessage = added == 1 ? "Saved '\(sound.name)' to the Sound Pool" : "The Sound Pool already has this Sound"
    }

    func loadSelectedSound() {
        guard let sound = selectedSound?.sound else { return }
        let track = selectedDrumTrack
        guard !liveKit.isLocked, !track.isLocked else {
            statusMessage = "Track \(track.trackNumber) \(track.role.code) is locked. Nothing changed."
            return
        }
        guard sound.fits(track.role) else {
            statusMessage = "\(sound.machine.name) does not run on Track \(track.trackNumber) \(track.role.code). Nothing changed."
            return
        }
        pushUndoSnapshot()
        liveKit.tracks[track.trackNumber - 1] = sound.applied(to: track)
        persistActiveKitIfBound()
        statusMessage = "'\(sound.name)' is on Track \(track.trackNumber) \(track.role.code)"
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
        statusMessage = "Getting the Sound of Track \(track.trackNumber)…"
        Task {
            defer { isSysExBusy = false }
            guard let dump = await fetchWorking(.sound, number: UInt8(track.trackNumber - 1)) else {
                statusMessage = "No answer from the Rytm."
                return
            }
            guard let sound = RytmDeviceSound(raw: dump.raw)?.poolSound(origin: "Rytm T\(track.trackNumber)") else {
                return refuseFormat(.sound)
            }
            statusMessage = addSounds([sound]) == 1 ? "Added '\(sound.name)' to the Sound Pool" : "The Sound Pool already has '\(sound.name)'"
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
                statusMessage = "Reading Sound Pool slot \(slot + 1) of 128…"
                let number = UInt8(slot)
                guard let dump = await fetch(ElektronSysEx.storedRequest(.sound, number: number), object: .sound, isWorking: false, number: number) else {
                    statusMessage = "The Rytm stopped answering at slot \(slot + 1). Added \(added) Sounds."
                    return
                }
                if let sound = RytmDeviceSound(raw: dump.raw)?.poolSound(origin: "Rytm Pool") { added += addSounds([sound]) }
            }
            statusMessage = "Added \(added) new Sounds from the Rytm's Sound Pool"
        }
    }

    /// Plays the sound on a track's working memory, after saving the sound that was there.
    func sendSelectedSoundToRytm() {
        guard let sound = selectedSound?.sound, canTransfer else { return }
        let track = selectedDrumTrack
        guard sound.fits(track.role) else {
            statusMessage = "\(sound.machine.name) does not run on Track \(track.trackNumber) \(track.role.code). Nothing sent."
            return
        }
        isSysExBusy = true
        statusMessage = "Reading Track \(track.trackNumber) on the Rytm first…"
        Task {
            defer { isSysExBusy = false }
            guard let current = await fetchWorking(.sound, number: UInt8(track.trackNumber - 1)) else {
                statusMessage = "No answer from the Rytm. Nothing sent."
                return
            }
            guard let there = RytmDeviceSound(raw: current.raw) else { return refuseFormat(.sound) }
            // The sound's own device data is the most complete; across formats, write over what is there.
            let base = sound.deviceRaw.flatMap { $0.count == current.raw.count ? RytmDeviceSound(raw: $0) : nil } ?? there
            do {
                try backUp(current)
            } catch {
                statusMessage = "Could not save the backup (\(error.localizedDescription)). Nothing sent."
                return
            }
            var next = current
            next.number = UInt8(track.trackNumber - 1)
            next.raw = base.writing(sound).raw
            let sent = await RytmMIDIService.shared.sendSysEx(ElektronSysEx.encode(next), to: midiProfile.selectedOutputID,
                                                              pacingMs: midiProfile.sysexPacingMs)
            statusMessage = sent
                ? "Sent '\(sound.name)' to Track \(track.trackNumber). The previous Sound is in Backups."
                : "The Sound could not be sent."
        }
    }
}
