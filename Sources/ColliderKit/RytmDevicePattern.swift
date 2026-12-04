import Foundation

/// Pattern data as the device stores it. Reads and writes like `RytmDeviceKit`:
/// only what differs is written. Layout from libanalogrytm (MIT).
public struct RytmDevicePattern: Sendable, Equatable {
    public let raw: [UInt8]
    private let layout: Layout

    private struct Layout: Sendable, Equatable {
        /// OS 1.70 packs the 64 trig flags into 14 bits each; before, 16.
        let trigBits: Int
        let trackSize: Int
        let name: String
        var notes: Int { trigBits * 8 }
        var plocks: Int { 4 + 13 * trackSize }
        var globals: Int { plocks + 72 * 66 }
        /// The master length grew to two bytes with OS 1.70.
        var longMaster: Bool { trigBits == 14 }
    }

    public init?(raw: [UInt8]) {
        switch raw.count {
        case 13205: layout = Layout(trigBits: 16, trackSize: 649, name: "OS 1.50–1.61")
        case 13101: layout = Layout(trigBits: 14, trackSize: 641, name: "OS 1.70")
        default: return nil
        }
        self.raw = raw
    }

    public var formatName: String { layout.name }
    /// 0...127, the kit the pattern plays; nil when it was not saved.
    public var kitNumber: Int? {
        let value = Int(raw[layout.globals + 4])
        return value < 128 ? value : nil
    }

    private enum Flag { static let enabled = 0x01, retrig = 0x02, accent = 0x08 }
    private static let noCondition = 127
    private static let unset: UInt8 = 0xFF
    private static let fxTrack = 12

    private func start(_ track: Int) -> Int { 4 + track * layout.trackSize }
    /// A value block behind the trig flags: 0 notes, 1 velocities, 2 lengths,
    /// 3 microtiming, 4 retrig length, 5 retrig rate, 6 retrig velocity.
    private func block(_ track: Int, _ index: Int, _ step: Int) -> Int { start(track) + layout.notes + index * 64 + step }
    /// The settings behind the seven blocks.
    private func setting(_ track: Int, _ offset: Int) -> Int { start(track) + layout.notes + 7 * 64 + offset }

    private static let defaultNote = 0, defaultVelocity = 1, defaultLength = 2, defaultFlags = 3, stepCount = 5, speed = 71

    private static func speed(code: Int) -> TrackSpeed? {
        TrackSpeed.deviceOrder.indices.contains(code) ? TrackSpeed.deviceOrder[code] : nil
    }

    private func flags(_ track: Int, _ step: Int, _ data: [UInt8]) -> Int {
        let bits = layout.trigBits, first = step * bits
        var value = 0
        for bit in first..<(first + bits) {
            value = value << 1 | Int(data[start(track) + bit / 8] >> (7 - bit % 8)) & 1
        }
        return value
    }

    private func setFlags(_ value: Int, _ track: Int, _ step: Int, _ data: inout [UInt8]) {
        let bits = layout.trigBits, first = step * bits
        for i in 0..<bits {
            let bit = first + i, at = start(track) + bit / 8
            let mask: UInt8 = 1 << (7 - bit % 8)
            if value >> (bits - 1 - i) & 1 != 0 { data[at] |= mask } else { data[at] &= ~mask }
        }
    }

    /// The condition is spread over the spare high bits of four blocks.
    private func condition(_ track: Int, _ step: Int) -> Int {
        let note = Int(raw[block(track, 0, step)]), micro = Int(raw[block(track, 3, step)])
        let length = Int(raw[block(track, 4, step)]), rate = Int(raw[block(track, 5, step)])
        return (note & 0x80) >> 1 | (micro & 0xC0) >> 2 | (length & 0x80) >> 4 | (rate & 0xE0) >> 5
    }

    private func setCondition(_ value: Int, _ track: Int, _ step: Int, _ data: inout [UInt8]) {
        func put(_ index: Int, keep: UInt8, _ bits: Int) {
            let at = block(track, index, step)
            data[at] = data[at] & keep | UInt8(truncatingIfNeeded: bits)
        }
        put(0, keep: 0x7F, (value & 0x40) << 1)
        put(3, keep: 0x3F, (value & 0x30) << 2)
        put(4, keep: 0x7F, (value & 0x08) << 4)
        put(5, keep: 0x1F, (value & 0x07) << 5)
    }

    private var isAdvanced: Bool { raw[layout.globals + 6] != 0 }

    private var masterLength: Int {
        let at = layout.globals
        return layout.longMaster ? Int(raw[at]) << 8 | Int(raw[at + 1]) : Int(raw[at + 1])
    }

    // MARK: Reading

