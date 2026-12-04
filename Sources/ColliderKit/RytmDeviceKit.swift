import Foundation

/// Kit data as the device stores it: reads it into `RytmKit`, and writes a
/// changed `RytmKit` back over it. Only values that differ from what the data
/// already says are written, so everything Collider does not know stays.
/// Offsets from libanalogrytm (MIT).
public struct RytmDeviceKit: Sendable, Equatable {
    public let raw: [UInt8]
    private let soundSize: Int

    /// Nil for a size whose layout is not known (OS 1.50...1.61 and 1.70 are).
    public init?(raw: [UInt8]) {
        switch raw.count {
        case 2682: soundSize = 168
        case 2610: soundSize = 162
        default: return nil
        }
        self.raw = raw
    }

    /// The sound a track of this Kit plays, laid out like a sound dump.
    public func soundRaw(track: Int) -> [UInt8]? {
        guard (0..<12).contains(track) else { return nil }
        return Array(raw[sound(track)..<(sound(track) + soundSize)])
    }

    public var formatName: String { soundSize == 168 ? "OS 1.50–1.61" : "OS 1.70" }

    private static let firstSound = 0x2E
    private func sound(_ track: Int) -> Int { Self.firstSound + track * soundSize }
    /// Everything after the twelve sounds moves with their size. Offsets below are the OS 1.70 ones.
    private func tail(_ offset: Int) -> Int { offset + 12 * (soundSize - 162) }

    private static var soundOffsets: [(WritableKeyPath<RytmSound, RytmPage>, [String: Int])] { [
        (\.samplePage, ["TUN": 0x2C, "FIN": 0x2E, "SMP": 0x30, "BR": 0x32, "STA": 0x34, "END": 0x36, "LOP": 0x38, "LEV": 0x3A]),
        (\.filterPage, ["ATK": 0x3C, "SUS": 0x3E, "DEC": 0x40, "REL": 0x42, "FRQ": 0x44, "RES": 0x46, "TYP": 0x48, "ENV": 0x4A]),
        (\.ampPage, ["ATK": 0x4C, "HLD": 0x4E, "DEC": 0x50, "OVR": 0x52, "DEL": 0x54, "REV": 0x56, "PAN": 0x58, "VOL": 0x5A]),
        (\.lfoPage, ["SPD": 0x5E, "MUL": 0x60, "FAD": 0x62, "DST": 0x64, "WAV": 0x66, "SPH": 0x68, "MOD": 0x6A, "DEP": 0x6C]),
    ] }

    private static var fxOffsets: [(WritableKeyPath<RytmMasterFX, RytmPage>, [String: Int])] { [
        (\.delayPage, ["TIM": 0x7CA, "X": 0x7CC, "WID": 0x7CE, "FDB": 0x7D0, "HPF": 0x7D2, "LPF": 0x7D4, "REV": 0x7D6, "VOL": 0x7D8]),
        (\.reverbPage, ["PRE": 0x7DE, "DEC": 0x7E0, "FRQ": 0x7E2, "GAI": 0x7E4, "HPF": 0x7E6, "LPF": 0x7E8, "VOL": 0x7EA]),
        (\.distortionPage, ["REV": 0x7EC, "AMT": 0x7EE, "SYM": 0x7F0]),
        (\.compressorPage, ["THR": 0x7F4, "ATK": 0x7F6, "REL": 0x7F8, "RAT": 0x7FA, "SEQ": 0x7FC, "MUP": 0x7FE, "MIX": 0x800, "VOL": 0x802]),
        (\.lfoPage, ["SPD": 0x804, "MUL": 0x806, "FAD": 0x808, "DST": 0x80A, "WAV": 0x80C, "SPH": 0x80E, "MOD": 0x810, "DEP": 0x812]),
    ] }

    private static let machineByte = 0x7C
    private static let velocityMods = 0x8E
    private static let aftertouchMods = 0x96
    private static let performanceTable = 0x842
    private static let sceneTable = 0x917
    private static let currentScene = 0x9D8
    private static let retrigAlwaysOn = 0x9DD
    private static let retrigs = 0x9DF

    // MARK: Reading

