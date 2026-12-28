import Foundation
import PulsrackKit

struct PendingDump {
    let id = UUID()
    let object: ElektronSysEx.Object
    let isWorking: Bool
    /// Only stored slots must answer with the number asked for.
    let number: UInt8
    let continuation: CheckedContinuation<ElektronSysEx.Dump?, Never>
}

struct LateAnswer {
    let object: ElektronSysEx.Object
    let isWorking: Bool
    let number: UInt8
    let until: Date
}

/// Kits, patterns and sounds to and from the Rytm's working memory. Nothing here writes a stored slot.
extension AppModel {
    func requestKitFromRytmWorkbuffer() { receive(.kit) }
    func requestPatternFromRytmWorkbuffer() { receive(.pattern) }
    func pushKitToRytmWorkbuffer() { send(.kit) }
    func pushPatternToRytmWorkbuffer() { send(.pattern) }
    func sendAnyway(_ object: ElektronSysEx.Object) {
        guard object == .sound else { return send(object, overwrite: true) }
        if let question = soundQuestion { sendSound(question.sound, toTrack: question.track, overwrite: true) }
    }

    func seen(_ key: String) -> [UInt8]? { SeenStore.seen(key, in: backupFolder) }
    func remember(_ raw: [UInt8]?, for key: String) { SeenStore.remember(raw, for: key, in: backupFolder) }

    var canTransfer: Bool {
        guard pendingDump == nil else {
            statusMessage = "Es läuft schon eine Übertragung."
            return false
        }
        guard midiProfile.selectedOutputID != nil, midiProfile.selectedInputID != nil else {
            statusMessage = "Wähle den Rytm in den Einstellungen als MIDI-Eingang und -Ausgang (⌘,)"
            return false
        }
        return !isSysExBusy
    }

    private func receive(_ object: ElektronSysEx.Object) {
        guard canTransfer else { return }
        isSysExBusy = true
        statusMessage = "\(object.title) wird vom Rytm geholt…"
        Task {
            defer { isSysExBusy = false }
            guard let dump = await fetchWorking(object) else {
                statusMessage = "Keine Antwort vom Rytm. \(object.title) unverändert."
                return
            }
            load(dump)
        }
    }

    /// Reads first, keeps that answer as a backup file, then writes only what differs.
    private func send(_ object: ElektronSysEx.Object, overwrite: Bool = false) {
        guard mayWrite, canTransfer else { return }
        isSysExBusy = true
        statusMessage = "\(object.title) wird zuerst am Rytm gelesen…"
        keepVersions(reason: "Vor dem Senden")
        let kit = liveKit, pattern = livePattern
        Task {
            defer { isSysExBusy = false }
            guard let current = await fetchWorking(object) else {
                statusMessage = "Keine Antwort vom Rytm. Nichts gesendet."
                return
            }
            do {
                var next = current
                switch object {
                case .kit:
                    guard let device = RytmDeviceKit(raw: current.raw) else { return refuseFormat(object) }
                    next.raw = device.writing(kit).raw
                case .pattern:
                    guard let device = RytmDevicePattern(raw: current.raw) else { return refuseFormat(object) }
                    next.raw = try device.writing(pattern).raw
                case .sound:
                    return
                }
                guard next.raw != current.raw else {
                    remember(current.raw, for: object.title)
                    statusMessage = "Der Rytm hat \(object.title) schon in diesem Stand."
                    return
                }
                if !overwrite, VerifiedWrite.changedSinceSeen(current, next: next, seen: seen(object.title)) {
                    statusMessage = "Am Rytm wurde etwas geändert. Nichts gesendet."
                    overwriteQuestion = object
                    return
                }
                let backup = try backUp(current)
                let outcome = await verifiedSend(previous: current, next: next)
                if object == .kit, outcome == .verified { deviceKit = next }
                report(outcome, sent: object.title)
                log(outcome, object: object, number: 0, backup: backup)
            } catch RytmDevicePattern.Refusal.tooManyLocks(let needed) {
                statusMessage = "Dieses Pattern braucht \(needed) P-Lock-Spuren; der Rytm hat 72. Nichts gesendet."
            } catch {
                statusMessage = "Nicht gesendet: Sichern fehlgeschlagen (\(error.localizedDescription))."
            }
        }
    }

    /// Writes `next`, reads it back and puts `previous` back if the Rytm holds something else.
    func verifiedSend(previous: ElektronSysEx.Dump, next: ElektronSysEx.Dump) async -> VerifiedWrite.Outcome {
        let number = next.object == .sound ? next.number : 0
        var kept: (file: String, differing: Int)?
        keptNote = ""
        let outcome = await VerifiedWrite.run(previous: previous, next: next, send: { dump in
            await self.transmit(ElektronSysEx.encode(dump), to: self.midiProfile.selectedOutputID, pacingMs: self.midiProfile.sysexPacingMs)
        }, read: {
            try? await Task.sleep(for: .milliseconds(500))
            return await self.fetchWorking(next.object, number: number)
        }, keep: { there in
            guard let url = try? self.backUp(there) else { return false }
            let differing = zip(there.raw, next.raw).filter(!=).count + abs(there.raw.count - next.raw.count)
            kept = (url.lastPathComponent, differing)
            return true
        })
        if let kept { keptNote = " Was der Rytm stattdessen hatte (\(kept.differing) Bytes anders), liegt in „Backups“: \(kept.file)" }
        // A sound is part of the working Kit, so what was seen of the Kit no longer holds.
        if next.object == .sound, outcome != .sendFailed { remember(nil, for: ElektronSysEx.Object.kit.title) }
        let key = next.object == .sound ? "Sound \(next.number)" : next.object.title
        switch outcome {
        case .verified: remember(next.raw, for: key)
        case .restored: remember(previous.raw, for: key)
        // Unknown: the next send asks.
        case .unverified, .restoreFailed, .notRestored: remember([], for: key)
        case .sendFailed: break
        }
        return outcome
    }

