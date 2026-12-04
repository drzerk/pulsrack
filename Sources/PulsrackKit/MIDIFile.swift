import Foundation

/// A recorded MIDI message, in seconds from the start of the take.
public struct RecordedMIDI: Sendable, Equatable {
    public var time: TimeInterval
    public var bytes: [UInt8]

    public init(time: TimeInterval, bytes: [UInt8]) {
        self.time = time
        self.bytes = bytes
    }

    public var channel: Int { Int((bytes.first ?? 0) & 0x0F) }
    public var isNoteOn: Bool { bytes.count == 3 && bytes[0] & 0xF0 == 0x90 && bytes[2] > 0 }
    var isNoteOff: Bool { bytes.count == 3 && (bytes[0] & 0xF0 == 0x80 || (bytes[0] & 0xF0 == 0x90 && bytes[2] == 0)) }
}

/// Standard MIDI file, format 1: a tempo track, then one track per MIDI channel.
public enum MIDIFile {
    private static let ticksPerBeat = 480

    public static func data(events: [RecordedMIDI], bpm: Double, trackName: (Int) -> String = { "Channel \($0 + 1)" }) -> Data {
        let bpm = min(max(bpm, 20), 400)
        let channelEvents = events.filter { ($0.bytes.first ?? 0) >= 0x80 && $0.bytes[0] < 0xF0 }
        let channels = Set(channelEvents.map(\.channel)).sorted()
        let end = channelEvents.map(\.time).max() ?? 0

        func tick(_ time: TimeInterval) -> Int { Int((max(0, time) * bpm / 60 * Double(ticksPerBeat)).rounded()) }

        let microseconds = Int((60_000_000 / bpm).rounded())
        var tracks = [chunk([0, 0xFF, 0x51, 0x03, UInt8(microseconds >> 16 & 0xFF), UInt8(microseconds >> 8 & 0xFF), UInt8(microseconds & 0xFF)])]
        for channel in channels {
            var list = channelEvents.enumerated().filter { $0.element.channel == channel }
                .sorted { ($0.element.time, $0.offset) < ($1.element.time, $1.offset) }.map(\.element)
            // A note still held when recording stopped ends with the take.
            var open: [UInt8: Int] = [:]
            for event in list {
                if event.isNoteOn { open[event.bytes[1], default: 0] += 1 }
                if event.isNoteOff, let count = open[event.bytes[1]] { open[event.bytes[1]] = count > 1 ? count - 1 : nil }
            }
            for (note, count) in open.sorted(by: { $0.key < $1.key }) {
                list += Array(repeating: RecordedMIDI(time: end, bytes: [0x80 | UInt8(channel), note, 0]), count: count)
            }
            let name = Array(trackName(channel).utf8.prefix(60))
            var body: [UInt8] = [0, 0xFF, 0x03, UInt8(name.count)] + name
            var last = 0
            for event in list {
                let now = tick(event.time)
                body += variableLength(max(0, now - last)) + event.bytes
                last = max(last, now)
            }
            tracks.append(chunk(body))
        }
        var out: [UInt8] = Array("MThd".utf8) + [0, 0, 0, 6, 0, 1]
        out += [UInt8(tracks.count >> 8), UInt8(tracks.count & 0xFF), UInt8(ticksPerBeat >> 8), UInt8(ticksPerBeat & 0xFF)]
        return Data(out + tracks.flatMap { $0 })
    }

    private static func chunk(_ events: [UInt8]) -> [UInt8] {
        let body = events + [0, 0xFF, 0x2F, 0x00]
        let size = body.count
        return Array("MTrk".utf8) + [24, 16, 8, 0].map { UInt8(size >> $0 & 0xFF) } + body
    }

    static func variableLength(_ value: Int) -> [UInt8] {
        var out = [UInt8(value & 0x7F)]
        var rest = value >> 7
        while rest > 0 {
            out.insert(UInt8(rest & 0x7F) | 0x80, at: 0)
            rest >>= 7
        }
        return out
    }
}