    public func kit() -> RytmKit {
        var kit = RytmKit(name: text(at: 4) ?? "Kit")
        for t in 0..<12 {
            let base = sound(t)
            var track = kit.tracks[t]
            track.level = Int(raw[0x14 + t * 2])
            if let machine = RytmMachine(rawValue: Int(raw[base + Self.machineByte])) {
                // Taken as it is, even where this track would not offer it.
                track.machineID = machine.rawValue
                track.sound.synthPage = RytmPage(kind: .synth, trackNumber: t + 1, machine: machine)
                track.sound.name = text(at: base + 12) ?? "\(track.name) \(machine.shortCode)"
            }
            for (i, spec) in track.machine.synthParameters.enumerated() {
                guard let slot = spec.slot else { continue }
                read(&track.sound.synthPage.parameters[i], at: base + 0x1C + slot * 2)
            }
            for (page, offsets) in Self.soundOffsets {
                for i in track.sound[keyPath: page].parameters.indices {
                    guard let offset = offsets[track.sound[keyPath: page].parameters[i].shortName] else { continue }
                    read(&track.sound[keyPath: page].parameters[i], at: base + offset)
                }
            }
            track.velocityMods = mods(at: base + Self.velocityMods)
            track.aftertouchMods = mods(at: base + Self.aftertouchMods)
            let retrig = tail(Self.retrigs) + t * 4
            let alwaysOn = Int(raw[tail(Self.retrigAlwaysOn)]) << 8 | Int(raw[tail(Self.retrigAlwaysOn) + 1])
            track.retrig = RytmRetrig(rate: Int(raw[retrig]), length: Int(raw[retrig + 1]),
                                      velocityCurve: Int(Int8(bitPattern: raw[retrig + 2])), alwaysOn: alwaysOn & (1 << t) != 0)
            kit.tracks[t] = track
        }
        kit.mfx.level = Int(raw[0x14 + 24])
        for (page, offsets) in Self.fxOffsets {
            for i in kit.mfx[keyPath: page].parameters.indices {
                guard let offset = offsets[kit.mfx[keyPath: page].parameters[i].shortName] else { continue }
                read(&kit.mfx[keyPath: page].parameters[i], at: tail(offset))
            }
        }
        for (pad, entries) in macros(.performances).enumerated() { kit.performances[pad].entries = entries }
        for (pad, entries) in macros(.scenes).enumerated() { kit.scenes[pad].entries = entries }
        let scene = Int(raw[tail(Self.currentScene)])
        kit.activeSceneIndex = scene < 12 ? scene : nil
        return kit
    }

    private func read(_ parameter: inout RytmParameter, at offset: Int) {
        if parameter.shortName == "DEP", parameter.minValue == -128 {
            let word = Int(raw[offset]) << 8 | Int(raw[offset + 1])
            parameter.setClamped((word - 0x4000) / 128)
        } else {
            parameter.value = parameter.shown(fromRaw: Int(raw[offset]))
        }
    }

    private func mods(at offset: Int) -> [RytmModSlot] {
        (0..<4).map { i in
            RytmModSlot(id: i, destinationCode: Int(raw[offset + i * 2 + 1]), amount: Int(Int8(bitPattern: raw[offset + i * 2])))
        }
    }

    /// 48 entries of four bytes: value, track, destination, pad.
    private func macros(_ side: MacroSide) -> [[RytmMacroEntry]] {
        let start = tail(side == .scenes ? Self.sceneTable : Self.performanceTable)
        var pads: [[RytmMacroEntry]] = Array(repeating: [], count: 12)
        for i in 0..<MacroTools.maxEntries {
            let at = start + i * 4
            let track = Int(raw[at + 1]), destination = Int(raw[at + 2]), pad = Int(raw[at + 3])
            guard track <= 12, destination != 0xFF, pad < 12 else { continue }
            let value = side == .scenes ? Int(raw[at]) : Int(Int8(bitPattern: raw[at]))
            pads[pad].append(RytmMacroEntry(trackIndex: track, destinationCode: destination, value: value))
        }
        return pads
    }

    private func text(at offset: Int) -> String? {
        let bytes = raw[offset..<(offset + 15)].prefix { $0 != 0 }.filter { (0x20..<0x7F).contains($0) }
        let text = String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : text
    }

    // MARK: Writing