    func report(_ outcome: VerifiedWrite.Outcome, sent what: String) {
        switch outcome {
        case .verified: statusMessage = "\(what) gesendet und geprüft. Vorher gesichert."
        case .sendFailed: statusMessage = "\(what) konnte nicht gesendet werden."
        case .unverified: statusMessage = "\(what) gesendet, aber nicht geprüft: keine Antwort vom Rytm. Vorher gesichert."
        case .restored:
            statusMessage = "Der Rytm hatte etwas anderes. Der vorherige Stand wurde zurückgeschrieben." + keptNote
            sendAlert = statusMessage
        case .restoreFailed:
            statusMessage = "Zurückschreiben nicht bestätigt. Die Sicherung liegt in „Backups“." + keptNote
            sendAlert = statusMessage
        case .notRestored:
            statusMessage = "Nicht zurückgeschrieben: Der Stand am Rytm konnte nicht gesichert werden. Die Sicherung von vorher liegt in „Backups“."
            sendAlert = statusMessage
        }
    }

    func refuseFormat(_ object: ElektronSysEx.Object) {
        statusMessage = "Pulsrack kennt dieses Format von \(object.title) nicht (OS 1.50 bis 1.72 gehen). Nichts gesendet."
    }

    func transmit(_ data: Data, to output: Int32?, pacingMs: Int) async -> Bool {
        if let standIn { return await standIn(data) }
        return await RytmMIDIService.shared.sendSysEx(data, to: output, pacingMs: pacingMs)
    }

    func fetchWorking(_ object: ElektronSysEx.Object, number: UInt8 = 0) async -> ElektronSysEx.Dump? {
        await fetch(ElektronSysEx.workingRequest(object, number: number), object: object, isWorking: true, number: number)
    }

    func fetch(_ request: Data, object: ElektronSysEx.Object, isWorking: Bool, number: UInt8) async -> ElektronSysEx.Dump? {
        await RytmMIDIService.shared.connectInput(uniqueID: midiProfile.selectedInputID)
        // One question at a time: a second one must not take the first one's place.
        guard pendingDump == nil else { return nil }
        lateAnswers.removeAll { $0.object == object && $0.isWorking == isWorking && $0.number == number }
        // A Pattern is about 15 kB; over DIN that alone takes five seconds.
        let patience: Duration = object == .pattern ? .seconds(15) : object == .kit ? .seconds(8) : .seconds(5)
        return await withCheckedContinuation { continuation in
            let pending = PendingDump(object: object, isWorking: isWorking, number: number, continuation: continuation)
            pendingDump = pending
            let destination = midiProfile.selectedOutputID
            Task {
                _ = await transmit(request, to: destination, pacingMs: 0)
                try? await Task.sleep(for: patience)
                guard pendingDump?.id == pending.id else { return }
                lateAnswers.append(LateAnswer(object: object, isWorking: isWorking, number: number, until: .now + 90))
                finishPending(pending.id, with: nil)
            }
        }
    }

    private func finishPending(_ id: UUID, with dump: ElektronSysEx.Dump?) {
        guard let pending = pendingDump, pending.id == id else { return }
        pendingDump = nil
        pending.continuation.resume(returning: dump)
    }

    /// The answer to a request, or a dump sent from the device's own menu.
    func handleReceivedSysEx(_ data: Data) {
        // Answers to the device search are read there.
        guard !ElektronIdentity.belongs(data) else { return }
        guard let dump = ElektronSysEx.parse(data) else {
            statusMessage = "SysEx empfangen, das Pulsrack nicht lesen kann. Nichts geändert."
            return
        }
        // An answer that comes after Pulsrack gave up must not replace anything.
        lateAnswers.removeAll { $0.until < .now }
        if let late = lateAnswers.firstIndex(where: {
            dump.answers($0.object, isWorking: $0.isWorking, number: $0.number)
        }) {
            lateAnswers.remove(at: late)
            statusMessage = "Verspätete Antwort vom Rytm verworfen. Nichts geändert."
            return
        }
        if let pending = pendingDump {
            if dump.object == pending.object, dump.isWorking == pending.isWorking, dump.isWorking || dump.number == pending.number {
                finishPending(pending.id, with: dump)
            }
        } else if isSysExBusy {
            // Most likely a late answer: it must not replace the Kit or Pattern on screen.
            statusMessage = "Während einer Übertragung empfangen. Nichts geändert."
        } else {
            load(dump)
        }
    }

