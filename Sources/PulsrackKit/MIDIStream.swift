import Foundation

/// Turns incoming Universal MIDI Packet words back into SysEx messages.
public struct SysExAssembler: Sendable {
    /// Upper bound (1 MB) on an in-flight SysEx frame so malformed/endless UMP Continue packets cannot grow unboundedly.
    public static let maxFrameBytes = 1 << 20
    private var buffer: [UInt8] = []

    public init() {}

    /// The notes, controllers and other channel messages in these words, as MIDI 1.0 bytes.
    public static func channelMessages(words: [UInt32]) -> [[UInt8]] {
        var out: [[UInt8]] = []
        var index = 0
        while index < words.count {
            let word = words[index]
            let type = word >> 28
            if type == 0x2 {
                let status = UInt8(word >> 16 & 0xFF)
                let bytes = [status, UInt8(word >> 8 & 0x7F), UInt8(word & 0x7F)]
                out.append(status & 0xF0 == 0xC0 || status & 0xF0 == 0xD0 ? Array(bytes.prefix(2)) : bytes)
            }
            index += [0x0, 0x1, 0x2, 0x6, 0x7].contains(type) ? 1 : [0x3, 0x4, 0x8, 0x9, 0xA].contains(type) ? 2 : [0xB, 0xC].contains(type) ? 3 : 4
        }
        return out
    }

    /// True if these words carry a MIDI clock.
    public static func hasClock(words: [UInt32]) -> Bool {
        var index = 0
        while index < words.count {
            let word = words[index]
            let type = word >> 28
            if type == 0x1, word >> 16 & 0xFF == 0xF8 { return true }
            index += [0x0, 0x1, 0x2, 0x6, 0x7].contains(type) ? 1 : [0x3, 0x4, 0x8, 0x9, 0xA].contains(type) ? 2 : [0xB, 0xC].contains(type) ? 3 : 4
        }
        return false
    }

    /// The messages completed by these words. Words must arrive in order.
    public mutating func feed(words: [UInt32]) -> [Data] {
        var out: [Data] = []
        var index = 0
        while index < words.count {
            let word = words[index]
            let type = word >> 28
            // Packet length depends on the message type; data words must never be read as headers.
            let length = switch type {
            case 0x0, 0x1, 0x2, 0x6, 0x7: 1
            case 0x3, 0x4, 0x8, 0x9, 0xA: 2
            case 0xB, 0xC: 3
            default: 4
            }
            defer { index += length }
            guard type == 0x3, index + 1 < words.count else { continue }
            let part = (word >> 20) & 0x0F
            let count = Int((word >> 16) & 0x0F)
            let next = words[index + 1]
            let bytes = [word >> 8, word, next >> 24, next >> 16, next >> 8, next].map { UInt8($0 & 0x7F) }
            if part <= 1 { buffer = [0xF0] }
            guard !buffer.isEmpty else { continue }
            let slice = bytes.prefix(min(count, 6))
            if buffer.count + slice.count + 1 > Self.maxFrameBytes {
                buffer.removeAll(keepingCapacity: false)
                continue
            }
            buffer += slice
            if part == 0 || part == 3 {
                out.append(Data(buffer + [0xF7]))
                buffer = []
            }
        }
        return out
    }
}
