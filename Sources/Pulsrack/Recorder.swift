import AppKit
import AVFoundation
import CoreAudio
import Observation
import PulsrackKit

/// What the audio and MIDI threads collect, behind one lock.
private nonisolated final class CaptureBox: @unchecked Sendable {
    // Reason for @unchecked Sendable: every stored value is only touched while `lock` is held.
    private let lock = NSLock()
    private var lanes: [RecordLane] = []
    private var writer: MultitrackWriter?
    private var peaks: [Float] = []
    private var history: [[Float]] = []
    private var midi: [RecordedMIDI] = []
    private var started: TimeInterval = 0
    private var failure: String?
    private var loudness: LoudnessMeter?
    private var feed: (@Sendable (AVAudioPCMBuffer, [RecordLane]) -> Void)?

    func setLanes(_ value: [RecordLane]) {
        lock.withLock {
            lanes = value
            if peaks.count != value.count {
                peaks = value.map { _ in 0 }
                history = value.map { _ in [] }
            }
        }
    }

    func begin(_ writer: MultitrackWriter) {
        lock.withLock {
            self.writer = writer
            started = ProcessInfo.processInfo.systemUptime
            history = lanes.map { _ in [] }
            midi = []
            failure = nil
        }
    }

    func end() -> [RecordedMIDI] {
        lock.withLock {
            writer = nil
            return midi
        }
    }

    func audio(_ buffer: AVAudioPCMBuffer) {
        lock.withLock {
            feed?(buffer, lanes)
            loudness?.add(buffer, lanes: lanes)
            let now = MultitrackWriter.peaks(buffer, lanes: lanes)
            peaks = zip(now, peaks).map { max($0, $1 * 0.85) }
            guard let writer else { return }
            for index in history.indices where now.indices.contains(index) {
                history[index].append(now[index])
                // Half the detail each time a track fills up, so long takes stay light.
                if history[index].count > 2400 {
                    history[index] = stride(from: 0, to: history[index].count - 1, by: 2).map { max(history[index][$0], history[index][$0 + 1]) }
                }
            }
            do { try writer.write(buffer) } catch {
                failure = error.localizedDescription
                self.writer = nil
            }
        }
    }

    func setFeed(_ value: (@Sendable (AVAudioPCMBuffer, [RecordLane]) -> Void)?) { lock.withLock { feed = value } }

    func startMeasuring() { lock.withLock { loudness = LoudnessMeter(lanes: lanes.count) } }

    func finishMeasuring() -> [Double?] {
        lock.withLock {
            defer { loudness = nil }
            return loudness?.loudness() ?? []
        }
    }

    func note(at time: TimeInterval, bytes: [UInt8]) {
        lock.withLock {
            guard writer != nil, midi.count < 200_000 else { return }
            midi.append(RecordedMIDI(time: time - started, bytes: bytes))
        }
    }

    func state() -> (peaks: [Float], history: [[Float]], midi: [RecordedMIDI], failure: String?) {
        lock.withLock { (peaks, history, midi, failure) }
    }
}

/// One running CoreAudio input. Its blocks arrive on their own queue, so files may be written there.
private nonisolated final class DeviceInput {
    struct Failure: Error {}
    let channelCount: Int
    let sampleRate: Double
    private let deviceID: AudioDeviceID
    private var proc: AudioDeviceIOProcID?

    init(deviceID: AudioDeviceID, into box: CaptureBox) throws {
        self.deviceID = deviceID
        guard let device = AudioInputs.all().first(where: { $0.id == deviceID }),
              let rate = AudioInputs.sampleRate(deviceID),
              let format = MultitrackWriter.format(channels: device.channelNames.count, sampleRate: rate) else { throw Failure() }
        channelCount = device.channelNames.count
        sampleRate = rate
        let queue = DispatchQueue(label: "pulsrack.record", qos: .userInteractive)
        guard AudioDeviceCreateIOProcIDWithBlock(&proc, deviceID, queue, { _, inputData, _, _, _ in
            if let buffer = MultitrackWriter.deinterleave(inputData, format: format) { box.audio(buffer) }
        }) == noErr, let proc else { throw Failure() }
        guard AudioDeviceStart(deviceID, proc) == noErr else {
            AudioDeviceDestroyIOProcID(deviceID, proc)
            throw Failure()
        }
    }

    func stop() {
        guard let proc else { return }
        AudioDeviceStop(deviceID, proc)
        AudioDeviceDestroyIOProcID(deviceID, proc)
        self.proc = nil
    }
}