    private func load(_ dump: ElektronSysEx.Dump) {
        switch dump.object {
        case .kit:
            guard let device = RytmDeviceKit(raw: dump.raw) else { return unreadable(dump.object) }
            deviceKit = dump
            guard !liveKit.isLocked else { statusMessage = "Das Kit ist gesperrt. Nichts geändert."; return }
            if dump.isWorking { remember(dump.raw, for: dump.object.title) }
            keepVersion(kit: liveKit, reason: "Vor einem Kit vom Rytm")
            pushUndoSnapshot()
            // A received Kit is new; it must not overwrite the library Kit that was open.
            selectedKitDocID = nil
            liveKit = device.kit()
            statusMessage = "Kit „\(liveKit.name)“ empfangen (\(device.formatName))"
        case .pattern:
            guard let device = RytmDevicePattern(raw: dump.raw) else { return unreadable(dump.object) }
            if dump.isWorking { remember(dump.raw, for: dump.object.title) }
            keepVersion(pattern: livePattern, reason: "Vor einem Pattern vom Rytm")
            pushUndoSnapshot()
            livePattern = device.pattern(name: dump.isWorking ? "Rytm-Pattern" : ProjectSlotItem.slotCode(for: Int(dump.number)))
            statusMessage = "Pattern empfangen (\(device.formatName))"
        case .sound:
            guard let sound = RytmDeviceSound(raw: dump.raw)?.poolSound(origin: "Rytm") else { return unreadable(dump.object) }
            statusMessage = addSounds([sound]) == 1 ? "Sound „\(sound.name)“ in den Sound-Pool übernommen" : "Der Sound-Pool hat „\(sound.name)“ schon"
        }
    }

    private func unreadable(_ object: ElektronSysEx.Object) {
        statusMessage = "Pulsrack kennt dieses Format von \(object.title) nicht. Nichts geändert."
    }

    func loadSendRecords() { sendRecords = SendLog.read(in: backupFolder) }

    func backupURL(of record: SendRecord) -> URL {
        backupFolder.appending(path: (record.backupFile as NSString).lastPathComponent)
    }

    /// A log that cannot be written does not change what happened to the send.
    func log(_ outcome: VerifiedWrite.Outcome, object: ElektronSysEx.Object, number: UInt8, backup: URL) {
        try? SendLog.append(SendRecord(object: object.rawValue, number: number, backupFile: backup.lastPathComponent, outcome: outcome),
                            in: backupFolder)
        loadSendRecords()
    }

    func undoLastSend() {
        loadSendRecords()
        guard let last = SendLog.lastToUndo(sendRecords) else { statusMessage = "Nichts zurückzuholen."; return }
        undoSend(last)
    }

    /// Puts back what was there before a send. It reads and backs up first, like every send.
    func undoSend(_ record: SendRecord) {
        guard mayWrite, canTransfer else { return }
        guard let data = try? Data(contentsOf: backupURL(of: record)), var old = ElektronSysEx.parse(data),
              old.object.rawValue == record.object else {
            statusMessage = "Sicherung nicht gefunden. Nichts gesendet."
            return
        }
        isSysExBusy = true
        statusMessage = "\(old.object.title) wird zuerst am Rytm gelesen…"
        Task {
            defer { isSysExBusy = false }
            let number = old.object == .sound ? record.number : 0
            guard var current = await fetchWorking(old.object, number: number) else {
                statusMessage = "Keine Antwort vom Rytm. Nichts gesendet."
                return
            }
            if old.object == .sound {
                current.number = number
                old.number = number
            }
            guard VerifiedWrite.canPutBack(old, over: current) else {
                statusMessage = "Diese Sicherung passt nicht zum jetzigen Format am Rytm. Nichts gesendet."
                return
            }
            do {
                let backup = try backUp(current)
                let outcome = await verifiedSend(previous: current, next: old)
                report(outcome, sent: old.object.title)
                log(outcome, object: old.object, number: number, backup: backup)
            } catch {
                statusMessage = "Nicht gesendet: Sichern fehlgeschlagen (\(error.localizedDescription))."
            }
        }
    }

    private var backupFolder: URL {
        Store.url.deletingLastPathComponent().appending(path: "Backups", directoryHint: .isDirectory)
    }

    @discardableResult
    func backUp(_ dump: ElektronSysEx.Dump) throws -> URL {
        try FileManager.default.createDirectory(at: backupFolder, withIntermediateDirectories: true)
        let stamp = Date.now.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: true).timeSeparator(.omitted))
        let url = backupFolder.appending(path: "\(stamp) \(dump.object.title).syx")
        try ElektronSysEx.encode(dump).write(to: url)
        return url
    }

    /// The live Kit as a real dump. Needs a Kit from the device or a file to build on.
    func liveKitSysEx() -> Data? {
        guard var dump = deviceKit, let device = RytmDeviceKit(raw: dump.raw) else { return nil }
        dump.raw = device.writing(liveKit).raw
        return ElektronSysEx.encode(dump)
    }
}
