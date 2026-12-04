import Foundation

/// Heuristic flavors from Marcos Kohler's Pulsrack, adapted for all 34 OS 1.70 machines.
public enum KitFlavor: String, CaseIterable, Codable, Sendable, Identifiable {
    case subs = "Subs"
    case tonal = "Tonal"
    case snap = "Snap"
    case dark = "Dark"
    case dirty = "Dirty"
    case sparkle = "Sparkle"

    public var id: String { rawValue }

    public var subtitle: String {
        switch self {
        case .subs: "Deep low-end weight, long sub-bass decays, warm filtering"
        case .tonal: "Pitched percussion, Dual VCO / SY Raw / FM harmonics"
        case .snap: "Crisp fast transients, tight envelopes, punchy ticks"
        case .dark: "Tamed high frequencies, moody analog saturation, dub space"
        case .dirty: "Overdriven circuits, bit-crushed textures, asymmetrical grit"
        case .sparkle: "Airy metallic hats, shimmering cymbals, wide stereo delay"
        }
    }

    public var symbol: String {
        switch self {
        case .subs: "waveform.path.ecg"
        case .tonal: "tuningfork"
        case .snap: "bolt.horizontal"
        case .dark: "moon.stars"
        case .dirty: "flame"
        case .sparkle: "sparkles"
        }
    }
}

/// Curated drum pattern groove styles inspired by Pulsrack's Groove & MK3/MK5 generators.
public enum GroovePreset: String, CaseIterable, Codable, Sendable, Identifiable {
    case techno = "Driving Techno"
    case electro = " Detroit Electro"
    case breakbeat = "Broken Breakbeat"
    case idm = "IDM Polyrhythm"
    case deepHouse = "Warm House"
    case boomBap = "Dilla Pocket"

    public var id: String { rawValue }

    public var displayName: String {
        rawValue.trimmingCharacters(in: .whitespaces)
    }
}

/// Pure, deterministic-capable generative engine for Kits, Morphing, Macros, and Patterns.
public enum GeneratorEngine {

    // MARK: - Heuristic Kit Flavors & Scoped Randomization

    public static func applyFlavor(
        _ flavor: KitFlavor,
        to kit: RytmKit,
        limitFilterResonance: Bool = true,
        changeMachines: Bool = true,
        seed: UInt64? = nil
    ) -> RytmKit {
        guard !kit.isLocked else { return kit }
        var rng = SeededRNG(seed: seed ?? UInt64.random(in: 1...UInt64.max))
        var next = kit

        for i in next.tracks.indices {
            guard !next.tracks[i].isLocked else { continue }
            var track = next.tracks[i]
            let role = track.role

            if changeMachines && !track.sound.synthPage.isLocked {
                let pool = preferredMachines(for: role, flavor: flavor)
                if let picked = pool.randomElement(using: &rng) {
                    track.machine = picked
                }
            }

            if !track.sound.isLocked {
                shapeSynthPage(&track.sound.synthPage, role: role, flavor: flavor, rng: &rng)
                shapeSamplePage(&track.sound.samplePage, flavor: flavor, rng: &rng)
                shapeFilterPage(&track.sound.filterPage, role: role, flavor: flavor, limitResonance: limitFilterResonance, rng: &rng)
                shapeAmpPage(&track.sound.ampPage, role: role, flavor: flavor, rng: &rng)
                shapeLFOPage(&track.sound.lfoPage, flavor: flavor, rng: &rng)
            }
            next.tracks[i] = track
        }

        if !next.mfx.isLocked {
            shapeMasterFX(&next.mfx, flavor: flavor, rng: &rng)
        }
        return next
    }

    private static func preferredMachines(for role: RytmTrackRole, flavor: KitFlavor) -> [RytmMachine] {
        let allowed = role.allowedMachines.filter { $0 != .disable }
        switch (role, flavor) {
        case (.bd, .subs):
            return allowed.filter { [.bdClassic, .bdSilky, .bdHard, .syRaw].contains($0) }
        case (.bd, .tonal), (.rs, .tonal), (.cp, .tonal):
            return allowed.filter { [.syDualVCO, .syRaw, .syChip, .bdFM, .sdFM].contains($0) }
        case (.bd, .snap):
            return allowed.filter { [.bdSharp, .bdHard, .bdAcoustic, .bdPlastic].contains($0) }
        case (.sd, .snap), (.sd, .dirty):
            return allowed.filter { [.sdHard, .sdAcoustic, .sdClassic, .sdFM].contains($0) }
        case (.ch, .sparkle), (.oh, .sparkle), (.cy, .sparkle), (.cb, .sparkle):
            return allowed.filter { [.hhLab, .chMetallic, .ohMetallic, .cyRide, .cyMetallic, .cbMetallic].contains($0) }
        default:
            return allowed
        }
    }

