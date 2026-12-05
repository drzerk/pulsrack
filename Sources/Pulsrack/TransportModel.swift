import Foundation
import PulsrackKit

/// Start, Stop, tempo, Pulsrack's clock and pattern selection for both instruments.
extension AppModel {
    static let clockMasterKey = "transport.clockMaster"
    static let rytmProgramKey = "transport.rytmProgramChannel"
    static let a4ProgramKey = "transport.a4ProgramChannel"

    static func stored<T>(_ key: String, or fallback: T) -> T {
        Store.isOverridden ? fallback : UserDefaults.standard.object(forKey: key) as? T ?? fallback
    }

    static func remember(_ value: Any?, _ key: String) {
        if !Store.isOverridden { UserDefaults.standard.set(value, forKey: key) }
    }

    var transportOutputs: [Int32] { [midiProfile.selectedOutputID, a4MIDIOutputID].compactMap { $0 } }

    /// One transport step after the other, in the order they were asked for.
    func onTransport(_ step: @escaping @MainActor (AppModel) async -> Void) {
        let previous = transportQueue
        transportQueue = Task { [weak self] in
            await previous?.value
            guard let self else { return }
            await step(self)
            transportState = await transport.state
            watchForOtherClock()
        }
    }

    /// Brings destinations, tempo and clock in line with what is set now.
    func applyTransport() async {
        await transport.setDestinations(transportOutputs)
        await transport.setTempo(livePattern.bpm)
        await transport.setClock(clockMaster && !midiReadOnly)
    }

    func transportChanged() { onTransport { await $0.applyTransport() } }

    private var mayDrive: Bool {
        guard mayWrite else { return false }
        if transportOutputs.isEmpty { statusMessage = "Wähle Rytm oder Four als MIDI-Ausgang (⌘,)." }
        return !transportOutputs.isEmpty
    }

    func startSequencers() {
        guard mayDrive else { return }
        onTransport { model in
            await model.applyTransport()
            await model.transport.play()
            model.statusMessage = "Start gesendet"
        }
    }

    func stopSequencers() {
        guard mayDrive else { return }
        onTransport { model in
            await model.transport.stop()
            model.statusMessage = "Stopp gesendet"
        }
    }

    func resumeSequencers() {
        guard mayDrive else { return }
        onTransport { model in
            await model.applyTransport()
            await model.transport.resume()
            model.statusMessage = "Fortsetzen gesendet"
        }
    }

    func togglePlayback() { transportState.isPlaying ? stopSequencers() : startSequencers() }

    /// Start before a take and stop after it. A sequencer that already played is left playing.
    func driveSequencers(forTake starting: Bool) async {
        if starting {
            guard !transportState.isPlaying, mayDrive else { return }
            takeStartedPlayback = true
            startSequencers()
        } else if takeStartedPlayback {
            takeStartedPlayback = false
            stopSequencers()
        }
        await transportQueue?.value
    }

    func setTempo(_ bpm: Double) {
        let value = MIDITempo.clamp(bpm)
        liveA4Pattern.bpm = value
        livePattern.bpm = value
    }

    /// Asks both instruments for a stored pattern, 0...127 for A01...H16.
    func selectPattern(_ slot: Int) {
        guard (0 ... 127).contains(slot), mayDrive else { return }
        var outputs: [(destination: Int32, channel: UInt8)] = []
        if let rytm = midiProfile.selectedOutputID { outputs.append((rytm, rytmProgramChannel)) }
        if let four = a4MIDIOutputID, !outputs.contains(where: { $0 == (four, a4ProgramChannel) }) {
            outputs.append((four, a4ProgramChannel))
        }
        patternSlot = slot
        onTransport { model in
            await model.transport.setDestinations(model.transportOutputs)
            await model.transport.select(pattern: slot, outputs: outputs)
            model.statusMessage = "Pattern \(ProjectSlotItem.slotCode(for: slot)) angefragt. Im Modus SEQUENTIAL wechselt das Gerät am Ende des Patterns."
        }
    }

    func stepPattern(_ delta: Int) { selectPattern(min(max((patternSlot ?? -delta) + delta, 0), 127)) }

    /// While Pulsrack is the master, a clock coming back means a second master or a loop.
    private func watchForOtherClock() {
        guard transportState.isClockRunning else {
            clockWatch?.cancel()
            clockWatch = nil
            otherClockHeard = false
            return
        }
        guard clockWatch == nil else { return }
        clockWatch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                let heard = await RytmMIDIService.shared.hearsClock()
                guard !Task.isCancelled else { return }
                self?.otherClockHeard = heard
            }
        }
    }

    static let otherClockWarning = "Der Rytm sendet selbst MIDI-Clock. Schalte dort CLOCK SEND aus, sonst gibt es zwei Taktgeber."
}