    /// This data with `kit` written over it.
    public func writing(_ kit: RytmKit) -> RytmDeviceKit {
        let old = self.kit()
        var out = raw
        if kit.name != old.name { write(kit.name, at: 4, into: &out) }
        for t in 0..<12 where kit.tracks.indices.contains(t) {
            let base = sound(t)
            let track = kit.tracks[t], before = old.tracks[t]
            if track.level != before.level { out[0x14 + t * 2] = byte(track.level) }
            if track.sound.name != before.sound.name { write(track.sound.name, at: base + 12, into: &out) }
            let newMachine = track.machineID != before.machineID
            if newMachine { out[base + Self.machineByte] = byte(track.machineID) }
            for spec in track.machine.synthParameters {
                guard let slot = spec.slot, let parameter = track.sound.synthPage[short: spec.shortName],
                      newMachine || parameter.value != before.sound.synthPage[short: spec.shortName]?.value else { continue }
                write(parameter, at: base + 0x1C + slot * 2, into: &out)
            }
            for (page, offsets) in Self.soundOffsets {
                for parameter in track.sound[keyPath: page].parameters {
                    guard let offset = offsets[parameter.shortName],
                          parameter.value != before.sound[keyPath: page][short: parameter.shortName]?.value else { continue }
                    write(parameter, at: base + offset, into: &out)
                }
            }
            write(track.velocityMods, over: before.velocityMods, at: base + Self.velocityMods, into: &out)
            write(track.aftertouchMods, over: before.aftertouchMods, at: base + Self.aftertouchMods, into: &out)
            let retrig = tail(Self.retrigs) + t * 4
            if track.retrig.rate != before.retrig.rate { out[retrig] = byte(track.retrig.rate) }
            if track.retrig.length != before.retrig.length { out[retrig + 1] = byte(track.retrig.length) }
            if track.retrig.velocityCurve != before.retrig.velocityCurve { out[retrig + 2] = signed(track.retrig.velocityCurve) }
            if track.retrig.alwaysOn != before.retrig.alwaysOn {
                let at = tail(Self.retrigAlwaysOn) + (t < 8 ? 1 : 0)
                if track.retrig.alwaysOn { out[at] |= 1 << (t % 8) } else { out[at] &= ~(1 << (t % 8)) }
            }
        }
        if kit.mfx.level != old.mfx.level { out[0x14 + 24] = byte(kit.mfx.level) }
        for (page, offsets) in Self.fxOffsets {
            for parameter in kit.mfx[keyPath: page].parameters {
                guard let offset = offsets[parameter.shortName],
                      parameter.value != old.mfx[keyPath: page][short: parameter.shortName]?.value else { continue }
                write(parameter, at: tail(offset), into: &out)
            }
        }
        write(.performances, kit.performances.map(\.entries), over: old.performances.map(\.entries), into: &out)
        write(.scenes, kit.scenes.map(\.entries), over: old.scenes.map(\.entries), into: &out)
        if kit.activeSceneIndex != old.activeSceneIndex { out[tail(Self.currentScene)] = byte(kit.activeSceneIndex ?? 0xFF) }
        return RytmDeviceKit(raw: out) ?? self
    }

    private func byte(_ value: Int) -> UInt8 { UInt8(truncatingIfNeeded: value) }
    private func signed(_ value: Int) -> UInt8 { UInt8(bitPattern: Int8(clamping: value)) }

    private func write(_ parameter: RytmParameter, at offset: Int, into out: inout [UInt8]) {
        if parameter.shortName == "DEP", parameter.minValue == -128 {
            let word = RytmParameter.clamp(parameter.value * 128 + 0x4000, min: 0, max: 0x7FFF)
            out[offset] = byte(word >> 8)
            out[offset + 1] = byte(word)
        } else {
            out[offset] = byte(parameter.raw(fromShown: parameter.value))
            // The second byte is a fine value some parameters use; a new coarse value starts it at zero.
            out[offset + 1] = 0
        }
    }

    private func write(_ mods: [RytmModSlot], over old: [RytmModSlot], at offset: Int, into out: inout [UInt8]) {
        for (i, mod) in mods.prefix(4).enumerated() where old.indices.contains(i) {
            if mod.amount != old[i].amount { out[offset + i * 2] = signed(mod.amount) }
            if mod.destinationCode != old[i].destinationCode { out[offset + i * 2 + 1] = byte(mod.destinationCode) }
        }
    }

    private func write(_ side: MacroSide, _ pads: [[RytmMacroEntry]], over old: [[RytmMacroEntry]], into out: inout [UInt8]) {
        func rows(_ pads: [[RytmMacroEntry]]) -> [[UInt8]] {
            pads.prefix(12).enumerated().flatMap { pad, entries in
                entries.filter { (0...12).contains($0.trackIndex) && (0..<0xFF).contains($0.destinationCode) }.map {
                    [side == .scenes ? byte(min(max($0.value, 0), 127)) : signed($0.value),
                     byte($0.trackIndex), byte($0.destinationCode), byte(pad)]
                }
            }
        }
        let wanted = rows(pads)
        guard wanted != rows(old) else { return }
        let start = tail(side == .scenes ? Self.sceneTable : Self.performanceTable)
        let empty: [UInt8] = side == .scenes ? [0xFF, 0xFF, 0x00, 0xFF] : [0xFF, 0xFF, 0x00, 0x00]
        for i in 0..<MacroTools.maxEntries {
            out.replaceSubrange((start + i * 4)..<(start + i * 4 + 4), with: i < wanted.count ? wanted[i] : empty)
        }
    }

    private func write(_ text: String, at offset: Int, into out: inout [UInt8]) {
        let ascii = Array(text.utf8.filter { (0x20..<0x7F).contains($0) }.prefix(15))
        out.replaceSubrange(offset..<(offset + 15), with: ascii + Array(repeating: 0, count: 15 - ascii.count))
    }
}