/// Records every armed input to its own file and the incoming MIDI beside them.
@MainActor
@Observable
final class Recorder {
    private(set) var devices: [AudioInputDevice] = []
    private(set) var deviceID: AudioDeviceID?
    var lanes: [RecordLane] = [] { didSet { box.setLanes(lanes) } }
    private(set) var isMonitoring = false
    private(set) var recordingSince: Date?
    private(set) var lastTake: URL?
    private(set) var peaks: [Float] = []
    private(set) var history: [[Float]] = []
    private(set) var holds: [Float] = []
    private(set) var midi: [RecordedMIDI] = []
    var includeMIDI = true
    var drivesSequencer = false
    var message = ""
    private(set) var permissionDenied = false

    @ObservationIgnored private var input: DeviceInput?
    @ObservationIgnored private let box = CaptureBox()
    @ObservationIgnored private var poll: Task<Void, Never>?
    /// Set while the plugin rack plays what the input hears: nobody else may close it then.
    @ObservationIgnored var isNeededByRack = false
    @ObservationIgnored private var takeEnding: (bpm: Double, output: Int32?, names: (Int) -> String)?

    var device: AudioInputDevice? { devices.first { $0.id == deviceID } }
    var isRecording: Bool { recordingSince != nil }

    static var takesFolder: URL {
        Store.isOverridden
            ? Store.url.deletingLastPathComponent().appending(path: "Pulsrack-test-takes", directoryHint: .isDirectory)
            : URL.musicDirectory.appending(path: "Pulsrack Recordings", directoryHint: .isDirectory)
    }

    /// Looks for inputs. Prefers an Elektron device.
    func refresh() {
        guard !isRecording else { return }
        devices = AudioInputs.all()
        if device == nil {
            let preferred = devices.first { $0.name.localizedCaseInsensitiveContains("rytm") }
                ?? devices.first { $0.name.localizedCaseInsensitiveContains("elektron") || $0.name.localizedCaseInsensitiveContains("overbridge") }
                ?? devices.first
            select(preferred?.id)
        }
    }

    func select(_ id: AudioDeviceID?) {
        guard !isRecording else { return }
        let wasMonitoring = isMonitoring
        closeInput()
        deviceID = id
        lanes = RecordLane.lanes(channelNames: device?.channelNames ?? [])
        if wasMonitoring { Task { await startMonitoring() } }
    }

    /// Opens the input so the meters move. Asks for permission the first time.
    @discardableResult
    func startMonitoring() async -> Bool {
        if isMonitoring { return true }
        guard let deviceID else {
            message = "Kein Audio-Eingang gefunden."
            return false
        }
        guard await AVCaptureDevice.requestAccess(for: .audio) else {
            permissionDenied = true
            message = "Pulsrack darf keine Audio-Eingänge nutzen. Erlaube es unter Systemeinstellungen > Datenschutz & Sicherheit > Mikrofon."
            return false
        }
        permissionDenied = false
        let input: DeviceInput
        do {
            input = try DeviceInput(deviceID: deviceID, into: box)
        } catch {
            message = "\(device?.name ?? "Der Eingang") lässt sich nicht öffnen."
            return false
        }
        self.input = input
        isMonitoring = true
        message = "\(device?.name ?? "") · \(input.channelCount) Kanäle · \(Int(input.sampleRate)) Hz"
        startPolling()
        return true
    }

    /// Closes the input unless a recording or the rack still needs it.
    func stopMonitoring() {
        guard !isNeededByRack else { return }
        closeInput()
    }

    private func closeInput() {
        guard !isRecording else { return }
        input?.stop()
        input = nil
        isMonitoring = false
        poll?.cancel()
        peaks = []
        holds = []
    }

    private func startPolling() {
        poll?.cancel()
        poll = Task { [weak self] in
            while !Task.isCancelled {
                self?.take()
                try? await Task.sleep(for: .milliseconds(66))
            }
        }
    }

    private func take() {
        let state = box.state()
        peaks = state.peaks
        holds = peaks.enumerated().map { max($1, (holds.indices.contains($0) ? holds[$0] : 0) * 0.97) }
        if isRecording {
            history = state.history
            midi = state.midi
            // A take that cannot be written any more ends here, and says so.
            if let failure = state.failure, let ending = takeEnding {
                finishTake(bpm: ending.bpm, midiOutput: ending.output, trackName: ending.names, failure: failure)
            }
        }
    }

