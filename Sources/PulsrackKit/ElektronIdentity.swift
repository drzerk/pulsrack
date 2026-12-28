import Foundation

/// Asking an Elektron device who it is and which OS it runs.
///
/// Elektron does not document these two requests. The framing and the request numbers follow what the
/// open-source program Elektroid (github.com/dagargo/elektroid, commit cc097859ef) sends and expects;
/// the code here is written for Pulsrack. Both requests only read and are verified on Analog Four MKII
/// (OS 1.55B) and Analog Rytm MKII (OS 1.72); see `docs/HARDWARE_DISCOVERY.md`.
///
///     F0 00 20 3C 10 00 <packed message> F7
///     message: sequence (2) · answered sequence (2) · type · data
public enum ElektronIdentity {
    public static let head: [UInt8] = [0xF0, 0x00, 0x20, 0x3C, 0x10, 0x00]

    public enum Question: UInt8, Sendable, CaseIterable {
        case device = 0x01
        case software = 0x02
    }

    public struct Reply: Sendable, Equatable {
        public var question: Question
        public var sequence: UInt16
        public var data: [UInt8]
    }

    public static func request(_ question: Question, sequence: UInt16) -> Data {
        frame([UInt8(sequence >> 8), UInt8(sequence & 0xFF), 0, 0, question.rawValue])
    }

    /// True only for exactly one of the two questions above, with nothing added.
    public static func isRequest(_ data: Data) -> Bool {
        guard let message = message(in: data), message.count == 5, message[2] == 0, message[3] == 0,
              let question = Question(rawValue: message[4]) else { return false }
        return data == request(question, sequence: UInt16(message[0]) << 8 | UInt16(message[1]))
    }

    /// Anything of this family, which the app's dump reader must leave alone.
    public static func belongs(_ data: Data) -> Bool { data.starts(with: head) }

    public static func reply(_ data: Data) -> Reply? {
        guard let message = message(in: data), message.count > 5, message[4] & 0x80 != 0,
              let question = Question(rawValue: message[4] & 0x7F) else { return nil }
        return Reply(question: question, sequence: UInt16(message[2]) << 8 | UInt16(message[3]), data: Array(message.dropFirst(5)))
    }

    /// Device number and the name the device gives itself.
    public static func device(in reply: Reply) -> (id: UInt8, name: String)? {
        // id · number of supported messages · those messages · name, ended by zero
        guard reply.question == .device, reply.data.count >= 2 else { return nil }
        let start = 2 + Int(reply.data[1])
        guard start < reply.data.count else { return nil }
        return (reply.data[0], text(reply.data[start...]))
    }

    /// The OS version, such as "1.72".
    public static func version(in reply: Reply) -> String? {
        // build number (5) · version, ended by zero
        guard reply.question == .software, reply.data.count > 5 else { return nil }
        let version = text(reply.data[5...])
        return version.isEmpty ? nil : version
    }

    private static func text(_ bytes: ArraySlice<UInt8>) -> String {
        let printable = bytes.prefix { $0 != 0 }.filter { $0 >= 0x20 && $0 < 0x7F }
        return String(decoding: printable.prefix(64), as: UTF8.self)
    }

    static func frame(_ message: [UInt8]) -> Data { Data(head + pack(message) + [0xF7]) }

    private static func message(in data: Data) -> [UInt8]? {
        let bytes = [UInt8](data)
        guard bytes.count > head.count + 1, bytes.starts(with: head), bytes.last == 0xF7 else { return nil }
        let body = bytes[head.count ..< bytes.count - 1]
        guard body.allSatisfy({ $0 < 0x80 }) else { return nil }
        return unpack(Array(body))
    }

    /// Seven bytes become eight: the top bits first (bit 6 for the first byte), then the lower seven of each.
    static func pack(_ raw: [UInt8]) -> [UInt8] {
        stride(from: 0, to: raw.count, by: 7).flatMap { start -> [UInt8] in
            let group = raw[start ..< min(start + 7, raw.count)]
            let tops = group.enumerated().reduce(UInt8(0)) { $0 | ($1.element >> 7) << (6 - $1.offset) }
            return [tops] + group.map { $0 & 0x7F }
        }
    }

    static func unpack(_ packed: [UInt8]) -> [UInt8] {
        stride(from: 0, to: packed.count, by: 8).flatMap { start -> [UInt8] in
            let tops = packed[start]
            return packed[(start + 1) ..< min(start + 8, packed.count)].enumerated().map { $0.element | ((tops >> (6 - $0.offset)) & 1) << 7 }
        }
    }
}

/// What "Nur Lesen" lets through to a device: questions, and nothing that changes it.
public enum MIDIWriteGate {
    public static func isReadRequest(_ data: Data) -> Bool {
        if ElektronIdentity.isRequest(data) { return true }
        // A dump request carries its number in byte 9; it must match a request built here byte for byte.
        guard data.count == 15 else { return false }
        let number = data[data.startIndex + 9]
        return ElektronSysEx.Object.allCases.contains {
            data == ElektronSysEx.workingRequest($0, number: number) || data == ElektronSysEx.storedRequest($0, number: number)
        }
    }

    public static func allows(_ data: Data, readOnly: Bool) -> Bool { !readOnly || isReadRequest(data) }
}
