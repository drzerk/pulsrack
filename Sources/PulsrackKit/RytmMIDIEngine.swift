import CoreMIDI
import Foundation
import Synchronization

/// Analog Rytm hardware generation.
public enum RytmHardwareModel: String, CaseIterable, Codable, Sendable, Identifiable {
    case mk2 = "Analog Rytm MKII"
    case mk1 = "Analog Rytm MKI"

    public var id: String { rawValue }
}

/// CoreMIDI endpoint descriptor safe to pass across actors.
public struct MIDIEndpointDescriptor: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: Int32 // kMIDIPropertyUniqueID
    public var name: String
    public var isOverbridgePort: Bool

    public init(id: Int32, name: String, isOverbridgePort: Bool) {
        self.id = id
        self.name = name
        self.isOverbridgePort = isOverbridgePort
    }
}

/// Channel & routing configuration matching `GLOBAL > MIDI CONFIG > CHANNELS`.
public struct RytmMIDIProfile: Codable, Sendable, Equatable {
    public var hardwareModel: RytmHardwareModel
    public var trackBaseChannel: UInt8 // Default 0 (Ch 1..12 = 0..11)
    public var fxChannel: UInt8 // Default 12 (Ch 13)
    public var autoChannel: UInt8 // Default 13 (Ch 14)
    public var perfChannel: UInt8 // Default 14 (Ch 15)
    public var useNRPN: Bool
    public var sysexPacingMs: Int // Delay between bulk SysEx dumps for DIN / Overbridge coexistence
    public var selectedOutputID: Int32?
    public var selectedInputID: Int32?

    public init(
        hardwareModel: RytmHardwareModel = .mk2,
        trackBaseChannel: UInt8 = 0,
        fxChannel: UInt8 = 12,
        autoChannel: UInt8 = 13,
        perfChannel: UInt8 = 14,
        useNRPN: Bool = true,
        sysexPacingMs: Int = 40,
        selectedOutputID: Int32? = nil,
        selectedInputID: Int32? = nil
    ) {
        self.hardwareModel = hardwareModel
        self.trackBaseChannel = min(trackBaseChannel, 4)
        self.fxChannel = min(fxChannel, 15)
        self.autoChannel = min(autoChannel, 15)
        self.perfChannel = min(perfChannel, 15)
        self.useNRPN = useNRPN
        self.sysexPacingMs = max(0, min(500, sysexPacingMs))
        self.selectedOutputID = selectedOutputID
        self.selectedInputID = selectedInputID
    }

    public func channel(forTrack trackNumber: Int) -> UInt8 {
        let offset = UInt8(max(0, min(11, trackNumber - 1)))
        return min(15, trackBaseChannel + offset)
    }
}

/// Pure Elektron Analog Rytm MIDI CC, NRPN, and 7-bit SysEx codec.
public enum RytmMIDICodec {
    /// Elektron Manufacturer SysEx ID (`00 20 3C`) + Analog Rytm Device Family (`07 00`).
    public static let sysexPrefix: [UInt8] = [0xF0, 0x00, 0x20, 0x3C, 0x07, 0x00]

    public enum SysExDumpKind: UInt8, Sendable {
        case kit = 0x52
        case sound = 0x53
        case pattern = 0x54
        case kitRequest = 0x62
        case soundRequest = 0x63
        case patternRequest = 0x64
    }

    static let trackCC: [(RytmPageKind, [UInt8])] = [
        (.trig, [3, 4, 5, 11, 12, 13, 14]),
        (.synth, [16, 17, 18, 19, 20, 21, 22, 23]),
        (.sample, [24, 25, 26, 27, 28, 29, 30, 31]),
        (.filter, [70, 71, 72, 73, 74, 75, 76, 77]),
        (.amp, [78, 79, 80, 81, 82, 83, 10, 7]),
        (.lfo, [102, 103, 104, 105, 106, 107, 108, 109]),
    ]

    // MARK: - NRPN & CC Message Builders

