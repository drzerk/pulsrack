import Foundation

/// What differs between two states of a Kit or Pattern, in words.
public struct Change: Sendable, Equatable, Identifiable {
    /// 1...12 for a drum track, 13 for the effects, 0 for the whole.
    public var track: Int
    public var area: String
    public var name: String
    public var before: String
    public var after: String
    public var id: String { "\(track)|\(area)|\(name)" }
}

public enum KitDiff {
    private static let soundPages: [RytmPageKind] = [.trig, .synth, .sample, .filter, .amp, .lfo]

    public static func changes(from old: RytmKit, to new: RytmKit) -> [Change] {
        var out: [Change] = []
        func add(_ track: Int, _ area: String, _ name: String, _ before: String, _ after: String) {
            if before != after { out.append(Change(track: track, area: area, name: name, before: before, after: after)) }
        }
        add(0, "Kit", "Name", old.name, new.name)
        func compare(_ track: Int, _ before: RytmPage?, _ after: RytmPage?, machines: (RytmMachine?, RytmMachine?)) {
            guard let before, let after else { return }
            for parameter in after.parameters {
                guard let was = before[short: parameter.shortName] else { continue }
                if was.value != parameter.value {
                    add(track, after.kind.title, parameter.shortName,
                        was.displayValue(machine: machines.0), parameter.displayValue(machine: machines.1))
                }
            }
        }
        for (a, b) in zip(old.tracks, new.tracks) {
            let track = b.trackNumber
            add(track, "Sound", "Machine", a.machine.name, b.machine.name)
            add(track, "Sound", "Name", a.sound.name, b.sound.name)
            add(track, "Track", "Level", "\(a.level)", "\(b.level)")
            // Another machine has other synth knobs; the machine line says it.
            for kind in soundPages where !(kind == .synth && a.machineID != b.machineID) {
                compare(track, a.sound.page(for: kind), b.sound.page(for: kind), machines: (a.machine, b.machine))
            }
            if a.retrig != b.retrig { add(track, "Track", "Retrig", "before", "changed") }
            if a.velocityMods.map({ [$0.destinationCode, $0.amount] }) != b.velocityMods.map({ [$0.destinationCode, $0.amount] }) {
                add(track, "Mod", "Velocity", "before", "changed")
            }
            if a.aftertouchMods.map({ [$0.destinationCode, $0.amount] }) != b.aftertouchMods.map({ [$0.destinationCode, $0.amount] }) {
                add(track, "Mod", "Aftertouch", "before", "changed")
            }
        }
        add(13, "Effects", "Level", "\(old.mfx.level)", "\(new.mfx.level)")
        for kind in RytmPageKind.allCases {
            compare(13, old.mfx.page(for: kind), new.mfx.page(for: kind), machines: (nil, nil))
        }
        func macros(_ entries: [[RytmMacroEntry]]) -> [[[Int]]] { entries.map { $0.map { [$0.trackIndex, $0.destinationCode, $0.value] } } }
        for (index, pair) in zip(macros(old.scenes.map(\.entries)), macros(new.scenes.map(\.entries))).enumerated() where pair.0 != pair.1 {
            add(0, "Scenes", "Scene \(index + 1)", "\(pair.0.count) values", "\(pair.1.count) values, changed")
        }
        for (index, pair) in zip(macros(old.performances.map(\.entries)), macros(new.performances.map(\.entries))).enumerated() where pair.0 != pair.1 {
            add(0, "Performances", "Perf \(index + 1)", "\(pair.0.count) values", "\(pair.1.count) values, changed")
        }
        return out
    }

    public static func changes(from old: RytmPattern, to new: RytmPattern) -> [Change] {
        var out: [Change] = []
        if old.name != new.name { out.append(Change(track: 0, area: "Pattern", name: "Name", before: old.name, after: new.name)) }
        if old.bpm != new.bpm { out.append(Change(track: 0, area: "Pattern", name: "Tempo", before: "\(old.bpm)", after: "\(new.bpm)")) }
        for (a, b) in zip(old.tracks, new.tracks) where a != b {
            func trigs(_ track: RytmTrackSequence) -> Int { track.steps.prefix(track.length).filter(\.isEnabled).count }
            out.append(Change(track: b.trackNumber, area: "Steps", name: "Track \(b.trackNumber)",
                              before: "\(trigs(a)) trigs / \(a.length)", after: "\(trigs(b)) trigs / \(b.length)"))
        }
        return out
    }

    /// `target` with one drum track, or the effects (13), taken from `source`.
    public static func restoring(track: Int, from source: RytmKit, into target: RytmKit) -> RytmKit {
        var out = target
        if track == 13 {
            out.mfx = source.mfx
        } else if let index = out.tracks.firstIndex(where: { $0.trackNumber == track }), source.tracks.indices.contains(index) {
            out.tracks[index] = source.tracks[index]
        }
        return out
    }
}