    private static func shapeSynthPage(_ page: inout RytmPage, role: RytmTrackRole, flavor: KitFlavor, rng: inout SeededRNG) {
        guard !page.isLocked else { return }
        for idx in page.parameters.indices {
            guard !page.parameters[idx].isLocked else { continue }
            var p = page.parameters[idx]
            let code = p.shortName
            switch code {
            case "TUN", "O1 TUN", "T1":
                let range: ClosedRange<Int> = switch flavor {
                case .subs: (role == .bd || role == .bt) ? -18 ... -4 : -10 ... 4
                case .tonal: -12 ... 12
                case .sparkle: 0 ... 16
                default: -8 ... 8
                }
                p.setClamped(Int.random(in: range, using: &rng))
            case "DEC", "O1 DEC", "O2 DEC", "BDY":
                let range: ClosedRange<Int> = switch flavor {
                case .subs: (role == .bd || role == .bt) ? 72 ... 112 : 40 ... 78
                case .snap: 18 ... 52
                case .sparkle: (role == .cy || role == .oh) ? 68 ... 108 : 24 ... 64
                default: 28 ... 82
                }
                p.setClamped(Int.random(in: range, using: &rng))
            case "SNP", "TIC", "CLK", "IMP", "PNC", "HIT":
                let hi = min(p.maxValue, flavor == .snap ? 116 : 78)
                let lo = min(hi, flavor == .snap ? max(p.minValue, p.maxValue / 2) : p.minValue)
                p.setClamped(Int.random(in: lo ... hi, using: &rng))
            case "LEV":
                p.setClamped(Int.random(in: 88 ... 116, using: &rng))
            default:
                let span = p.maxValue - p.minValue
                let radius = max(1, span / 4)
                let lo = max(p.minValue, p.defaultValue - radius)
                let hi = min(p.maxValue, p.defaultValue + radius)
                p.setClamped(Int.random(in: lo ... hi, using: &rng))
            }
            page.parameters[idx] = p
        }
    }

    private static func shapeSamplePage(_ page: inout RytmPage, flavor: KitFlavor, rng: inout SeededRNG) {
        guard !page.isLocked else { return }
        for idx in page.parameters.indices where !page.parameters[idx].isLocked {
            var p = page.parameters[idx]
            switch p.shortName {
            case "BR":
                p.setClamped(flavor == .dirty ? Int.random(in: 18 ... 68, using: &rng) : Int.random(in: 0 ... 12, using: &rng))
            case "LEV":
                p.setClamped(flavor == .dirty || flavor == .sparkle ? Int.random(in: 24 ... 76, using: &rng) : 0)
            case "TUN":
                p.setClamped(flavor == .dark ? Int.random(in: -12 ... 0, using: &rng) : Int.random(in: -5 ... 5, using: &rng))
            default:
                break
            }
            page.parameters[idx] = p
        }
    }

    private static func shapeFilterPage(
        _ page: inout RytmPage,
        role: RytmTrackRole,
        flavor: KitFlavor,
        limitResonance: Bool,
        rng: inout SeededRNG
    ) {
        guard !page.isLocked else { return }
        let resCap = limitResonance ? 74 : 112
        for idx in page.parameters.indices where !page.parameters[idx].isLocked {
            var p = page.parameters[idx]
            switch p.shortName {
            case "FRQ":
                let range: ClosedRange<Int> = switch flavor {
                case .dark: 42 ... 88
                case .subs: (role == .bd || role == .bt) ? 48 ... 92 : 68 ... 114
                case .sparkle: 88 ... 127
                default: 64 ... 124
                }
                p.setClamped(Int.random(in: range, using: &rng))
            case "RES":
                let maxRes = flavor == .subs || flavor == .tonal ? min(resCap, 64) : min(resCap, 48)
                p.setClamped(Int.random(in: 6 ... maxRes, using: &rng))
            case "ENV":
                p.setClamped(flavor == .snap ? Int.random(in: 18 ... 52, using: &rng) : Int.random(in: -24 ... 36, using: &rng))
            case "TYP":
                p.setClamped(flavor == .sparkle && (role == .ch || role == .oh || role == .cy) ? 2 : 0)
            default:
                break
            }
            page.parameters[idx] = p
        }
    }