    /// Builds a 4-CC NRPN packet (`CC 99` MSB, `CC 98` LSB, `CC 6` Data MSB, `CC 38` Data LSB).
    public static func nrpnBytes(channel: UInt8, paramMSB: UInt8, paramLSB: UInt8, valueMSB: UInt8, valueLSB: UInt8 = 0) -> [UInt8] {
        let status: UInt8 = 0xB0 | (channel & 0x0F)
        return [
            status, 99, paramMSB & 0x7F,
            status, 98, paramLSB & 0x7F,
            status, 6, valueMSB & 0x7F,
            status, 38, valueLSB & 0x7F,
        ]
    }

    public static func ccBytes(channel: UInt8, controller: UInt8, value: UInt8) -> [UInt8] {
        [0xB0 | (channel & 0x0F), controller & 0x7F, value & 0x7F]
    }

    public static func noteOnBytes(channel: UInt8, note: UInt8, velocity: UInt8) -> [UInt8] {
        [0x90 | (channel & 0x0F), note & 0x7F, max(1, min(127, velocity))]
    }

    public static func noteOffBytes(channel: UInt8, note: UInt8) -> [UInt8] {
        [0x80 | (channel & 0x0F), note & 0x7F, 0]
    }

    /// Maps a page + parameter index + value into exact Analog Rytm MK1/MK2 MIDI bytes.
    public static func parameterMessages(
        page: RytmPageKind,
        parameterIndex: Int,
        rawValue: Int,
        minValue: Int,
        trackNumber: Int,
        profile: RytmMIDIProfile,
        synthSlot: Int? = nil
    ) -> [UInt8] {
        // Convert signed bipolar ranges (-64..63, -128..127, -24..24) to 0..127 MIDI MSB.
        let midiVal: UInt8
        if minValue == -128 {
            midiVal = UInt8(RytmParameter.clamp((rawValue + 128) / 2, min: 0, max: 127))
        } else if minValue < 0 {
            midiVal = UInt8(RytmParameter.clamp(rawValue + 64, min: 0, max: 127))
        } else {
            midiVal = UInt8(RytmParameter.clamp(rawValue, min: 0, max: 127))
        }

        if trackNumber == 13 || [.delay, .reverb, .distortion, .compressor, .fxLFO].contains(page) {
            let ch = profile.fxChannel
            let nrpnBase: UInt8 = switch page {
            case .delay: 0
            case .reverb: 8
            case .distortion: 16
            case .compressor: 24
            case .fxLFO: 32
            default: 0
            }
            return nrpnBytes(channel: ch, paramMSB: 2, paramLSB: nrpnBase + UInt8(parameterIndex & 0x07), valueMSB: midiVal)
        }

        let ch = profile.channel(forTrack: trackNumber)
        // Synth knobs are addressed by their place in the sound data, not by their place on screen.
        let parameterIndex = page == .synth ? synthSlot ?? parameterIndex : parameterIndex
        if profile.useNRPN {
            if page == .trig, (0..<7).contains(parameterIndex) {
                return nrpnBytes(channel: ch, paramMSB: 3, paramLSB: UInt8(parameterIndex), valueMSB: midiVal)
            }
            let nrpnLSB: UInt8? = switch page {
            case .synth: UInt8(parameterIndex & 0x07)
            case .sample: 8 + UInt8(parameterIndex & 0x07)
            case .filter: 16 + UInt8(parameterIndex & 0x07)
            case .amp: 24 + UInt8(parameterIndex & 0x07)
            case .lfo: 32 + UInt8(parameterIndex & 0x07)
            default: nil
            }
            if let lsb = nrpnLSB {
                return nrpnBytes(channel: ch, paramMSB: 1, paramLSB: lsb, valueMSB: midiVal)
            }
        }

        // Standard 7-bit CC fallback per Analog Rytm manual Appendix C
        if let list = trackCC.first(where: { $0.0 == page })?.1, list.indices.contains(parameterIndex) {
            return ccBytes(channel: ch, controller: list[parameterIndex], value: midiVal)
        }
        return []
    }

    public static func performanceMacroMessages(padIndex: Int, depth: Int, profile: RytmMIDIProfile) -> [UInt8] {
        let val = UInt8(RytmParameter.clamp(depth, min: 0, max: 127))
        let idx = UInt8(RytmParameter.clamp(padIndex, min: 0, max: 11))
        if profile.useNRPN {
            return nrpnBytes(channel: profile.perfChannel, paramMSB: 0, paramLSB: idx, valueMSB: val)
        }
        return ccBytes(channel: profile.perfChannel, controller: 35 + idx, value: val)
    }

