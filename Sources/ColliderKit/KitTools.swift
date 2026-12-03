import Foundation

/// Kit-wide shaping tools. Locked Kits, Tracks, pages and parameters stay as they are.
public enum KitTool: Sendable, Equatable {
    case normalize, ping, cutUp, fluff, rings, kicks, natural
    case sample, hybrid
    case biasDown, biasUp
    case panLFO, volumeLFO, synthLFO
    case mono, reverse
    case retune(root: Int, intervals: [Int])
    case noScenes, noPerformances
    case reset
}

public enum KitTools {
    public static func apply(_ tool: KitTool, to kit: RytmKit, tracks indices: [Int], seed: UInt64? = nil) -> RytmKit {
        guard !kit.isLocked else { return kit }
        var rng = SeededRNG(seed: seed ?? UInt64.random(in: 1...UInt64.max))
        var next = kit
        switch tool {
        case .noScenes:
            return MacroTools.apply(.clear, to: .scenes, in: kit)
        case .noPerformances:
            return MacroTools.apply(.clear, to: .performances, in: kit)
        default:
            break
        }
        for i in indices where next.tracks.indices.contains(i) && !next.tracks[i].isLocked && !next.tracks[i].sound.isLocked {
            apply(tool, to: &next.tracks[i], rng: &rng)
        }
        return next
    }

    private static func apply(_ tool: KitTool, to track: inout RytmTrack, rng: inout SeededRNG) {
        func set(_ page: WritableKeyPath<RytmSound, RytmPage>, _ code: String, _ value: (Int) -> Int) {
            guard !track.sound[keyPath: page].isLocked, var p = track.sound[keyPath: page][short: code], !p.isLocked else { return }
            p.setClamped(value(p.value))
            track.sound[keyPath: page][short: code] = p
        }
        func lfo(_ destination: RytmDestination, depth: Int) {
            guard !track.sound.lfoPage.isLocked, var p = track.sound.lfoPage[short: "DST"], !p.isLocked else { return }
            // Kits made before these targets existed stop the range below them.
            p.maxValue = max(p.maxValue, RytmDestination.none.rawValue)
            p.setClamped(destination.rawValue)
            track.sound.lfoPage[short: "DST"] = p
            set(\.lfoPage, "DEP") { _ in depth }
        }
        func random(_ range: ClosedRange<Int>) -> Int { Int.random(in: range, using: &rng) }
        func machine(from wanted: [RytmMachine]) {
            guard !track.sound.synthPage.isLocked,
                  let picked = wanted.filter({ track.role.allowedMachines.contains($0) }).randomElement(using: &rng) else { return }
            track.machine = picked
        }

        switch tool {
        case .normalize:
            set(\.ampPage, "VOL") { _ in 110 }
            set(\.ampPage, "OVR") { min($0, 32) }
            set(\.filterPage, "RES") { min($0, 48) }
        case .ping:
            set(\.ampPage, "DEC") { _ in random(18...40) }
            set(\.filterPage, "RES") { _ in random(48...72) }
            set(\.filterPage, "DEC") { _ in random(20...44) }
            set(\.filterPage, "ENV") { _ in random(24...48) }
        case .cutUp:
            set(\.samplePage, "STA") { _ in random(0...72) }
            set(\.samplePage, "END") { _ in random(80...120) }
            set(\.samplePage, "LOP") { _ in random(0...1) }
        case .fluff:
            for index in track.sound.synthPage.parameters.indices where !track.sound.synthPage.isLocked {
                var p = track.sound.synthPage.parameters[index]
                guard !p.isLocked, p.shortName != "LEV", p.maxValue - p.minValue > 8 else { continue }
                p.setClamped(p.value + random(-8...8))
                track.sound.synthPage.parameters[index] = p
            }
        case .rings:
            set(\.ampPage, "DEC") { _ in random(70...110) }
            set(\.filterPage, "RES") { _ in random(52...72) }
            set(\.ampPage, "REV") { _ in random(24...64) }
        case .kicks:
            machine(from: [.bdHard, .bdClassic, .bdFM, .bdPlastic, .bdSilky, .bdSharp, .bdAcoustic])
        case .natural:
            machine(from: [.bdAcoustic, .sdAcoustic, .sdNatural, .hhBasic, .cyRide])
        case .sample:
            set(\.trigPage, "SYN") { _ in 0 }
            set(\.trigPage, "SMP") { _ in 1 }
            set(\.samplePage, "LEV") { _ in 100 }
            set(\.samplePage, "SMP") { $0 == 0 ? random(1...127) : $0 }
        case .hybrid:
            set(\.trigPage, "SYN") { _ in 1 }
            set(\.trigPage, "SMP") { _ in 1 }
            set(\.samplePage, "LEV") { _ in random(60...90) }
            set(\.samplePage, "SMP") { _ in random(1...127) }
        case .biasDown:
            set(\.filterPage, "FRQ") { $0 - 8 }
            set(\.synthPage, "TUN") { $0 - 1 }
        case .biasUp:
            set(\.filterPage, "FRQ") { $0 + 8 }
            set(\.synthPage, "TUN") { $0 + 1 }
        case .panLFO:
            lfo(.ampPan, depth: random(12...48))
        case .volumeLFO:
            lfo(.ampVolume, depth: random(-40 ... -12))
        case .synthLFO:
            lfo(.synthParam1, depth: random(6...24))
        case .mono:
            set(\.ampPage, "PAN") { _ in 64 }
        case .reverse:
            let start = track.sound.samplePage[short: "STA"]?.value ?? 0
            let end = track.sound.samplePage[short: "END"]?.value ?? 120
            set(\.samplePage, "STA") { _ in end }
            set(\.samplePage, "END") { _ in start }
        case .retune(let root, let intervals):
            let degree = intervals.randomElement(using: &rng) ?? 0
            let octave = [-12, 0].randomElement(using: &rng) ?? 0
            set(\.synthPage, "TUN") { _ in root + degree + octave }
        case .reset:
            for page in [\RytmSound.trigPage, \.synthPage, \.samplePage, \.filterPage, \.ampPage, \.lfoPage] {
                guard !track.sound[keyPath: page].isLocked else { continue }
                for index in track.sound[keyPath: page].parameters.indices {
                    var p = track.sound[keyPath: page].parameters[index]
                    if !p.isLocked { p.value = p.defaultValue }
                    track.sound[keyPath: page].parameters[index] = p
                }
            }
        case .noScenes, .noPerformances:
            break
        }
    }

    /// Removes every lock on one Track.
    public static func unlockAll(track index: Int, in kit: RytmKit) -> RytmKit {
        guard kit.tracks.indices.contains(index) else { return kit }
        var next = kit
        next.tracks[index].isLocked = false
        next.tracks[index].sound.isLocked = false
        for page in [\RytmSound.trigPage, \.synthPage, \.samplePage, \.filterPage, \.ampPage, \.lfoPage] {
            next.tracks[index].sound[keyPath: page].isLocked = false
            for p in next.tracks[index].sound[keyPath: page].parameters.indices {
                next.tracks[index].sound[keyPath: page].parameters[p].isLocked = false
            }
        }
        return next
    }
}