    private static func shapeAmpPage(_ page: inout RytmPage, role: RytmTrackRole, flavor: KitFlavor, rng: inout SeededRNG) {
        guard !page.isLocked else { return }
        for idx in page.parameters.indices where !page.parameters[idx].isLocked {
            var p = page.parameters[idx]
            switch p.shortName {
            case "OVR":
                let range: ClosedRange<Int> = switch flavor {
                case .dirty: 28 ... 82
                case .subs: (role == .bd || role == .bt) ? 10 ... 32 : 0 ... 16
                default: 0 ... 22
                }
                p.setClamped(Int.random(in: range, using: &rng))
            case "DEL":
                p.setClamped((role == .bd || role == .bt) ? 0 : Int.random(in: 0 ... (flavor == .sparkle || flavor == .dark ? 48 : 24), using: &rng))
            case "REV":
                p.setClamped(role == .bd ? 0 : Int.random(in: 0 ... (flavor == .sparkle || flavor == .dark ? 54 : 28), using: &rng))
            case "PAN":
                let spread = (role == .bd || role == .sd) ? 4 : 22
                p.setClamped(Int.random(in: (64 - spread) ... (64 + spread), using: &rng))
            default:
                break
            }
            page.parameters[idx] = p
        }
    }

    private static func shapeLFOPage(_ page: inout RytmPage, flavor: KitFlavor, rng: inout SeededRNG) {
        guard !page.isLocked else { return }
        for idx in page.parameters.indices where !page.parameters[idx].isLocked {
            var p = page.parameters[idx]
            switch p.shortName {
            case "DEP":
                p.setClamped(flavor == .tonal || flavor == .sparkle ? Int.random(in: -28 ... 28, using: &rng) : Int.random(in: -12 ... 12, using: &rng))
            case "DST":
                let subtle = [0, 20, 27, 30] // Synth1, FilterFreq, Overdrive, Pan
                p.setClamped(subtle.randomElement(using: &rng) ?? 0)
            default:
                break
            }
            page.parameters[idx] = p
        }
    }

    private static func shapeMasterFX(_ mfx: inout RytmMasterFX, flavor: KitFlavor, rng: inout SeededRNG) {
        if !mfx.distortionPage.isLocked {
            for idx in mfx.distortionPage.parameters.indices where !mfx.distortionPage.parameters[idx].isLocked {
                var p = mfx.distortionPage.parameters[idx]
                if p.shortName == "AMT" {
                    p.setClamped(flavor == .dirty ? Int.random(in: 24 ... 64, using: &rng) : Int.random(in: 4 ... 22, using: &rng))
                } else if p.shortName == "SYM" {
                    p.setClamped(flavor == .dirty ? Int.random(in: -28 ... 28, using: &rng) : Int.random(in: -8 ... 8, using: &rng))
                }
                mfx.distortionPage.parameters[idx] = p
            }
        }
        if !mfx.compressorPage.isLocked {
            for idx in mfx.compressorPage.parameters.indices where !mfx.compressorPage.parameters[idx].isLocked {
                var p = mfx.compressorPage.parameters[idx]
                if p.shortName == "MIX" {
                    p.setClamped(flavor == .subs || flavor == .snap ? Int.random(in: 36 ... 78, using: &rng) : Int.random(in: 18 ... 52, using: &rng))
                }
                mfx.compressorPage.parameters[idx] = p
            }
        }
    }

    // MARK: - Continuous Snapshot A/B Morphing