    public static func sceneSelectMessages(sceneIndex: Int?, profile: RytmMIDIProfile) -> [UInt8] {
        let val: UInt8 = sceneIndex.map { UInt8(RytmParameter.clamp($0, min: 0, max: 11)) } ?? 127
        return ccBytes(channel: profile.autoChannel, controller: 92, value: val)
    }

    // MARK: - Elektron 7-Bit SysEx Packing & Checksum (`libanalogrytm` framing)

    /// Packs arbitrary 8-bit bytes into Elektron's 7-bit MIDI-safe blocks (1 MSB header byte per 7 payload bytes).
    public static func pack7Bit(_ raw: Data) -> Data {
        var out = Data()
        out.reserveCapacity((raw.count * 8 + 6) / 7)
        var i = 0
        while i < raw.count {
            let chunkLen = min(7, raw.count - i)
            var msbByte: UInt8 = 0
            for j in 0 ..< chunkLen {
                if (raw[i + j] & 0x80) != 0 {
                    msbByte |= (1 << (6 - j))
                }
            }
            out.append(msbByte)
            for j in 0 ..< chunkLen {
                out.append(raw[i + j] & 0x7F)
            }
            i += chunkLen
        }
        return out
    }

    /// Unpacks Elektron 7-bit SysEx blocks back into 8-bit raw payload bytes.
    public static func unpack7Bit(_ packed: Data) -> Data {
        var out = Data()
        var i = 0
        while i < packed.count {
            let msbByte = packed[i]
            i += 1
            let chunkLen = min(7, packed.count - i)
            for j in 0 ..< chunkLen {
                let high: UInt8 = ((msbByte >> (6 - j)) & 0x01) << 7
                out.append((packed[i + j] & 0x7F) | high)
            }
            i += chunkLen
        }
        return out
    }

    /// Encodes a complete Elektron Analog Rytm SysEx message targeting slot `slot` (or `0x80` live workbuffer when `workbuffer == true`).
    public static func encodeSysExMessage(kind: SysExDumpKind, slot: UInt8 = 0, workbuffer: Bool = true, payload: Data) -> Data {
        let packed = pack7Bit(payload)
        var msg = Data(sysexPrefix)
        msg.append(kind.rawValue)
        msg.append(0x01) // schema version
        msg.append(0x01) // revision
        msg.append(workbuffer ? (0x80 | (slot & 0x7F)) : (slot & 0x7F))
        msg.append(contentsOf: packed)

        let sum = packed.reduce(0) { ($0 + Int($1)) & 0x3FFF }
        msg.append(UInt8((sum >> 7) & 0x7F))
        msg.append(UInt8(sum & 0x7F))

        let totalLen = (packed.count + 5) & 0x3FFF
        msg.append(UInt8((totalLen >> 7) & 0x7F))
        msg.append(UInt8(totalLen & 0x7F))
        msg.append(0xF7)
        return msg
    }

    public struct DecodedSysExFrame: Sendable, Equatable {
        public var kind: SysExDumpKind
        public var slot: UInt8
        public var isWorkbuffer: Bool
        public var payload: Data
    }

    public static func decodeSysExMessage(_ sysex: Data) -> DecodedSysExFrame? {
        guard sysex.count >= 15,
              sysex.starts(with: Data(sysexPrefix)),
              sysex.last == 0xF7,
              let kind = SysExDumpKind(rawValue: sysex[6]) else { return nil }
        let rawSlot = sysex[9]
        let isWB = (rawSlot & 0x80) != 0
        let slot = rawSlot & 0x7F
        let packedEnd = sysex.count - 5
        guard packedEnd >= 10 else { return nil }
        let packed = sysex.subdata(in: 10 ..< packedEnd)
        let expectedSum = (Int(sysex[packedEnd]) << 7) | Int(sysex[packedEnd + 1])
        let actualSum = packed.reduce(0) { ($0 + Int($1)) & 0x3FFF }
        guard expectedSum == actualSum else { return nil }
        return DecodedSysExFrame(kind: kind, slot: slot, isWorkbuffer: isWB, payload: unpack7Bit(packed))
    }

