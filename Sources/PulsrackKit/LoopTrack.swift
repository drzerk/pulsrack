import Foundation

/// One clip going round at its own length.
public struct LoopTrack: Sendable {
    public struct Event: Sendable, Equatable {
        /// Quarter notes from the start of the clip.
        public var beat: Double
        public var note: UInt8
        /// Zero releases the note.
        public var velocity: UInt8

        public init(beat: Double, note: UInt8, velocity: UInt8) {
            self.beat = beat
            self.note = note
            self.velocity = velocity
        }
    }

    public let events: [Event]
    public let length: Double
    private var next = 0
    private var round = 0

    public init(_ clip: MIDIClip) {
        let length = clip.lengthInBeats
        self.length = length
        events = clip.notes.filter { $0.start < length }.flatMap { note in
            let key = UInt8(min(max(note.note, 0), 127))
            let start = max(0, note.start)
            return [Event(beat: start, note: key, velocity: UInt8(min(max(note.velocity, 1), 127))),
                    Event(beat: max(start, min(note.start + note.length, length - 0.01)), note: key, velocity: 0)]
        }
        // At the same moment, releases come first.
        .sorted { ($0.beat, $0.velocity) < ($1.beat, $1.velocity) }
    }

    /// The events that have become due up to `beat` since the start of playing.
    public mutating func due(upTo beat: Double) -> [Event] {
        guard !events.isEmpty else { return [] }
        var out: [Event] = []
        while Double(round) * length + events[next].beat <= beat, out.count < 4096 {
            out.append(events[next])
            next += 1
            if next == events.count {
                next = 0
                round += 1
            }
        }
        return out
    }
}
