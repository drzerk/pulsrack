import Foundation

public enum TransportMessage: UInt8, Sendable {
    case clock = 0xF8
    case start = 0xFA
    case resume = 0xFB
    case stop = 0xFC
}

public enum MIDITempo {
    public static let range: ClosedRange<Double> = 30 ... 300

    public static func clamp(_ bpm: Double) -> Double { bpm.isFinite ? min(max(bpm, range.lowerBound), range.upperBound) : 120 }

    /// Seconds between two of the 24 clocks of a quarter note.
    public static func tickInterval(bpm: Double) -> Double { 60 / (clamp(bpm) * 24) }
}

/// Pattern selection by program change: 0...127 is A01...H16 (Analog Rytm MKII manual, 8.6).
public enum ProgramChange {
    public static func bytes(channel: UInt8, pattern: Int) -> [UInt8] {
        [0xC0 | min(channel, 15), UInt8(min(max(pattern, 0), 127))]
    }
}

/// Which clocks fall due, and where Start belongs among them. Times are seconds on any steady scale.
public struct ClockSchedule: Sendable {
    public struct Event: Sendable, Equatable {
        public var time: Double
        public var message: TransportMessage
    }

    public var bpm: Double
    public private(set) var next: Double
    private var queued: TransportMessage?

    public init(bpm: Double, from time: Double) {
        self.bpm = MIDITempo.clamp(bpm)
        next = time
    }

    /// Start or Continue go out just ahead of the next clock, so the devices count from it.
    public mutating func queue(_ message: TransportMessage) { queued = message }

    /// Carries on from `time`, after scheduled clocks were taken back or the Mac stalled.
    public mutating func resync(to time: Double) { next = time }

    /// Everything from `now` up to `horizon` that has not been handed out yet. Missed clocks are not made up in a burst.
    public mutating func due(now: Double, horizon: Double) -> [Event] {
        if next < now { next = now }
        var events: [Event] = []
        while next < horizon {
            if let queued {
                events.append(Event(time: next, message: queued))
                self.queued = nil
            }
            events.append(Event(time: next, message: .clock))
            next += MIDITempo.tickInterval(bpm: bpm)
        }
        return events
    }
}