    public static func requestDumpMessage(kind: SysExDumpKind, slot: UInt8 = 0, workbuffer: Bool = true) -> Data {
        var msg = Data(sysexPrefix)
        msg.append(kind.rawValue)
        msg.append(0x01)
        msg.append(0x01)
        msg.append(workbuffer ? (0x80 | (slot & 0x7F)) : (slot & 0x7F))
        msg.append(contentsOf: [0x00, 0x00, 0x00, 0x05, 0xF7])
        return msg
    }

    /// Encodes a `RytmKit` as JSON wrapped in a Pulsrack-internal `.syx` envelope for local file round-trips
    /// when no hardware raw dump template is available. Live hardware transfers always use `ElektronSysEx` + `RytmDeviceKit`.
    public static func exportKitSysEx(_ kit: RytmKit, slot: UInt8 = 0, workbuffer: Bool = true) throws -> Data {
        let json = try JSONEncoder().encode(kit)
        return encodeSysExMessage(kind: .kit, slot: slot, workbuffer: workbuffer, payload: json)
    }

    public static func importKitSysEx(_ data: Data) -> RytmKit? {
        guard let frame = decodeSysExMessage(data), frame.kind == .kit else { return nil }
        return try? JSONDecoder().decode(RytmKit.self, from: frame.payload)
    }
}

/// Decodes pad presses and track sound edits from the Rytm's MIDI output.
public struct RytmMIDIInput: Sendable {
    public enum Event: Sendable, Equatable {
        case pad(track: Int)
        case parameter(track: Int, page: RytmPageKind, slot: Int, rawValue: Int)
    }

    private var nrpnMSB: [UInt8?] = Array(repeating: nil, count: 16)
    private var nrpnLSB: [UInt8?] = Array(repeating: nil, count: 16)

    public init() {}

    public mutating func receive(_ bytes: [UInt8], profile: RytmMIDIProfile) -> Event? {
        guard bytes.count == 3, bytes[0] & 0x80 != 0, bytes[1] < 128, bytes[2] < 128 else { return nil }
        let kind = bytes[0] & 0xF0
        let channel = Int(bytes[0] & 0x0F)
        if kind == 0x90, bytes[2] > 0, bytes[1] < 12 {
            return .pad(track: Int(bytes[1]) + 1)
        }
        guard kind == 0xB0 else { return nil }
        let controller = bytes[1]
        if controller == 99 { nrpnMSB[channel] = bytes[2]; nrpnLSB[channel] = nil; return nil }
        if controller == 98 { nrpnLSB[channel] = bytes[2]; return nil }
        let track = channel - Int(profile.trackBaseChannel) + 1
        guard (1...12).contains(track) else { return nil }
        if controller == 6 {
            guard let msb = nrpnMSB[channel], let slot = nrpnLSB[channel] else { return nil }
            if msb == 3, slot < 7 {
                return .parameter(track: track, page: .trig, slot: Int(slot), rawValue: Int(bytes[2]))
            }
            guard msb == 1, slot < 40 else { return nil }
            let page: RytmPageKind = switch slot / 8 {
            case 0: .synth
            case 1: .sample
            case 2: .filter
            case 3: .amp
            default: .lfo
            }
            return .parameter(track: track, page: page, slot: Int(slot % 8), rawValue: Int(bytes[2]))
        }
        for (page, controllers) in RytmMIDICodec.trackCC {
            if let slot = controllers.firstIndex(of: controller) {
                return .parameter(track: track, page: page, slot: slot, rawValue: Int(bytes[2]))
            }
        }
        return nil
    }
}