    public static func morph(from kitA: RytmKit, to kitB: RytmKit, amount t: Double, base current: RytmKit? = nil) -> RytmKit {
        let clampedT = min(max(t, 0.0), 1.0)
        var out = current ?? kitA
        guard !out.isLocked else { return out }

        for i in 0 ..< min(out.tracks.count, min(kitA.tracks.count, kitB.tracks.count)) {
            guard !out.tracks[i].isLocked else { continue }
            let a = kitA.tracks[i]
            let b = kitB.tracks[i]
            out.tracks[i].level = lerp(a.level, b.level, t: clampedT)
            if !out.tracks[i].sound.isLocked {
                // Switch discrete machine at midpoint when machines differ and synth page is unlocked.
                let targetMachine = clampedT < 0.5 ? a.machine : b.machine
                if out.tracks[i].machine != targetMachine && !out.tracks[i].sound.synthPage.isLocked {
                    out.tracks[i].machine = targetMachine
                }
                if a.machine == b.machine {
                    morphPage(&out.tracks[i].sound.synthPage, a.sound.synthPage, b.sound.synthPage, t: clampedT)
                } else if !out.tracks[i].sound.synthPage.isLocked {
                    out.tracks[i].sound.synthPage = clampedT < 0.5 ? a.sound.synthPage : b.sound.synthPage
                }
                morphPage(&out.tracks[i].sound.trigPage, a.sound.trigPage, b.sound.trigPage, t: clampedT)
                morphPage(&out.tracks[i].sound.samplePage, a.sound.samplePage, b.sound.samplePage, t: clampedT)
                morphPage(&out.tracks[i].sound.filterPage, a.sound.filterPage, b.sound.filterPage, t: clampedT)
                morphPage(&out.tracks[i].sound.ampPage, a.sound.ampPage, b.sound.ampPage, t: clampedT)
                morphPage(&out.tracks[i].sound.lfoPage, a.sound.lfoPage, b.sound.lfoPage, t: clampedT)
            }
        }

        if !out.mfx.isLocked {
            out.mfx.level = lerp(kitA.mfx.level, kitB.mfx.level, t: clampedT)
            morphPage(&out.mfx.delayPage, kitA.mfx.delayPage, kitB.mfx.delayPage, t: clampedT)
            morphPage(&out.mfx.reverbPage, kitA.mfx.reverbPage, kitB.mfx.reverbPage, t: clampedT)
            morphPage(&out.mfx.distortionPage, kitA.mfx.distortionPage, kitB.mfx.distortionPage, t: clampedT)
            morphPage(&out.mfx.compressorPage, kitA.mfx.compressorPage, kitB.mfx.compressorPage, t: clampedT)
            morphPage(&out.mfx.lfoPage, kitA.mfx.lfoPage, kitB.mfx.lfoPage, t: clampedT)
        }
        return out
    }

    private static func morphPage(_ target: inout RytmPage, _ a: RytmPage, _ b: RytmPage, t: Double) {
        guard !target.isLocked else { return }
        let count = min(target.parameters.count, min(a.parameters.count, b.parameters.count))
        for idx in 0 ..< count where !target.parameters[idx].isLocked {
            target.parameters[idx].setClamped(lerp(a.parameters[idx].value, b.parameters[idx].value, t: t))
        }
    }

    private static func lerp(_ a: Int, _ b: Int, t: Double) -> Int {
        Int((Double(a) + (Double(b - a) * t)).rounded())
    }

    // MARK: - Scene & Performance Macro Generation + "Commit to Kit"

    public static func randomizeScenes(in kit: RytmKit, seed: UInt64? = nil) -> RytmKit {
        var rng = SeededRNG(seed: seed ?? UInt64.random(in: 1...UInt64.max))
        var next = kit
        let musicalDestinations: [RytmDestination] = [
            .filterFrequency, .filterResonance, .ampDelaySend, .ampReverbSend,
            .ampOverdrive, .synthParam2, .synthParam3, .sampleBitReduction, .lfoDepth,
        ]
        for padIdx in next.scenes.indices where !next.scenes[padIdx].isLocked {
            let entries = (0..<4).map { _ in
                let trackIdx = Int.random(in: 0..<12, using: &rng)
                let dest = musicalDestinations.randomElement(using: &rng) ?? .filterFrequency
                let val = dest == .filterResonance ? Int.random(in: 12...68, using: &rng) : Int.random(in: 16...112, using: &rng)
                return RytmMacroEntry(trackIndex: trackIdx, destinationCode: dest.rawValue, value: val)
            }
            next.scenes[padIdx].entries = entries
        }
        return next
    }

