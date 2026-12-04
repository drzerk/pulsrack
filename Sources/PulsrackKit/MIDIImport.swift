import Foundation

/// A note of an imported clip. Times are in quarter notes.
public struct ClipNote: Codable, Sendable, Equatable {
    public var start: Double
    public var length: Double
    public var note: Int
    public var velocity: Int

    public init(start: Double, length: Double, note: Int, velocity: Int) {
        self.start = start
        self.length = length
        self.note = note
        self.velocity = velocity
    }
}

public struct MIDIClip: Codable, Sendable, Equatable {
    public var name: String
    public var notes: [ClipNote]
    public var bpm: Double?
    /// A length that is known; otherwise whole bars up to the last note.
    public var beats: Double?

    public init(name: String, notes: [ClipNote], bpm: Double? = nil, beats: Double? = nil) {
        self.beats = beats
        self.name = name
        self.notes = notes.sorted { ($0.start, $0.note) < ($1.start, $1.note) }
        self.bpm = bpm
    }

    /// Whole bars of four quarters, at least one.
    public var lengthInBeats: Double { beats.map { max(0.25, $0) } ?? max(4, (((notes.map { $0.start + 0.01 }.max() ?? 0) / 4).rounded(.up)) * 4) }
}

public enum MIDIImport {
    private static let noteLimit = 20_000

    /// Reads a standard MIDI file. All its tracks become one clip. Nil if it is not one or holds no notes.
    public static func clip(from data: Data, name: String) -> MIDIClip? {
        let bytes = [UInt8](data)
        guard bytes.count > 14, Array(bytes.prefix(4)) == Array("MThd".utf8) else { return nil }
        let division = Int(bytes[12]) << 8 | Int(bytes[13])
        guard division > 0, division < 0x8000 else { return nil }
        var notes: [ClipNote] = []
        var bpm: Double?
        var at = 8 + (bytes[4..<8].reduce(0) { $0 << 8 | Int($1) })
        while at + 8 <= bytes.count {
            let size = bytes[(at + 4)..<(at + 8)].reduce(0) { $0 << 8 | Int($1) }
            let start = at + 8
            guard size >= 0, size <= bytes.count - start else { break }
            if Array(bytes[at..<(at + 4)]) == Array("MTrk".utf8) {
                read(Array(bytes[start..<(start + size)]), division: division, into: &notes, bpm: &bpm)
            }
            at = start + size
        }
        return notes.isEmpty ? nil : MIDIClip(name: name, notes: notes, bpm: bpm)
    }

    private static func read(_ body: [UInt8], division: Int, into notes: inout [ClipNote], bpm: inout Double?) {
        var i = 0, tick = 0
        var running: UInt8 = 0
        var open: [Int: [(tick: Int, velocity: Int)]] = [:]
        func variable() -> Int? {
            var value = 0
            for _ in 0..<4 {
                guard i < body.count else { return nil }
                let byte = body[i]
                i += 1
                value = value << 7 | Int(byte & 0x7F)
                if byte & 0x80 == 0 { return value }
            }
            return nil
        }
        func close(_ key: Int, at end: Int) {
            guard var list = open[key], !list.isEmpty, notes.count < noteLimit else { return }
            let begun = list.removeFirst()
            open[key] = list
            notes.append(ClipNote(start: Double(begun.tick) / Double(division),
                                  length: max(1.0 / 32, Double(end - begun.tick) / Double(division)),
                                  note: key & 0x7F, velocity: begun.velocity))
        }
        while i < body.count {
            guard let delta = variable(), i < body.count else { break }
            tick += delta
            var status = body[i]
            if status & 0x80 != 0 { i += 1 } else { status = running }
            if status == 0xFF || status == 0xF0 || status == 0xF7 {
                var kind: UInt8 = 0
                if status == 0xFF {
                    guard i < body.count else { break }
                    kind = body[i]
                    i += 1
                }
                guard let length = variable(), length <= body.count - i else { break }
                if status == 0xFF, kind == 0x51, length == 3, bpm == nil {
                    let microseconds = Int(body[i]) << 16 | Int(body[i + 1]) << 8 | Int(body[i + 2])
                    if microseconds > 0 { bpm = (60_000_000 / Double(microseconds) * 10).rounded() / 10 }
                }
                i += length
                continue
            }
            guard status & 0x80 != 0, status < 0xF0 else { break }
            running = status
            let width = status & 0xF0 == 0xC0 || status & 0xF0 == 0xD0 ? 1 : 2
            guard width <= body.count - i else { break }
            let first = Int(body[i] & 0x7F), second = width == 2 ? Int(body[i + 1] & 0x7F) : 0
            i += width
            let key = Int(status & 0x0F) << 7 | first
            if status & 0xF0 == 0x90 && second > 0 {
                open[key, default: []].append((tick, second))
            } else if status & 0xF0 == 0x80 || status & 0xF0 == 0x90 {
                close(key, at: tick)
            }
        }
        for key in open.keys.sorted() { while open[key]?.isEmpty == false { close(key, at: tick) } }
    }