/// Thread-safe CoreMIDI actor managing live NRPN/CC output, Pad/Chromatic triggers, and heap-pinned async SysEx transfers.
public actor RytmMIDIService {
    public static let shared = RytmMIDIService()

    private var client: MIDIClientRef = 0
    private var outPort: MIDIPortRef = 0
    private var inPort: MIDIPortRef = 0
    private var connectedSource: MIDIEndpointRef = 0
    private var lastSentValues: [String: [UInt8]] = [:]
    private let incoming = IncomingSysEx()
    private var onSysExReceived: (@Sendable (Data) -> Void)?
    /// "Nur Lesen": only questions leave the Mac. On until the app says otherwise.
    public private(set) var isReadOnly = true

    public init() {}

    public func setReadOnly(_ on: Bool) {
        isReadOnly = on
        // What was dropped while locked must not count as already sent.
        lastSentValues = [:]
    }

    public func start(onSysEx: (@Sendable (Data) -> Void)? = nil) {
        self.onSysExReceived = onSysEx
        guard client == 0 else { return }
        MIDIClientCreateWithBlock("PulsrackCoreMIDI" as CFString, &client) { _ in }
        MIDIOutputPortCreate(client, "PulsrackOut" as CFString, &outPort)
        MIDIInputPortCreateWithProtocol(client, "PulsrackIn" as CFString, ._1_0, &inPort) { [weak self, incoming] eventListPtr, _ in
            // Assembled here, on CoreMIDI's thread, so the packets of a long dump stay in order.
            let words = Self.words(from: eventListPtr)
            incoming.noteClock(words)
            incoming.forwardChannelMessages(words)
            for frame in incoming.feed(words) {
                Task { await self?.deliver(frame) }
            }
        }
    }

    /// Notes and controllers coming in, called on CoreMIDI's thread with the system uptime. Nil stops it.
    public func listen(_ key: String, _ handler: (@Sendable (TimeInterval, [UInt8]) -> Void)?) {
        incoming.listen(key, handler)
    }

    public func availableOutputs() -> [MIDIEndpointDescriptor] {
        let count = MIDIGetNumberOfDestinations()
        return (0 ..< count).compactMap { Self.describe(MIDIGetDestination($0)) }
    }

    public func availableInputs() -> [MIDIEndpointDescriptor] {
        let count = MIDIGetNumberOfSources()
        return (0 ..< count).compactMap { Self.describe(MIDIGetSource($0)) }
    }

    public func connectInput(uniqueID: Int32?) {
        start(onSysEx: onSysExReceived)
        if connectedSource != 0 {
            MIDIPortDisconnectSource(inPort, connectedSource)
            connectedSource = 0
        }
        guard let uniqueID, let src = Self.findEndpoint(uniqueID: uniqueID, isDestination: false) else { return }
        if MIDIPortConnectSource(inPort, src, nil) == noErr {
            connectedSource = src
        }
    }

    public func sendBytes(_ bytes: [UInt8], dedupeKey: String? = nil, to destinationID: Int32?) {
        guard !bytes.isEmpty, let destID = destinationID, MIDIWriteGate.allows(Data(bytes), readOnly: isReadOnly) else { return }
        if let key = dedupeKey, lastSentValues[key] == bytes { return }
        if let key = dedupeKey { lastSentValues[key] = bytes }
        start(onSysEx: onSysExReceived)
        guard let endpoint = Self.findEndpoint(uniqueID: destID, isDestination: true) else { return }

        let bufferSize = max(256, bytes.count + 64)
        var packetBuffer = [UInt8](repeating: 0, count: bufferSize)
        packetBuffer.withUnsafeMutableBytes { rawBuf in
            guard let listPtr = rawBuf.baseAddress?.assumingMemoryBound(to: MIDIPacketList.self) else { return }
            let pkt = MIDIPacketListInit(listPtr)
            guard MIDIPacketListAdd(listPtr, bufferSize, pkt, 0, bytes.count, bytes) != nil else { return }
            MIDISend(outPort, endpoint, listPtr)
        }
    }

    /// A short message and when CoreMIDI shall send it.
    public struct Timed: Sendable {
        public var bytes: [UInt8]
        public var hostTime: UInt64
        public var destination: Int32

        public init(bytes: [UInt8], hostTime: UInt64, destination: Int32) {
            self.bytes = bytes
            self.hostTime = hostTime
            self.destination = destination
        }
    }

    /// Hands clock, transport and note messages to CoreMIDI to be sent at their host times.
    public func send(_ messages: [Timed]) {
        guard !isReadOnly else { return }
        start(onSysEx: onSysExReceived)
        var endpoints: [Int32: MIDIEndpointRef] = [:]
        for message in messages where (1 ... 3).contains(message.bytes.count) {
            guard let endpoint = endpoints[message.destination] ?? Self.findEndpoint(uniqueID: message.destination, isDestination: true) else { continue }
            endpoints[message.destination] = endpoint
            var list = MIDIPacketList()
            let packet = MIDIPacketListInit(&list)
            guard MIDIPacketListAdd(&list, MemoryLayout<MIDIPacketList>.size, packet, message.hostTime, message.bytes.count, message.bytes) != nil else { continue }
            MIDISend(outPort, endpoint, &list)
        }
    }

    /// Takes back what is still waiting for its time. This sends nothing.
    public func flush(_ destinationID: Int32) {
        guard let endpoint = Self.findEndpoint(uniqueID: destinationID, isDestination: true) else { return }
        MIDIFlushOutput(endpoint)
    }

    /// Whether the connected input sent a MIDI clock in the last `seconds`.
    public func hearsClock(within seconds: TimeInterval = 1) -> Bool {
        incoming.lastClock.map { ProcessInfo.processInfo.systemUptime - $0 < seconds } ?? false
    }

    /// Sends a SysEx frame via heap-pinned `MIDISysexSendRequest` and awaits hardware drain + pacing.
    public func sendSysEx(_ data: Data, to destinationID: Int32?, pacingMs: Int = 40) async -> Bool {
        guard !data.isEmpty, let destID = destinationID, MIDIWriteGate.allows(data, readOnly: isReadOnly) else { return false }
        start(onSysEx: onSysExReceived)
        guard let endpoint = Self.findEndpoint(uniqueID: destID, isDestination: true) else { return false }

        let activity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Analog Rytm SysEx Transfer")
        defer { ProcessInfo.processInfo.endActivity(activity) }

        let ok = await PinnedSysExSender.send(data: data, to: endpoint)
        if pacingMs > 0 {
            try? await Task.sleep(for: .milliseconds(pacingMs))
        }
        return ok
    }

    /// Sends a read request to a port and returns the first reply `accept` takes. Listens on a port of
    /// its own, so the input the app is connected to stays as it is.
    public func ask(_ request: Data, pair: MIDIPortPair, patience: Duration = .milliseconds(1500),
                    accept: @escaping @Sendable (Data) -> Bool) async -> Data? {
        guard MIDIWriteGate.isReadRequest(request) else { return nil }
        start(onSysEx: onSysExReceived)
        guard let source = Self.findEndpoint(uniqueID: pair.inputID, isDestination: false) else { return nil }
        let (replies, continuation) = AsyncStream.makeStream(of: Data.self)
        let incoming = IncomingSysEx()
        var port: MIDIPortRef = 0
        MIDIInputPortCreateWithProtocol(client, "PulsrackAsk" as CFString, ._1_0, &port) { eventListPtr, _ in
            for frame in incoming.feed(Self.words(from: eventListPtr)) where accept(frame) { continuation.yield(frame) }
        }
        defer { MIDIPortDispose(port) }
        guard MIDIPortConnectSource(port, source, nil) == noErr,
              await sendSysEx(request, to: pair.outputID, pacingMs: 0) else { return nil }
        let timeout = Task {
            try? await Task.sleep(for: patience)
            continuation.finish()
        }
        defer { timeout.cancel() }
        for await reply in replies { return reply }
        return nil
    }

    private func deliver(_ frame: Data) {
        onSysExReceived?(frame)
    }

    private nonisolated static func words(from eventListPtr: UnsafePointer<MIDIEventList>) -> [UInt32] {
        var collected: [UInt32] = []
        let pktOffset = MemoryLayout<MIDIEventList>.offset(of: \.packet) ?? 8 // grid: ok C struct byte offset
        var packetPtr = UnsafeRawPointer(eventListPtr).advanced(by: pktOffset).assumingMemoryBound(to: MIDIEventPacket.self)
        for _ in 0 ..< Int(eventListPtr.pointee.numPackets) {
            let wordCount = Int(packetPtr.pointee.wordCount)
            let wordsOffset = MemoryLayout<MIDIEventPacket>.offset(of: \.words) ?? 12 // grid: ok C struct byte offset
            let start = UnsafeRawPointer(packetPtr).advanced(by: wordsOffset).assumingMemoryBound(to: UInt32.self)
            collected += UnsafeBufferPointer(start: start, count: wordCount)
            packetPtr = UnsafePointer(MIDIEventPacketNext(packetPtr))
        }
        return collected
    }

    private nonisolated static func describe(_ ref: MIDIEndpointRef) -> MIDIEndpointDescriptor? {
        guard ref != 0 else { return nil }
        var uid: Int32 = 0
        MIDIObjectGetIntegerProperty(ref, kMIDIPropertyUniqueID, &uid)
        var cfName: Unmanaged<CFString>?
        MIDIObjectGetStringProperty(ref, kMIDIPropertyDisplayName, &cfName)
        let name = (cfName?.takeRetainedValue() as String?) ?? "MIDI Port \(uid)"
        let lower = name.lowercased()
        let isOB = lower.contains("overbridge")
        return MIDIEndpointDescriptor(id: uid, name: name, isOverbridgePort: isOB)
    }

    private nonisolated static func findEndpoint(uniqueID: Int32, isDestination: Bool) -> MIDIEndpointRef? {
        let count = isDestination ? MIDIGetNumberOfDestinations() : MIDIGetNumberOfSources()
        for i in 0 ..< count {
            let ref = isDestination ? MIDIGetDestination(i) : MIDIGetSource(i)
            var uid: Int32 = 0
            MIDIObjectGetIntegerProperty(ref, kMIDIPropertyUniqueID, &uid)
            if uid == uniqueID { return ref }
        }
        return nil
    }
}