    public static func randomizePerformances(in kit: RytmKit, seed: UInt64? = nil) -> RytmKit {
        var rng = SeededRNG(seed: seed ?? UInt64.random(in: 1...UInt64.max))
        var next = kit
        let musicalDestinations: [RytmDestination] = [
            .filterFrequency, .ampDecay, .ampDelaySend, .ampReverbSend,
            .ampOverdrive, .synthParam2, .synthParam3, .lfoDepth,
        ]
        for padIdx in next.performances.indices where !next.performances[padIdx].isLocked {
            let entries = (0..<4).map { _ in
                let trackIdx = Int.random(in: 0..<12, using: &rng)
                let dest = musicalDestinations.randomElement(using: &rng) ?? .filterFrequency
                let delta = Int.random(in: -64...64, using: &rng)
                return RytmMacroEntry(trackIndex: trackIdx, destinationCode: dest.rawValue, value: delta == 0 ? 32 : delta)
            }
            next.performances[padIdx].entries = entries
        }
        return next
    }

    /// Pulsrack's signature "Commit" action: bakes active Performance macro depths into the Kit's base parameters and zeroes macro depths.
    public static func commitPerformances(in kit: RytmKit) -> RytmKit {
        guard !kit.isLocked else { return kit }
        var next = kit
        for perfIdx in next.performances.indices {
            let perf = next.performances[perfIdx]
            guard perf.depth > 0 else { continue }
            let scale = Double(perf.depth) / 127.0
            for entry in perf.entries where entry.isAssigned {
                guard next.tracks.indices.contains(entry.trackIndex) else { continue }
                guard !next.tracks[entry.trackIndex].isLocked else { continue }
                guard let (pageKind, paramIdx) = entry.destination.location(machine: next.tracks[entry.trackIndex].machine),
                      var page = next.tracks[entry.trackIndex].sound.page(for: pageKind),
                      !page.isLocked,
                      page.parameters.indices.contains(paramIdx),
                      !page.parameters[paramIdx].isLocked else { continue }
                let delta = Int((Double(entry.value) * scale).rounded())
                let parameter = page.parameters[paramIdx]
                page.parameters[paramIdx].value = parameter.shown(fromRaw: parameter.raw(fromShown: parameter.value) + delta)
                next.tracks[entry.trackIndex].sound.setPage(page)
            }
            next.performances[perfIdx].depth = 0
        }
        return next
    }

    // MARK: - Euclidean Rhythms, Genre Grooves & Dilla Humanize

    /// Bjorklund's even-distribution Euclidean rhythm generator with step rotation.
    public static func euclideanMask(pulses: Int, steps: Int, offset: Int = 0) -> [Bool] {
        let n = max(1, min(64, steps))
        let k = max(0, min(n, pulses))
        if k == 0 { return Array(repeating: false, count: n) }
        if k == n { return Array(repeating: true, count: n) }

        var pattern = [Bool](repeating: false, count: n)
        for i in 0 ..< n {
            if ((i * k) % n) < k {
                pattern[i] = true
            }
        }
        let shift = ((offset % n) + n) % n
        if shift == 0 { return pattern }
        return (0 ..< n).map { idx in pattern[(idx - shift + n) % n] }
    }

    public static func applyEuclidean(to sequence: RytmTrackSequence) -> RytmTrackSequence {
        guard !sequence.isLocked else { return sequence }
        var next = sequence
        let n = max(1, min(64, next.euclideanSteps))
        next.length = n
        let mask = euclideanMask(pulses: next.euclideanPulses, steps: n, offset: next.euclideanOffset)
        for idx in 0 ..< 64 {
            next.steps[idx].isEnabled = idx < n ? mask[idx] : false
        }
        return next
    }

    public static func applyGroove(_ groove: GroovePreset, to pattern: RytmPattern, seed: UInt64? = nil) -> RytmPattern {
        var rng = SeededRNG(seed: seed ?? UInt64.random(in: 1...UInt64.max))
        var next = pattern
        switch groove {
        case .techno: next.bpm = 132
        case .electro: next.bpm = 128
        case .breakbeat: next.bpm = 136
        case .idm: next.bpm = 142
        case .deepHouse: next.bpm = 122
        case .boomBap: next.bpm = 92
        }

        for tIdx in next.tracks.indices where !next.tracks[tIdx].isLocked {
            let role = RytmTrackRole(rawValue: next.tracks[tIdx].trackNumber) ?? .bd
            var seq = next.tracks[tIdx]
            seq.length = 16
            let activeSteps = grooveSteps(for: role, groove: groove, rng: &rng)
            for s in 0 ..< 64 {
                let on = s < 16 && activeSteps.contains(s)
                seq.steps[s].isEnabled = on
                seq.steps[s].microtiming = 0
                seq.steps[s].condition = .always
                seq.steps[s].velocity = on ? ((s % 4 == 0) ? 112 : Int.random(in: 78...104, using: &rng)) : 100
                if on && role == .ch && s % 4 == 3 && groove == .idm {
                    seq.steps[s].retrigEnabled = true
                    seq.steps[s].retrigRate = 11 // 1/24
                    seq.steps[s].condition = .p50
                } else {
                    seq.steps[s].retrigEnabled = false
                }
            }
            next.tracks[tIdx] = seq
        }
        return next
    }

