import Foundation

/// Which Elektron instrument answered.
public enum ElektronDeviceKind: String, Codable, Sendable {
    case rytm, four, other

    /// Device numbers as Elektroid lists them in res/elektron/devices.json.
    public init(deviceID: UInt8) {
        switch deviceID {
        case 8, 16: self = .rytm
        case 4, 14: self = .four
        default: self = .other
        }
    }

    /// A guess from a port name. Not an identification.
    public static func guess(portName: String) -> ElektronDeviceKind? {
        let name = portName.lowercased()
        if name.contains("rytm") { return .rytm }
        if name.contains("analog four") { return .four }
        return name.contains("elektron") ? .other : nil
    }
}

public struct DiscoveredDevice: Codable, Sendable, Equatable, Identifiable {
    public var portName: String
    public var inputID: Int32
    public var outputID: Int32
    public var kind: ElektronDeviceKind
    /// The device's own name. Nil if it did not answer.
    public var name: String?
    public var deviceID: UInt8?
    public var osVersion: String?

    public var id: Int32 { outputID }
    /// Only an answer from the device identifies it; a port name is a guess.
    public var isConfirmed: Bool { deviceID != nil }

    public init(portName: String, inputID: Int32, outputID: Int32, kind: ElektronDeviceKind,
                name: String? = nil, deviceID: UInt8? = nil, osVersion: String? = nil) {
        self.portName = portName
        self.inputID = inputID
        self.outputID = outputID
        self.kind = kind
        self.name = name
        self.deviceID = deviceID
        self.osVersion = osVersion
    }
}

/// What Pulsrack can say about an OS version.
public enum FirmwareSupport: Sendable, Equatable {
    /// Kit and Pattern dumps of these versions are read.
    case dumpsKnown
    /// Newer or older than the versions whose layout is known; every dump is still checked before use.
    case dumpsUnchecked
    /// Pulsrack has no dumps for this device.
    case noDumps
    case unknown

    public static func of(_ kind: ElektronDeviceKind, version: String?) -> FirmwareSupport {
        if kind != .rytm { return .noDumps }
        guard let version, let number = Double(version.prefix { $0.isNumber || $0 == "." }) else { return .unknown }
        return (1.50 ... 1.72).contains(number) ? .dumpsKnown : .dumpsUnchecked
    }

    public var allowsDumpWrite: Bool { self == .dumpsKnown || self == .unknown }

    public var text: String {
        switch self {
        case .dumpsKnown: "Kit und Pattern bekannt (OS 1.50 bis 1.72)"
        case .dumpsUnchecked: "Dump-Format ungeprüft: Lesen erlaubt, Schreiben gesperrt."
        case .noDumps: "Nur Live-Steuerung, keine Dumps"
        case .unknown: "OS-Version unbekannt"
        }
    }
}

/// A MIDI input and output that carry the same name.
public struct MIDIPortPair: Sendable, Equatable {
    public var name: String
    public var inputID: Int32
    public var outputID: Int32

    public init(name: String, inputID: Int32, outputID: Int32) {
        self.name = name
        self.inputID = inputID
        self.outputID = outputID
    }

    /// Ports that look like Elektron's. Others are never spoken to.
    public static func elektron(inputs: [MIDIEndpointDescriptor], outputs: [MIDIEndpointDescriptor]) -> [MIDIPortPair] {
        var free = inputs
        return outputs.compactMap { output in
            guard ElektronDeviceKind.guess(portName: output.name) != nil,
                  let index = free.firstIndex(where: { $0.name == output.name }) else { return nil }
            return MIDIPortPair(name: output.name, inputID: free.remove(at: index).id, outputID: output.id)
        }
    }
}

/// Sends one question to a port and returns the first reply that `accept` takes, or nil after waiting.
public typealias ElektronAsk = @Sendable (_ request: Data, _ pair: MIDIPortPair,
                                          _ accept: @escaping @Sendable (Data) -> Bool) async -> Data?

public enum DeviceDiscovery {
    public static func run(_ pairs: [MIDIPortPair], ask: ElektronAsk) async -> [DiscoveredDevice] {
        var found: [DiscoveredDevice] = []
        for pair in pairs {
            var device = DiscoveredDevice(portName: pair.name, inputID: pair.inputID, outputID: pair.outputID,
                                          kind: ElektronDeviceKind.guess(portName: pair.name) ?? .other)
            if let reply = await question(.device, sequence: 1, pair: pair, ask: ask),
               let answer = ElektronIdentity.device(in: reply) {
                device.deviceID = answer.id
                device.name = answer.name
                device.kind = ElektronDeviceKind(deviceID: answer.id)
                device.osVersion = await question(.software, sequence: 2, pair: pair, ask: ask).flatMap(ElektronIdentity.version(in:))
            }
            found.append(device)
        }
        return found
    }

    private static func question(_ question: ElektronIdentity.Question, sequence: UInt16, pair: MIDIPortPair,
                                 ask: ElektronAsk) async -> ElektronIdentity.Reply? {
        let matches: @Sendable (Data) -> Bool = {
            guard let reply = ElektronIdentity.reply($0) else { return false }
            return reply.question == question && reply.sequence == sequence
        }
        return await ask(ElektronIdentity.request(question, sequence: sequence), pair, matches).flatMap(ElektronIdentity.reply)
    }
}