/// The assembler behind a lock, for CoreMIDI's receive thread.
private final class IncomingSysEx: Sendable {
    private let assembler = Mutex(SysExAssembler())
    func feed(_ words: [UInt32]) -> [Data] { assembler.withLock { $0.feed(words: words) } }

    private let clock = Mutex<TimeInterval?>(nil)
    var lastClock: TimeInterval? { clock.withLock { $0 } }
    func noteClock(_ words: [UInt32]) {
        guard SysExAssembler.hasClock(words: words) else { return }
        let now = ProcessInfo.processInfo.systemUptime
        clock.withLock { $0 = now }
    }

    private let listeners = Mutex<[String: @Sendable (TimeInterval, [UInt8]) -> Void]>([:])
    func listen(_ key: String, _ handler: (@Sendable (TimeInterval, [UInt8]) -> Void)?) { listeners.withLock { $0[key] = handler } }
    func forwardChannelMessages(_ words: [UInt32]) {
        let handlers = listeners.withLock { Array($0.values) }
        guard !handlers.isEmpty else { return }
        let now = ProcessInfo.processInfo.systemUptime
        for bytes in SysExAssembler.channelMessages(words: words) {
            for handler in handlers { handler(now, bytes) }
        }
    }
}

/// Heap-retained box ensuring `MIDISysexSendRequest` and its payload bytes remain pinned until CoreMIDI calls `completionProc`.
private final class PinnedSysExSender: @unchecked Sendable {
    // Reason for @unchecked Sendable: CoreMIDI owns the request pointer exclusively between MIDISendSysex and completionProc, after which the continuation resumes once.
    private let buffer: UnsafeMutablePointer<UInt8>
    private let length: Int
    private var request: MIDISysexSendRequest
    private var continuation: CheckedContinuation<Bool, Never>?