    public func pattern(name: String = "Rytm Pattern") -> RytmPattern {
        let g = layout.globals
        let bpm = Double(Int(raw[g + 9]) << 8 | Int(raw[g + 10])) / 120
        var pattern = RytmPattern(name: name, bpm: bpm)
        pattern.swing = 50 + min(Int(raw[g + 5]), 30)
        pattern.quantize = Int(raw[g + 8])
        let locks = parameterLocks()
        for t in 0..<12 {
            var track = pattern.tracks[t]
            track.length = RytmParameter.clamp(isAdvanced ? Int(raw[setting(t, Self.stepCount)]) : masterLength, min: 1, max: 64)
            track.speed = Self.speed(code: Int(raw[setting(t, Self.speed)] & 0x07))
            for s in 0..<64 { track.steps[s] = step(t, s, locks: locks[t]?[s] ?? []) }
            pattern.tracks[t] = track
        }
        pattern.masterLength = RytmParameter.clamp(isAdvanced ? masterLength : pattern.tracks[0].length, min: 1, max: 64)
        pattern.mfxSteps = (0..<64).map { flags(Self.fxTrack, $0, raw) & Flag.enabled != 0 }
        return pattern
    }

    private func step(_ t: Int, _ s: Int, locks: [RytmStepPLock]) -> RytmStepTrig {
        let f = flags(t, s, raw)
        let defaultNote = Int(raw[setting(t, Self.defaultNote)])
        let note = Int(raw[block(t, 0, s)] & 0x7F)
        let velocity = raw[block(t, 1, s)], length = raw[block(t, 2, s)]
        let micro = Int(raw[block(t, 3, s)] & 0x3F)
        return RytmStepTrig(
            stepIndex: s,
            isEnabled: f & Flag.enabled != 0,
            isAccent: f & Flag.accent != 0,
            noteOffset: note == 0x7F ? 0 : note - defaultNote,
            velocity: Int(velocity == Self.unset ? raw[setting(t, Self.defaultVelocity)] : velocity),
            length: Int(length == Self.unset ? raw[setting(t, Self.defaultLength)] : length),
            microtiming: micro >= 32 ? micro - 64 : micro,
            retrigEnabled: f & Flag.retrig != 0,
            retrigRate: Int(raw[block(t, 5, s)] & 0x1F),
            condition: TrigCondition(deviceCode: condition(t, s)),
            pLocks: locks)
    }

    /// Track to step to the locks on it, from the 72 shared lock lanes.
    private func parameterLocks() -> [Int: [Int: [RytmStepPLock]]] {
        var out: [Int: [Int: [RytmStepPLock]]] = [:]
        for lane in 0..<72 {
            let at = layout.plocks + lane * 66
            let type = Int(raw[at]), track = Int(raw[at + 1])
            guard type != 0xFF, track < 12 else { continue }
            for s in 0..<64 where raw[at + 2 + s] != Self.unset {
                out[track, default: [:]][s, default: []].append(RytmStepPLock(destinationCode: type, value: Int(raw[at + 2 + s])))
            }
        }
        return out
    }

    // MARK: Writing

    public enum Refusal: Error, Equatable {
        /// The device has 72 lanes for P-locks, one per track and parameter.
        case tooManyLocks(needed: Int)
    }

    /// This data with `pattern` written over it.
    public func writing(_ pattern: RytmPattern) throws(Refusal) -> RytmDevicePattern {
        let old = self.pattern(name: pattern.name)
        var out = raw
        let g = layout.globals
        if pattern.bpm != old.bpm {
            let value = Int((pattern.bpm * 120).rounded())
            out[g + 9] = UInt8(truncatingIfNeeded: value >> 8)
            out[g + 10] = UInt8(truncatingIfNeeded: value)
        }
        if pattern.swing != old.swing { out[g + 5] = UInt8(RytmParameter.clamp(pattern.swing - 50, min: 0, max: 30)) }
        if let quantize = pattern.quantize, quantize != old.quantize { out[g + 8] = UInt8(RytmParameter.clamp(quantize, min: 0, max: 127)) }

        if pattern.masterLength != old.masterLength || pattern.tracks.map(\.length) != old.tracks.map(\.length) {
            let uniform = pattern.tracks.allSatisfy { $0.length == pattern.masterLength }
            if !uniform { out[g + 6] = 1 }
            if layout.longMaster { out[g] = 0 }
            out[g + 1] = UInt8(RytmParameter.clamp(pattern.masterLength, min: 1, max: 64))
            for t in 0..<12 { out[setting(t, Self.stepCount)] = UInt8(RytmParameter.clamp(pattern.tracks[t].length, min: 1, max: 64)) }
            out[setting(Self.fxTrack, Self.stepCount)] = out[g + 1]
        }

        for t in 0..<12 where pattern.tracks.indices.contains(t) {
            let track = pattern.tracks[t], before = old.tracks[t]
            if let speed = track.speed, speed != before.speed, let code = TrackSpeed.deviceOrder.firstIndex(of: speed) {
                out[setting(t, Self.speed)] = out[setting(t, Self.speed)] & 0xF8 | UInt8(code)
            }
            for s in 0..<64 where track.steps[s] != before.steps[s] {
                write(track.steps[s], over: before.steps[s], t, s, into: &out)
            }
        }

        if let mfx = pattern.mfxSteps {
            for s in 0..<64 where s < mfx.count && mfx[s] != old.mfxSteps?[s] {
                setEnabled(mfx[s], Self.fxTrack, s, &out)
            }
        }

        try writeLocks(pattern, over: old, into: &out)
        return RytmDevicePattern(raw: out) ?? self
    }

