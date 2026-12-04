import Foundation

/// One reusable sound: machine, the five sound pages and the velocity and aftertouch targets.
public struct PoolSound: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    /// The file or place it came from.
    public var origin: String
    /// Carries the sound. Level, mute and retrig belong to a Kit and are not used.
    public var track: RytmTrack
    /// The sound as the device stored it, if it came from one. Keeps what Pulsrack does not know.
    public var deviceRaw: [UInt8]?

    public init(id: UUID = UUID(), track: RytmTrack, origin: String, deviceRaw: [UInt8]? = nil) {
        self.id = id
        let name = track.sound.name.trimmingCharacters(in: .whitespaces)
        self.name = name.isEmpty ? track.machine.name : name
        self.origin = origin
        self.track = track
        self.deviceRaw = deviceRaw
    }

    public var machine: RytmMachine { track.machine }

    public func fits(_ role: RytmTrackRole) -> Bool { role.allowedMachines.contains(machine) }

    private static let pages: [RytmPageKind] = [.synth, .sample, .filter, .amp, .lfo]

    /// Two sounds with the same print sound the same.
    public var fingerprint: String {
        let values = Self.pages.flatMap { track.sound.page(for: $0)?.parameters.map(\.value) ?? [] }
        let mods = (track.velocityMods + track.aftertouchMods).flatMap { [$0.destinationCode, $0.amount] }
        return "\(name)|\(track.machineID)|\(values + mods)"
    }

    /// `target` playing this sound. Its level, retrig, mute and locked values stay.
    public func applied(to target: RytmTrack) -> RytmTrack {
        var out = target
        out.machineID = track.machineID
        out.sound.name = name
        for kind in Self.pages {
            guard let source = track.sound.page(for: kind), let before = target.sound.page(for: kind), !before.isLocked else { continue }
            var page = RytmPage(kind: kind, trackNumber: target.trackNumber, machine: machine)
            for i in page.parameters.indices {
                let short = page.parameters[i].shortName
                if let kept = before[short: short], kept.isLocked {
                    page.parameters[i] = kept
                } else if let value = source[short: short]?.value {
                    page.parameters[i].value = value
                }
            }
            out.sound.setPage(page)
        }
        out.velocityMods = track.velocityMods
        out.aftertouchMods = track.aftertouchMods
        return out
    }
}

/// Sound data as the device stores it (168 bytes up to OS 1.61, 162 from OS 1.70).
public struct RytmDeviceSound: Sendable, Equatable {
    public let raw: [UInt8]
    /// A sound is laid out exactly like a Kit's first track, so the Kit codec reads and writes it.
    private let carrier: RytmDeviceKit
    private static let start = 0x2E
    private static let magic: [UInt8] = [0xBE, 0xEF, 0xBA, 0xCE]

    public init?(raw: [UInt8]) {
        let kitSize: Int
        switch raw.count {
        case 168: kitSize = 2682
        case 162: kitSize = 2610
        default: return nil
        }
        guard Array(raw.prefix(4)) == Self.magic else { return nil }
        var kit = [UInt8](repeating: 0, count: kitSize)
        kit.replaceSubrange(Self.start..<(Self.start + raw.count), with: raw)
        guard let carrier = RytmDeviceKit(raw: kit) else { return nil }
        self.raw = raw
        self.carrier = carrier
    }

    /// Nil for the empty places of a pool, which have no name.
    public func poolSound(origin: String) -> PoolSound? {
        guard raw[12] != 0 else { return nil }
        return PoolSound(track: carrier.kit().tracks[0], origin: origin, deviceRaw: raw)
    }

    /// This data with `sound` written over it.
    public func writing(_ sound: PoolSound) -> RytmDeviceSound {
        var kit = carrier.kit()
        kit.tracks[0] = sound.applied(to: kit.tracks[0])
        let out = carrier.writing(kit).raw
        return RytmDeviceSound(raw: Array(out[Self.start..<(Self.start + raw.count)])) ?? self
    }
}

/// Reads sounds out of Elektron's files: `.arsnd` presets and `.syx` dumps, sound pools included.
public enum SoundFiles {
    public static let extensions = ["arsnd", "syx"]

    public static func sounds(in data: Data, origin: String) -> [PoolSound] {
        if data.starts(with: [0x50, 0x4B]) {
            let entries = (try? SimpleZipReader.extractEntries(from: data)) ?? []
            return entries.compactMap { unpack($0.data).flatMap { RytmDeviceSound(raw: $0)?.poolSound(origin: origin) } }
        }
        return ProjectOrganizer.splitSysExFrames(data).compactMap { frame in
            guard let dump = ElektronSysEx.parse(frame), dump.object == .sound else { return nil }
            return RytmDeviceSound(raw: dump.raw)?.poolSound(origin: origin)
        }
    }

    /// Stored-sound dumps numbered from pool slot 1, for sending with a SysEx tool.
    public static func sysEx(_ sounds: [PoolSound]) -> Data {
        sounds.prefix(128).enumerated().reduce(into: Data()) { out, item in
            guard let raw = item.element.deviceRaw, let device = RytmDeviceSound(raw: raw) else { return }
            out.append(ElektronSysEx.encode(.init(object: .sound, isWorking: false, number: UInt8(item.offset),
                                                  raw: device.writing(item.element).raw)))
        }
    }

    /// The sound inside a preset's packed payload: an LZ4 block behind an Elektron header.
    static func unpack(_ payload: Data) -> [UInt8]? {
        let bytes = [UInt8](payload)
        guard bytes.starts(with: [0xAC, 0x11, 0xD3, 0x03]), bytes.count < 4096 else { return nil }
        for at in 4..<max(4, min(bytes.count - 7, 64)) where bytes[at] == 0xAC && bytes[at + 1] == 0x01 && bytes[at + 2] == 0x0C {
            let length = bytes[(at + 3)..<(at + 7)].reduce(0) { $0 << 8 | Int($1) }
            guard length > 0, length <= bytes.count - at - 7,
                  let out = lz4(Array(bytes[(at + 7)..<(at + 7 + length)]), limit: 1024) else { continue }
            for size in [168, 162] where out.count >= size && Array(out[(size - 4)..<size]) == [0xBA, 0xCE, 0xF0, 0x0C] {
                return Array(out.prefix(size))
            }
        }
        return nil
    }

    private static func lz4(_ source: [UInt8], limit: Int) -> [UInt8]? {
        var out: [UInt8] = []
        var i = 0
        func length(_ start: Int) -> Int? {
            var n = start
            guard start == 15 else { return n }
            while i < source.count {
                let byte = Int(source[i])
                i += 1
                n += byte
                if byte != 255 { return n }
            }
            return nil
        }
        while i < source.count {
            let token = Int(source[i])
            i += 1
            guard let literals = length(token >> 4), literals <= source.count - i, out.count + literals <= limit else { return nil }
            out += source[i..<(i + literals)]
            i += literals
            if i == source.count { return out }
            guard i + 2 <= source.count else { return nil }
            let offset = Int(source[i]) | Int(source[i + 1]) << 8
            i += 2
            guard let extra = length(token & 15), offset > 0, offset <= out.count, out.count + extra + 4 <= limit else { return nil }
            for _ in 0..<(extra + 4) { out.append(out[out.count - offset]) }
        }
        return out
    }
}
