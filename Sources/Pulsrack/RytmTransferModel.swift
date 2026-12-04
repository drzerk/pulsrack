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

/// Kits, patterns and sounds to and from the Rytm's working memory. Nothing here writes a stored slot.
extension AppModel {
    func requestKitFromRytmWorkbuffer() { receive(.kit) }
    func requestPatternFromRytmWorkbuffer() { receive(.pattern) }
    func pushKitToRytmWorkbuffer() { send(.kit) }
    func pushPatternToRytmWorkbuffer() { send(.pattern) }

    var canTransfer: Bool {
        guard midiProfile.selectedOutputID != nil, midiProfile.selectedInputID != nil else {
            statusMessage = "Choose the Rytm as MIDI input and output in Settings (⌘,)"
            return false
        }
        return !isSysExBusy
    }

    private func receive(_ object: ElektronSysEx.Object) {
        guard canTransfer else { return }
        isSysExBusy = true
        statusMessage = "Getting the \(object.title) from the Rytm…"
        Task {
            defer { isSysExBusy = false }
            guard let dump = await fetchWorking(object) else {
                statusMessage = "No answer from the Rytm. \(object.title) unchanged."
                return
            }
            load(dump)
        }
    }

    /// Reads first, keeps that answer as a backup file, then writes only what differs.
    private func send(_ object: ElektronSysEx.Object) {
        guard canTransfer else { return }
        isSysExBusy = true
        statusMessage = "Reading the \(object.title) on the Rytm first…"
        keepVersions(reason: "Before sending")
        let kit = liveKit, pattern = livePattern
        Task {
            defer { isSysExBusy = false }
            guard let current = await fetchWorking(object) else {
                statusMessage = "No answer from the Rytm. Nothing sent."
                return
            }
            do {
                try backUp(current)
                var next = current
                switch object {
                case .kit:
                    guard let device = RytmDeviceKit(raw: current.raw) else { return refuseFormat(object) }
                    next.raw = device.writing(kit).raw
                    deviceKit = next
                case .pattern:
                    guard let device = RytmDevicePattern(raw: current.raw) else { return refuseFormat(object) }
                    next.raw = try device.writing(pattern).raw
                case .sound:
                    return
                }
                guard next.raw != current.raw else {
                    statusMessage = "The Rytm already has this \(object.title)."
                    return
                }
                let sent = await RytmMIDIService.shared.sendSysEx(ElektronSysEx.encode(next), to: midiProfile.selectedOutputID,
                                                                  pacingMs: midiProfile.sysexPacingMs)
                statusMessage = sent
                    ? "Sent the \(object.title) to the Rytm's working memory. The previous one is in Backups."
                    : "The \(object.title) could not be sent."
            } catch RytmDevicePattern.Refusal.tooManyLocks(let needed) {
                statusMessage = "This Pattern needs \(needed) P-lock lanes; the Rytm has 72. Nothing sent."
            } catch {
                statusMessage = "Could not save the backup (\(error.localizedDescription)). Nothing sent."
            }
        }
    }

    func refuseFormat(_ object: ElektronSysEx.Object) {
        statusMessage = "Pulsrack does not know this \(object.title) format (OS 1.50 to 1.72 work). Nothing sent."
    }

    func fetchWorking(_ object: ElektronSysEx.Object, number: UInt8 = 0) async -> ElektronSysEx.Dump? {
        await fetch(ElektronSysEx.workingRequest(object, number: number), object: object, isWorking: true, number: number)
    }

    func fetch(_ request: Data, object: ElektronSysEx.Object, isWorking: Bool, number: UInt8) async -> ElektronSysEx.Dump? {
        await RytmMIDIService.shared.connectInput(uniqueID: midiProfile.selectedInputID)
        return await withCheckedContinuation { continuation in
            let pending = PendingDump(object: object, isWorking: isWorking, number: number, continuation: continuation)
            pendingDump = pending
            let destination = midiProfile.selectedOutputID
            Task {
                _ = await RytmMIDIService.shared.sendSysEx(request, to: destination, pacingMs: 0)
                try? await Task.sleep(for: .seconds(5))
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
        guard let dump = ElektronSysEx.parse(data) else {
            statusMessage = "Received SysEx Pulsrack cannot read. Nothing changed."
            return
        }
        if let pending = pendingDump {
            if dump.object == pending.object, dump.isWorking == pending.isWorking, dump.isWorking || dump.number == pending.number {
                finishPending(pending.id, with: dump)
            }
        } else {
            load(dump)
        }
    }

    private func load(_ dump: ElektronSysEx.Dump) {
        switch dump.object {
        case .kit:
            guard let device = RytmDeviceKit(raw: dump.raw) else { return unreadable(dump.object) }
            deviceKit = dump
            guard !liveKit.isLocked else { statusMessage = "The Kit is locked. Nothing changed."; return }
            keepVersion(kit: liveKit, reason: "Before a Kit from the Rytm")
            pushUndoSnapshot()
            // A received Kit is new; it must not overwrite the library Kit that was open.
            selectedKitDocID = nil
            liveKit = device.kit()
            statusMessage = "Received Kit '\(liveKit.name)' (\(device.formatName))"
        case .pattern:
            guard let device = RytmDevicePattern(raw: dump.raw) else { return unreadable(dump.object) }
            keepVersion(pattern: livePattern, reason: "Before a Pattern from the Rytm")
            pushUndoSnapshot()
            livePattern = device.pattern(name: dump.isWorking ? "Rytm Pattern" : ProjectSlotItem.slotCode(for: Int(dump.number)))
            statusMessage = "Received Pattern (\(device.formatName))"
        case .sound:
            guard let sound = RytmDeviceSound(raw: dump.raw)?.poolSound(origin: "Rytm") else { return unreadable(dump.object) }
            statusMessage = addSounds([sound]) == 1 ? "Received Sound '\(sound.name)' into the Sound Pool" : "The Sound Pool already has '\(sound.name)'"
        }
    }

    private func unreadable(_ object: ElektronSysEx.Object) {
        statusMessage = "Pulsrack does not know this \(object.title) format. Nothing changed."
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