    func start(midiInput: Int32?, midiOutput: Int32?, bpm: Double = 120, trackName: @escaping (Int) -> String = { "Kanal \($0 + 1)" }) async {
        guard !isRecording, await startMonitoring(), let input else { return }
        guard lanes.contains(where: \.isArmed) || includeMIDI else {
            message = "Mach mindestens eine Spur scharf."
            return
        }
        let stamp = Date.now.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false).timeSeparator(.omitted))
        let folder = Self.takesFolder.appending(path: "Take \(stamp)", directoryHint: .isDirectory)
        do {
            let writer = try MultitrackWriter(folder: folder, lanes: lanes, sampleRate: input.sampleRate)
            box.begin(writer)
        } catch {
            message = "Dateien konnten nicht angelegt werden: \(error.localizedDescription)"
            return
        }
        lastTake = folder
        recordingSince = .now
        takeEnding = (bpm, midiOutput, trackName)
        message = "Aufnahme läuft…"
        if includeMIDI {
            await RytmMIDIService.shared.connectInput(uniqueID: midiInput)
            let box = box
            await RytmMIDIService.shared.listen("record") { box.note(at: $0, bytes: $1) }
        }
        if drivesSequencer { await RytmMIDIService.shared.sendBytes([0xFA], to: midiOutput) }
    }

    func stop(bpm: Double, midiOutput: Int32?, trackName: @escaping (Int) -> String) {
        finishTake(bpm: bpm, midiOutput: midiOutput, trackName: trackName, failure: nil)
    }

    /// Ends the take before the app quits, so the files are complete.
    func finishForQuit() {
        guard isRecording, let ending = takeEnding else { return }
        finishTake(bpm: ending.bpm, midiOutput: ending.output, trackName: ending.names, failure: nil)
        input?.stop()
        input = nil
    }

    /// Closes the audio files and writes the MIDI, all before returning.
    private func finishTake(bpm: Double, midiOutput: Int32?, trackName: (Int) -> String, failure: String?) {
        guard isRecording, let folder = lastTake else { return }
        let sequencer = drivesSequencer
        Task {
            if sequencer { await RytmMIDIService.shared.sendBytes([0xFC], to: midiOutput) }
            await RytmMIDIService.shared.listen("record", nil)
        }
        let events = box.end()
        recordingSince = nil
        takeEnding = nil
        midi = events
        let files = lanes.filter(\.isArmed).count
        var text = failure.map { "Aufnahme abgebrochen: \($0). Die \(files) Audiodateien sind unvollständig" } ?? "\(files) Audiodateien gespeichert"
        if includeMIDI {
            if events.isEmpty {
                text += ". Es kam kein MIDI an"
            } else {
                do {
                    try MIDIFile.data(events: events, bpm: bpm, trackName: trackName).write(to: folder.appending(path: "MIDI.mid"))
                    text += " und \(events.filter(\.isNoteOn).count) Noten als MIDI.mid"
                } catch {
                    text += ". MIDI konnte nicht gespeichert werden: \(error.localizedDescription)"
                }
            }
        }
        message = text + " in \(folder.lastPathComponent)."
    }

    /// The running input's sample rate, for whoever processes what it hears.
    var inputRate: Double? { input?.sampleRate }

    /// Hands every incoming buffer to `feed`, on the input's own queue.
    func setFeed(_ feed: (@Sendable (AVAudioPCMBuffer, [RecordLane]) -> Void)?) { box.setFeed(feed) }

    /// Listens for `seconds` and returns the loudness of every lane. Nil if the input cannot be opened.
    func measure(seconds: Int, midiOutput: Int32?, progress: (Int) -> Void) async -> [Double?]? {
        guard !isRecording, await startMonitoring() else { return nil }
        if drivesSequencer { await RytmMIDIService.shared.sendBytes([0xFA], to: midiOutput) }
        box.startMeasuring()
        for left in stride(from: seconds, to: 0, by: -1) {
            progress(left)
            try? await Task.sleep(for: .seconds(1))
            if Task.isCancelled { break }
        }
        let result = box.finishMeasuring()
        if drivesSequencer { await RytmMIDIService.shared.sendBytes([0xFC], to: midiOutput) }
        return Task.isCancelled ? nil : result
    }

    func revealTakes() {
        let target = lastTake ?? Self.takesFolder
        try? FileManager.default.createDirectory(at: Self.takesFolder, withIntermediateDirectories: true)
        NSWorkspace.shared.activateFileViewerSelecting([target])
    }
}