    private func setEnabled(_ on: Bool, _ t: Int, _ s: Int, _ out: inout [UInt8]) {
        var f = flags(t, s, out)
        if on {
            // A new trig starts with the track's usual synth, sample, envelope and LFO switches.
            if f & Flag.enabled == 0 {
                f |= Int(raw[setting(t, Self.defaultFlags)]) << 8 | Int(raw[setting(t, Self.defaultFlags) + 1])
            }
            f |= Flag.enabled
        } else {
            f &= ~Flag.enabled
        }
        setFlags(f, t, s, &out)
    }

    private func write(_ step: RytmStepTrig, over old: RytmStepTrig, _ t: Int, _ s: Int, into out: inout [UInt8]) {
        if step.isEnabled != old.isEnabled { setEnabled(step.isEnabled, t, s, &out) }
        if step.isAccent != old.isAccent || step.retrigEnabled != old.retrigEnabled {
            var f = flags(t, s, out) & ~(Flag.accent | Flag.retrig)
            if step.isAccent { f |= Flag.accent }
            if step.retrigEnabled { f |= Flag.retrig }
            setFlags(f, t, s, &out)
        }
        if step.noteOffset != old.noteOffset {
            let note = step.noteOffset == 0 ? 0x7F : RytmParameter.clamp(Int(raw[setting(t, Self.defaultNote)]) + step.noteOffset, min: 0, max: 126)
            out[block(t, 0, s)] = out[block(t, 0, s)] & 0x80 | UInt8(note)
        }
        if step.velocity != old.velocity { out[block(t, 1, s)] = UInt8(RytmParameter.clamp(step.velocity, min: 0, max: 127)) }
        if step.length != old.length { out[block(t, 2, s)] = UInt8(RytmParameter.clamp(step.length, min: 0, max: 127)) }
        if step.microtiming != old.microtiming {
            out[block(t, 3, s)] = out[block(t, 3, s)] & 0xC0 | UInt8(truncatingIfNeeded: step.microtiming) & 0x3F
        }
        if step.retrigRate != old.retrigRate { out[block(t, 5, s)] = out[block(t, 5, s)] & 0xE0 | UInt8(step.retrigRate & 0x1F) }
        if step.condition != old.condition { setCondition(step.condition.deviceCode, t, s, &out) }
    }

    private struct Lane: Hashable { let track: Int, type: Int }

    private func writeLocks(_ pattern: RytmPattern, over old: RytmPattern, into out: inout [UInt8]) throws(Refusal) {
        func lanes(_ pattern: RytmPattern) -> [Lane: [Int: Int]] {
            var out: [Lane: [Int: Int]] = [:]
            for (t, track) in pattern.tracks.prefix(12).enumerated() {
                for (s, step) in track.steps.enumerated() {
                    for lock in step.pLocks where (0..<0xFF).contains(lock.destinationCode) {
                        out[Lane(track: t, type: lock.destinationCode), default: [:]][s] = RytmParameter.clamp(lock.value, min: 0, max: 127)
                    }
                }
            }
            return out
        }
        let wanted = lanes(pattern), before = lanes(old)
        guard wanted != before else { return }
        var free: [Int] = []
        var placed: [Lane: Int] = [:]
        for lane in 0..<72 {
            let at = layout.plocks + lane * 66
            if raw[at] == 0xFF { free.append(at); continue }
            // The effects track keeps its lanes: Collider does not edit them.
            guard raw[at + 1] < 12 else { continue }
            let key = Lane(track: Int(raw[at + 1]), type: Int(raw[at]))
            if wanted[key] != nil, placed[key] == nil {
                placed[key] = at
            } else {
                out.replaceSubrange(at..<(at + 66), with: [0xFF, 0xFF] + Array(repeating: 0, count: 64))
                free.append(at)
            }
        }
        let missing = wanted.keys.filter { placed[$0] == nil }.sorted { ($0.track, $0.type) < ($1.track, $1.type) }
        guard missing.count <= free.count else { throw .tooManyLocks(needed: placed.count + missing.count) }
        for (key, at) in zip(missing, free.sorted()) { placed[key] = at }
        for (key, at) in placed {
            guard let steps = wanted[key], steps != before[key] else { continue }
            out[at] = UInt8(key.type)
            out[at + 1] = UInt8(key.track)
            for s in 0..<64 { out[at + 2 + s] = steps[s].map { UInt8($0) } ?? Self.unset }
        }
    }
}