    private init(data: Data, endpoint: MIDIEndpointRef) {
        self.length = data.count
        self.buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: data.count)
        data.copyBytes(to: buffer, count: data.count)
        self.request = MIDISysexSendRequest(
            destination: endpoint,
            data: UnsafePointer(buffer),
            bytesToSend: UInt32(data.count),
            complete: false,
            reserved: (0, 0, 0),
            completionProc: { reqPtr in
                guard let raw = reqPtr.pointee.completionRefCon else { return }
                let box = Unmanaged<PinnedSysExSender>.fromOpaque(raw).takeRetainedValue()
                box.finish()
            },
            completionRefCon: nil
        )
    }

    deinit {
        buffer.deallocate()
    }

    private func finish() {
        continuation?.resume(returning: true)
        continuation = nil
    }

    static func send(data: Data, to endpoint: MIDIEndpointRef) async -> Bool {
        await withCheckedContinuation { cont in
            let box = PinnedSysExSender(data: data, endpoint: endpoint)
            box.continuation = cont
            let retained = Unmanaged.passRetained(box)
            box.request.completionRefCon = retained.toOpaque()
            let status = MIDISendSysex(&box.request)
            if status != noErr {
                retained.release()
                box.continuation = nil
                cont.resume(returning: false)
            }
        }
    }
}