/// Pulsrack's transport: sends Start, Stop and Continue, and the clock when Pulsrack is the master.
/// Everything leaves through the MIDI service, so "Nur Lesen" holds here too.
public actor MIDITransport {
    public struct State: Sendable, Equatable {
        public var isClockRunning = false
        public var isPlaying = false
        /// Pulsrack plays the Four's notes: it needs its own clock and a Pattern.
        public var playsFour = false
        public init() {}
    }

    private let service: RytmMIDIService
    private var destinations: [Int32] = []
    private var schedule: ClockSchedule?
    private var loop: Task<Void, Never>?
    private var activity: NSObjectProtocol?
    private var bpm = 120.0
    private var four: FourPlayer?
    private var fourOutput: Int32?
    /// Clocks handed out since Start, while the sequencers run.
    private var songClock = 0
    private var isCounting = false
    public private(set) var state = State()

    /// How far ahead clocks are handed to CoreMIDI, which then sends them on time.
    static let lookAhead = 0.12

    public init(service: RytmMIDIService = .shared) {
        self.service = service
    }

    /// Where to send. A device that drops out of the list is stopped first.
    public func setDestinations(_ ids: [Int32]) async {
        var seen: Set<Int32> = []
        let next = ids.filter { seen.insert($0).inserted }
        guard next != destinations else { return }
        for id in destinations where !next.contains(id) {
            await service.flush(id)
            if state.isPlaying { await service.sendBytes([TransportMessage.stop.rawValue], to: id) }
        }
        destinations = next
        if next.isEmpty { await halt() }
    }

    /// The Four's notes, to be played along with the clock. Nil leaves the Four to its own sequencer.
    public func setFour(_ pattern: A4Pattern?, output: Int32?) async {
        if output != fourOutput || pattern == nil {
            await releaseFour()
            four = nil
        }
        fourOutput = output
        if let pattern, output != nil {
            if four == nil { four = FourPlayer(pattern: pattern) } else { four?.change(to: pattern) }
        }
        state.playsFour = four != nil
    }

    /// The bar since Start, from 0. Nil unless Pulsrack's clock counts a running sequencer.
    public func bar() -> Int? {
        guard isCounting, state.isPlaying, let schedule else { return nil }
        let ahead = Int((max(0, schedule.next - Self.now()) / MIDITempo.tickInterval(bpm: schedule.bpm)).rounded())
        return max(0, songClock - ahead) / FourPlayer.clocksPerBar
    }

    public func setTempo(_ value: Double) {
        bpm = MIDITempo.clamp(value)
        schedule?.bpm = bpm
    }

    /// Runs or ends Pulsrack's clock. Nothing starts while the service is locked or there is nowhere to send.
    public func setClock(_ on: Bool) async {
        guard on else { return await endClock() }
        guard schedule == nil, !destinations.isEmpty, await !service.isReadOnly, schedule == nil else { return }
        schedule = ClockSchedule(bpm: bpm, from: Self.now() + 0.01)
        state.isClockRunning = true
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .latencyCritical], reason: "MIDI clock")
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.pump()
                try? await Task.sleep(for: .milliseconds(20))
            }
        }
    }

    public func play() async { await begin(.start) }

    public func resume() async { await begin(.resume) }

    /// Stops the sequencers. The clock, if it runs, goes on.
    public func stop() async {
        await takeBackScheduled()
        await sendNow(.stop)
        state.isPlaying = false
        isCounting = false
        await releaseFour()
    }

    /// Stops what plays and ends the clock: before locking, and before the app quits.
    public func halt() async {
        if state.isPlaying { await stop() }
        await endClock()
    }

    public func select(pattern: Int, outputs: [(destination: Int32, channel: UInt8)]) async {
        for output in outputs {
            await service.sendBytes(ProgramChange.bytes(channel: output.channel, pattern: pattern), to: output.destination)
        }
    }

    private func begin(_ message: TransportMessage) async {
        guard !state.isPlaying, !destinations.isEmpty, await !service.isReadOnly, !state.isPlaying else { return }
        state.isPlaying = true
        if schedule != nil {
            schedule?.queue(message)
        } else {
            await sendNow(message)
        }
    }

    private func endClock() async {
        guard schedule != nil else { return }
        loop?.cancel()
        loop = nil
        schedule = nil
        isCounting = false
        state.isClockRunning = false
        for id in destinations { await service.flush(id) }
        await releaseFour()
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }

    private func takeBackScheduled() async {
        guard schedule != nil else { return }
        for id in destinations { await service.flush(id) }
        // A fresh schedule: a Start that was still waiting is gone with the clocks.
        schedule = ClockSchedule(bpm: bpm, from: Self.now() + 0.005)
    }

    private func releaseFour() async {
        guard let fourOutput, let offs = four?.release(), !offs.isEmpty else { return }
        await service.flush(fourOutput)
        for bytes in offs { await service.sendBytes(bytes, to: fourOutput) }
    }

    private func sendNow(_ message: TransportMessage) async {
        for id in destinations { await service.sendBytes([message.rawValue], to: id) }
    }

    private func pump() async {
        let now = Self.now()
        guard let events = schedule?.due(now: now, horizon: now + Self.lookAhead), !events.isEmpty else { return }
        var messages: [RytmMIDIService.Timed] = []
        for event in events {
            let time = Self.hostTime(event.time)
            messages += destinations.map { .init(bytes: [event.message.rawValue], hostTime: time, destination: $0) }
            switch event.message {
            case .start: songClock = 0; isCounting = true
            case .resume: isCounting = true
            case .clock where isCounting:
                if let fourOutput {
                    messages += (four?.messages(atClock: songClock) ?? []).map { .init(bytes: $0, hostTime: time, destination: fourOutput) }
                }
                songClock += 1
            default: break
            }
        }
        // In one call, so that a Stop cannot slip between a waiting Start and its clocks.
        await service.send(messages)
    }

    private static let secondsPerHostTick: Double = {
        var base = mach_timebase_info_data_t()
        mach_timebase_info(&base)
        return Double(base.numer) / Double(base.denom) / 1_000_000_000
    }()

    static func now() -> Double { Double(mach_absolute_time()) * secondsPerHostTick }
    static func hostTime(_ seconds: Double) -> UInt64 { UInt64(seconds / secondsPerHostTick) }
}