    /// Pulsrack's Dilla Humanize: laid-back snare/clap pocket, quintuplet-leaning hat swing, and organic velocity breathing.
    public static func applyDillaHumanize(to pattern: RytmPattern, seed: UInt64? = nil) -> RytmPattern {
        var rng = SeededRNG(seed: seed ?? UInt64.random(in: 1...UInt64.max))
        var next = pattern
        for tIdx in next.tracks.indices where !next.tracks[tIdx].isLocked {
            let role = RytmTrackRole(rawValue: next.tracks[tIdx].trackNumber) ?? .bd
            for sIdx in 0 ..< next.tracks[tIdx].length where next.tracks[tIdx].steps[sIdx].isEnabled {
                var step = next.tracks[tIdx].steps[sIdx]
                switch role {
                case .bd:
                    step.microtiming = (sIdx % 4 == 0) ? 0 : Int.random(in: 2...6, using: &rng)
                    step.velocity = RytmParameter.clamp(step.velocity + Int.random(in: -6...8, using: &rng), min: 60, max: 127)
                case .sd, .cp:
                    step.microtiming = Int.random(in: -5 ... -1, using: &rng)
                    step.velocity = RytmParameter.clamp(step.velocity + Int.random(in: -8...10, using: &rng), min: 68, max: 127)
                case .ch, .oh, .cy:
                    step.microtiming = (sIdx % 2 == 1) ? Int.random(in: 4...9, using: &rng) : Int.random(in: -2...2, using: &rng)
                    step.velocity = (sIdx % 2 == 1) ? Int.random(in: 64...88, using: &rng) : Int.random(in: 92...116, using: &rng)
                default:
                    step.microtiming = Int.random(in: -3...4, using: &rng)
                }
                next.tracks[tIdx].steps[sIdx] = step
            }
        }
        return next
    }

    private static func grooveSteps(for role: RytmTrackRole, groove: GroovePreset, rng: inout SeededRNG) -> Set<Int> {
        switch (groove, role) {
        case (.techno, .bd), (.deepHouse, .bd):
            [0, 4, 8, 12]
        case (.techno, .bt):
            [2, 6, 10, 14]
        case (.techno, .sd), (.deepHouse, .cp), (.electro, .sd), (.boomBap, .sd):
            [4, 12]
        case (.techno, .ch):
            [2, 6, 10, 14, 15]
        case (.techno, .oh), (.deepHouse, .oh):
            [2, 6, 10, 14]
        case (.electro, .bd):
            [0, 3, 10]
        case (.electro, .ch), (.boomBap, .ch):
            [0, 2, 4, 6, 8, 10, 12, 14]
        case (.electro, .rs), (.breakbeat, .rs):
            [7, 15]
        case (.breakbeat, .bd):
            [0, 10]
        case (.breakbeat, .sd):
            [4, 7, 9, 12, 15]
        case (.breakbeat, .ch):
            [0, 2, 4, 6, 8, 10, 12, 14]
        case (.idm, .bd):
            [0, 5, 11, 14]
        case (.idm, .sd):
            [4, 13]
        case (.idm, .cp):
            [3, 9, 15]
        case (.idm, .ch):
            Set((0..<16).filter { _ in Bool.random(using: &rng) })
        case (.deepHouse, .ch):
            [0, 2, 3, 6, 8, 10, 11, 14]
        case (.boomBap, .bd):
            [0, 7, 10]
        default:
            []
        }
    }
}

/// Fast deterministic SplitMix64 RNG so tests and flavor previews are reproducible.
public struct SeededRNG: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) {
        self.state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