    /// The drum track a General MIDI drum note means.
    public static func drumTrack(for note: Int) -> Int? {
        switch note {
        case 35, 36: 1
        case 38, 40: 2
        case 37: 3
        case 39: 4
        case 41: 5
        case 43, 45: 6
        case 47: 7
        case 48, 50: 8
        case 42, 44: 9
        case 46: 10
        case 49, 51, 52, 53, 55, 57, 59: 11
        case 54, 56: 12
        default: nil
        }
    }

    /// True when the clip reads like a drum part: several different drum notes and little else.
    public static func looksLikeDrums(_ clip: MIDIClip) -> Bool {
        let tracks = Set(clip.notes.compactMap { drumTrack(for: $0.note) })
        let known = clip.notes.filter { drumTrack(for: $0.note) != nil }.count
        return tracks.count >= 2 && known * 10 >= clip.notes.count * 8
    }

    public struct Result: Sendable, Equatable {
        public var pattern: RytmPattern
        public var placed: Int
        /// Notes after step 64, on a locked track, or with no drum track.
        public var left: Int
        public var tracks: [Int]
    }

    /// Writes the clip into `pattern` in sixteenths, keeping timing as microtiming.
    /// With a `track`, every note goes there and keeps its pitch against the most used note.
    /// Without one, drum notes spread over their tracks. Tracks that receive notes are replaced.
    public static func place(_ clip: MIDIClip, into pattern: RytmPattern, track: Int? = nil) -> Result {
        var out = pattern
        var placed = 0, left = 0
        var cleared: Set<Int> = []
        let counts = Dictionary(grouping: clip.notes, by: \.note).mapValues(\.count)
        let root = counts.max { ($0.value, -$0.key) < ($1.value, -$1.key) }?.key ?? 60
        let steps = min(64, max(16, Int(clip.lengthInBeats * 4)))
        for note in clip.notes {
            guard let target = track ?? drumTrack(for: note.note), out.tracks.indices.contains(target - 1),
                  !out.tracks[target - 1].isLocked else { left += 1; continue }
            let exact = note.start * 4
            let step = Int(exact.rounded())
            guard step >= 0, step < 64 else { left += 1; continue }
            if cleared.insert(target).inserted {
                out.tracks[target - 1].steps = (0..<64).map { RytmStepTrig(stepIndex: $0) }
                out.tracks[target - 1].length = steps
                out.tracks[target - 1].euclideanEnabled = false
            }
            // One trig per step; the loudest note wins.
            let existing = out.tracks[target - 1].steps[step]
            if existing.isEnabled && existing.velocity >= note.velocity { left += 1; continue }
            if existing.isEnabled { left += 1; placed -= 1 }
            out.tracks[target - 1].steps[step] = RytmStepTrig(
                stepIndex: step, isEnabled: true, noteOffset: track == nil ? 0 : note.note - root,
                velocity: note.velocity, microtiming: Int(((exact - Double(step)) * 24).rounded()))
            placed += 1
        }
        if !cleared.isEmpty {
            out.masterLength = max(out.masterLength, steps)
            if let bpm = clip.bpm, track == nil { out.bpm = min(max(bpm, 30), 300) }
        }
        return Result(pattern: out, placed: placed, left: left, tracks: cleared.sorted())
    }

    /// What a pattern track plays, as a clip, for instruments.
    public static func clip(of track: RytmTrackSequence, root: Int = 48) -> MIDIClip {
        MIDIClip(name: "Pattern track \(track.trackNumber)", notes: track.steps.prefix(track.length).filter(\.isEnabled).map {
            ClipNote(start: max(0, (Double($0.stepIndex) + Double($0.microtiming) / 24) / 4), length: 0.25,
                     note: min(max(root + $0.noteOffset, 0), 127), velocity: $0.velocity)
        }, beats: Double(track.length) / 4)
    }
}
