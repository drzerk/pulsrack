import Foundation

/// Plays an A4 Pattern as notes, one MIDI clock at a time, so it stays on the same grid as the clock.
/// Tracks 1...4 go to MIDI channels 1...4. Microtiming, trig conditions and parameter locks are not played.
public struct FourPlayer: Sendable {
    public static let clocksPerStep = 6
    public static let clocksPerBar = 96
    /// The note a step without offset plays, per voice: bass, stab, lead, pad.
    public static let baseNotes = [36, 60, 60, 48]
    /// A length of 127 holds the note until the track's next trig.
    private static let held = 127

    private struct Sounding: Sendable {
        var channel: UInt8
        var note: UInt8
        /// Nil while held until the next trig.
        var endsAt: Int?
    }

    public private(set) var pattern: A4Pattern
    private var waiting: A4Pattern?
    private var sounding: [Sounding] = []
    /// Every note started since the last release, in case its scheduled end was taken back.
    private var started: Set<[UInt8]> = []

    public init(pattern: A4Pattern) {
        self.pattern = pattern
    }

    /// A new Pattern takes over at the next bar.
    public mutating func change(to next: A4Pattern) {
        if next != pattern { waiting = next } else { waiting = nil }
    }

    /// The messages that belong to clock number `clock`, counted from Start.
    public mutating func messages(atClock clock: Int) -> [[UInt8]] {
        if clock % Self.clocksPerBar == 0, let next = waiting {
            pattern = next
            waiting = nil
        }
        var out: [[UInt8]] = []
        func end(where isOver: (Sounding) -> Bool) {
            for note in sounding where isOver(note) { out.append([0x80 | note.channel, note.note, 0]) }
            sounding.removeAll(where: isOver)
        }
        end { $0.endsAt.map { $0 <= clock } ?? false }
        guard clock % Self.clocksPerStep == 0 else { return out }
        // A voice with no trigs left must not hold its last note.
        let silent = Set((0 ..< 4).filter { pattern.tracks[$0].activeTrigCount == 0 }.map(UInt8.init))
        end { silent.contains($0.channel) }
        for index in 0 ..< 4 {
            let track = pattern.tracks[index]
            let step = track.steps[(clock / Self.clocksPerStep) % max(1, track.length)]
            guard step.isEnabled else { continue }
            let channel = UInt8(index)
            end { $0.channel == channel }
            let note = UInt8(min(max(Self.baseNotes[index] + step.noteOffset, 0), 127))
            out.append([0x90 | channel, note, UInt8(min(max(step.velocity, 1), 127))])
            let clocks = step.length >= Self.held ? nil : max(1, step.length * Self.clocksPerStep / 14)
            sounding.append(Sounding(channel: channel, note: note, endsAt: clocks.map { clock + $0 }))
            started.insert([channel, note])
        }
        return out
    }

    /// Note-offs for everything that may still sound.
    public mutating func release() -> [[UInt8]] {
        let out = started.sorted { $0.lexicographicallyPrecedes($1) }.map { [0x80 | $0[0], $0[1], 0] }
        started = []
        sounding = []
        if let waiting { pattern = waiting }
        waiting = nil
        return out
    }
}
