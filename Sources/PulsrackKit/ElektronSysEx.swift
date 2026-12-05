import Foundation

/// The dump format the Analog Rytm itself sends and accepts:
/// F0 00 20 3C 07 00 <id> 01 01 <number> <7-bit data> <checksum 2> <length 2> F7
/// Format knowledge from libanalogrytm (MIT), checked against a real project dump.
public enum ElektronSysEx {
    public enum Object: UInt8, Sendable, CaseIterable {
        case kit = 0, sound = 1, pattern = 2

        public var title: String { switch self { case .kit: "Kit"; case .sound: "Sound"; case .pattern: "Pattern" } }
        /// Dump id of a stored slot and of the working memory.
        public var storedID: UInt8 { 0x52 + rawValue }
        public var workingID: UInt8 { 0x58 + rawValue }
        var requestID: UInt8 { 0x68 + rawValue }
        var storedRequestID: UInt8 { 0x62 + rawValue }
    }

    private static let head: [UInt8] = [0xF0, 0x00, 0x20, 0x3C, 0x07, 0x00]
    private static let headerSize = 10
    private static let trailerSize = 5

    public struct Dump: Sendable, Equatable {
        public var object: Object
        /// Read from the working memory, not a stored slot.
        public var isWorking: Bool
        public var number: UInt8
        /// The decoded 8-bit data.
        public var raw: [UInt8]

        public init(object: Object, isWorking: Bool, number: UInt8, raw: [UInt8]) {
            self.object = object
            self.isWorking = isWorking
            self.number = number
            self.raw = raw
        }
    }

    /// Asks for what is in working memory, unsaved changes included. For a sound, `number` is the track (0...11).
    public static func workingRequest(_ object: Object, number: UInt8 = 0) -> Data {
        request(object.requestID, number)
    }

    /// Asks for a stored slot. Reading changes nothing on the device.
    public static func storedRequest(_ object: Object, number: UInt8) -> Data {
        request(object.storedRequestID, number)
    }

    private static func request(_ id: UInt8, _ number: UInt8) -> Data {
        Data(head + [id, 0x01, 0x01, number & 0x7F, 0x00, 0x00, 0x00, 0x05, 0xF7])
    }

    /// Nil unless `frame` is an intact kit, sound or pattern dump.
    public static func parse(_ frame: Data) -> Dump? {
        let bytes = [UInt8](frame)
        guard bytes.count > headerSize + trailerSize, Array(bytes.prefix(6)) == head, bytes.last == 0xF7 else { return nil }
        let id = bytes[6]
        guard let object = Object.allCases.first(where: { id == $0.storedID || id == $0.workingID }) else { return nil }
        let end = bytes.count - trailerSize
        let body = bytes[headerSize..<end]
        guard body.allSatisfy({ $0 < 0x80 }),
              Int(bytes[end]) << 7 | Int(bytes[end + 1]) == checksum(body),
              Int(bytes[end + 2]) << 7 | Int(bytes[end + 3]) == bytes.count - headerSize else { return nil }
        return Dump(object: object, isWorking: id == object.workingID, number: bytes[9],
                    raw: [UInt8](RytmMIDICodec.unpack7Bit(Data(body))))
    }

    public static func encode(_ dump: Dump) -> Data {
        let body = [UInt8](RytmMIDICodec.pack7Bit(Data(dump.raw)))
        let sum = checksum(body[...])
        let length = body.count + trailerSize
        var out = head
        out += [dump.isWorking ? dump.object.workingID : dump.object.storedID, 0x01, 0x01, dump.number & 0x7F]
        out += body
        out += [UInt8(sum >> 7), UInt8(sum & 0x7F), UInt8((length >> 7) & 0x7F), UInt8(length & 0x7F), 0xF7]
        return Data(out)
    }

    /// The device may update unrelated bytes; every byte we changed must come back as sent.
    public static func changedBytesMatch(before: [UInt8], sent: [UInt8], received: [UInt8]) -> Bool {
        guard before.count == sent.count, sent.count == received.count else { return false }
        return sent.indices.allSatisfy { sent[$0] == before[$0] || received[$0] == sent[$0] }
    }

    private static func checksum(_ body: ArraySlice<UInt8>) -> Int {
        body.reduce(0) { $0 + Int($1) } & 0x3FFF
    }
}

extension RytmParameter {
    private var isDelayTime: Bool { minValue == 1 && maxValue == 128 }
    private var isDepth: Bool { shortName == "DEP" && minValue == -128 }

    /// The shown value of the device's 7-bit value.
    public func shown(fromRaw raw: Int) -> Int {
        let value = isDepth ? (raw - 64) * 2 : isDelayTime ? raw + 1 : minValue < 0 ? raw - 64 : raw
        return Self.clamp(value, min: minValue, max: maxValue)
    }

    /// The device's 7-bit value of a shown value.
    public func raw(fromShown value: Int) -> Int {
        let raw = isDepth ? value / 2 + 64 : isDelayTime ? value - 1 : minValue < 0 ? value + 64 : value
        return Self.clamp(raw, min: 0, max: 127)
    }
}
