import Foundation

/// Sound recipes for one synth Track.
public enum A4Recipe: String, CaseIterable, Sendable, Identifiable {
    case pad = "Pad", drone = "Drone", keys = "Keys", pwm = "PWM", classic = "Classic"
    case chaos = "Chaos", bass = "Bass", noise = "Noise", kick = "Kick", snare = "Snare"

    public var id: String { rawValue }
}

public enum A4Tool: String, CaseIterable, Sendable, Identifiable {
    case normalize = "Normalize", volumeArp = "Vol Arp", randomMotion = "Rnd Motion", pitchDrift = "Pitch Drift", mono = "Mono"
    case fxUp = "FX ↑", fxDown = "FX ↓", octaveUp = "Oct ↑", octaveDown = "Oct ↓", noSubs = "No Subs"
    case slowEnvelope = "Slow Env", fastEnvelope = "Fast Env", envelopeUp = "Env ↑", envelopeDown = "Env ↓"
    case filterEnvelope = "Filt Env", filterSweep = "Filt Sweep"
    case panLFO = "LFO Pan", filterLFO = "Filt LFO", depthUp = "Depth ↑", depthDown = "Depth ↓", randomDestination = "Rnd Dest"
    case reset = "Reset"

    public var id: String { rawValue }
}

/// Pure edits on Analog Four Kits. Tracks 1–4 are the synths; locked ones stay.
public enum A4Tools {
    private static let lfoDepths = ["lfo1.dpa", "lfo1.dpb", "lfo2.dpa", "lfo2.dpb"]

    public static func apply(_ recipe: A4Recipe, to kit: A4Kit, tracks: [Int], root: Int = 0,
                             limitResonance: Bool = true, seed: UInt64? = nil) -> A4Kit {
        var rng = SeededRNG(seed: seed ?? UInt64.random(in: 1...UInt64.max))
        var next = kit
        for i in tracks where (0..<4).contains(i) && !next.tracks[i].isLocked {
            var v = next.tracks[i]
            func set(_ id: String, _ range: ClosedRange<Int>) { v.set(id, Int.random(in: range, using: &rng)) }
            // Every recipe starts from the standard sound, apart from locked values.
            v.sound = v.sound.filter { v.lockedParameters.contains($0.key) }
            let pitch = 64 + root
            v.set("osc1.tun", pitch)
            v.set("osc2.tun", pitch)
            let resonance = limitResonance ? 70 : 110
            switch recipe {
            case .pad:
                set("amp.atk", 50...80); set("amp.rel", 70...100); v.set("amp.sus", 100)
                set("osc2.det", 4...12); v.set("osc2.lev", 100); set("f1.frq", 60...90)
                set("amp.cho", 50...90); set("amp.rev", 50...90)
            case .drone:
                v.set("amp.sus", 127); set("amp.atk", 70...110); set("amp.rel", 100...127)
                v.set("osc2.tun", pitch - 12); v.set("osc2.lev", 90); set("f1.frq", 40...70)
                set("lfo1.spd", 2...14); set("lfo1.dpa", 8...28); set("amp.rev", 70...110)
            case .keys:
                set("amp.dec", 60...84); set("amp.sus", 30...60); set("amp.rel", 28...50)
                v.set("osc2.tun", pitch + 12); set("osc2.lev", 40...80); set("f1.frq", 70...100); set("f1.env", 10...30)
            case .pwm:
                v.set("osc1.wav", 2); set("osc1.pw", 44...84); set("osc1.spd", 20...60); set("osc1.pwm", 50...100)
                v.set("osc2.wav", 2); set("osc2.pwm", 30...80); v.set("osc2.lev", 80); set("f1.frq", 70...105)
            case .classic:
                v.set("osc2.lev", 100); set("osc2.det", 2...8); set("f1.frq", 50...80)
                set("f1.res", 20...50); set("f1.env", 20...44); set("amp.dec", 50...80); set("amp.sus", 50...90)
            case .chaos:
                for id in ["osc1.wav", "osc2.wav"] { set(id, 0...3) }
                set("f1.frq", 30...120); set("f1.res", 10...resonance); set("com.snc", 0...100)
                set("noi.lev", 0...60); set("lfo1.spd", -60...60); set("lfo1.dpa", -50...50)
                set("lfo2.spd", -40...40); set("lfo2.dpb", -40...40); set("amp.dec", 20...100)
            case .bass:
                v.set("osc1.tun", pitch - 12); v.set("osc1.sub", 1); v.set("osc2.lev", 0)
                set("f1.frq", 30...60); set("f1.res", 20...48); set("f1.env", 24...46)
                set("amp.dec", 40...70); set("amp.sus", 20...60); v.set("amp.rel", 12)
            case .noise:
                v.set("osc1.lev", 0); v.set("osc2.lev", 0); v.set("noi.lev", 110); set("noi.fad", -30...30)
                set("f1.frq", 50...110); set("f1.res", 20...resonance); set("amp.dec", 24...70); v.set("amp.sus", 0)
            case .kick:
                v.set("osc1.tun", pitch - 24); v.set("osc1.wav", 3); v.set("osc2.lev", 0)
                set("envf.dec", 18...32); v.set("amp.sus", 0); set("amp.dec", 34...52)
                set("f1.frq", 40...66); set("f1.env", 40...60); set("f.ovr", 10...40)
            case .snare:
                v.set("osc1.wav", 3); v.set("osc2.lev", 0); v.set("noi.lev", 100)
                set("f1.frq", 70...100); set("amp.dec", 24...40); v.set("amp.sus", 0); set("amp.rev", 10...40)
            }
            next.tracks[i] = v
        }
        return next
    }

    public static func apply(_ tool: A4Tool, to kit: A4Kit, tracks: [Int], seed: UInt64? = nil) -> A4Kit {
        var rng = SeededRNG(seed: seed ?? UInt64.random(in: 1...UInt64.max))
        var next = kit
        for i in tracks where (0..<4).contains(i) && !next.tracks[i].isLocked {
            var v = next.tracks[i]
            func random(_ range: ClosedRange<Int>) -> Int { Int.random(in: range, using: &rng) }
            func add(_ id: String, _ delta: Int) { v.set(id, v.value(id) + delta) }
            switch tool {
            case .normalize:
                v.level = 100; v.set("amp.vol", 100); v.set("f.ovr", min(v.value("f.ovr"), 30)); v.set("f1.res", min(v.value("f1.res"), 60))
            case .volumeArp:
                v.level = [112, 84, 98, 70][i]
            case .randomMotion:
                v.set("lfo1.spd", random(4...40)); v.set("lfo1.dpa", random(-24...24))
                v.set("lfo2.spd", random(1...20)); v.set("lfo2.dpa", random(-16...16))
            case .pitchDrift:
                v.set("osc1.det", random(-6...6)); v.set("osc2.det", random(-6...6))
            case .mono:
                v.set("amp.pan", 0); v.pan = 64
            case .fxUp, .fxDown:
                for id in ["amp.cho", "amp.del", "amp.rev"] { add(id, tool == .fxUp ? 12 : -12) }
            case .octaveUp, .octaveDown:
                for id in ["osc1.tun", "osc2.tun"] { add(id, tool == .octaveUp ? 12 : -12) }
            case .noSubs:
                v.set("osc1.sub", 0); v.set("osc2.sub", 0)
            case .slowEnvelope:
                v.set("amp.atk", random(40...80)); v.set("amp.rel", random(60...100)); v.set("envf.atk", random(30...70))
            case .fastEnvelope:
                v.set("amp.atk", 0); v.set("amp.dec", random(18...44)); v.set("amp.rel", random(4...24)); v.set("envf.atk", 0)
            case .envelopeUp, .envelopeDown:
                for id in ["amp.dec", "amp.rel", "envf.dec"] { add(id, tool == .envelopeUp ? 10 : -10) }
            case .filterEnvelope:
                v.set("f1.env", random(24...52)); v.set("envf.dec", random(28...70)); v.set("envf.sus", random(0...40))
            case .filterSweep:
                v.set("f1.frq", random(24...50)); v.set("f1.env", random(36...60)); v.set("envf.atk", random(60...100)); v.set("envf.dec", random(70...110))
            case .panLFO:
                v.set("lfo1.spd", random(4...24)); v.set("lfo1.dpa", random(16...48))
                v.modulation["LFO"] = [A4ModRoute(destination: "amp.pan", depth: v.value("lfo1.dpa"))]
            case .filterLFO:
                v.set("lfo2.spd", random(6...32)); v.set("lfo2.dpa", random(12...40))
            case .depthUp, .depthDown:
                for id in lfoDepths { v.set(id, tool == .depthUp ? v.value(id) * 5 / 4 + v.value(id).signum() * 2 : v.value(id) * 3 / 4) }
            case .randomDestination:
                let targets = A4Map.synthPages.flatMap(\.parameters).map(\.id).filter { !$0.hasPrefix("lfo") }
                for source in A4ModSource.allCases {
                    v.modulation[source.rawValue] = (0..<A4ModSource.slots).map { slot in
                        slot < 2 ? A4ModRoute(destination: targets.randomElement(using: &rng) ?? "", depth: random(-48...48)) : A4ModRoute()
                    }
                }
            case .reset:
                v.sound = v.sound.filter { v.lockedParameters.contains($0.key) }
                v.modulation = [:]
                v.level = 100
                v.pan = 64
            }
            next.tracks[i] = v
        }
        return next
    }

    /// Fans detune and pan of the four synths out from the middle.
    public static func spread(_ kit: A4Kit) -> A4Kit {
        var next = kit
        for (i, offset) in [(0, -36), (1, -12), (2, 12), (3, 36)] where !next.tracks[i].isLocked {
            next.tracks[i].set("amp.pan", offset)
            next.tracks[i].pan = 64 + offset
            next.tracks[i].set("osc2.det", offset / 4)
        }
        return next
    }

    public static func morph(from a: A4Kit, to b: A4Kit, amount: Double, base: A4Kit) -> A4Kit {
        let t = min(max(amount, 0), 1)
        var next = base
        func mix(_ x: Int, _ y: Int) -> Int { Int((Double(x) + Double(y - x) * t).rounded()) }
        for i in 0..<min(next.tracks.count, min(a.tracks.count, b.tracks.count)) where !next.tracks[i].isLocked {
            for id in Set(a.tracks[i].sound.keys).union(b.tracks[i].sound.keys) {
                guard let p = A4Map.parameter(id) else { continue }
                // Switches and lists jump at the middle instead of passing through other choices.
                let isSwitch = id.hasSuffix("wav") || id.hasSuffix("sub") || id.hasSuffix("typ") || id.hasSuffix("shp") || id.hasSuffix("mod")
                next.tracks[i].set(id, isSwitch ? (t < 0.5 ? a : b).tracks[i].value(p.id) : mix(a.tracks[i].value(id), b.tracks[i].value(id)))
            }
            next.tracks[i].level = mix(a.tracks[i].level, b.tracks[i].level)
        }
        return next
    }

    /// MIDI messages for every value of `track` that differs between two Kits.
    /// Every value of a synth Track, for a device whose current sound is not known.
    public static func allMessages(_ kit: A4Kit, track: Int) -> [[UInt8]] {
        guard (0..<4).contains(track), kit.tracks.indices.contains(track) else { return [] }
        let voice = kit.tracks[track]
        return A4Map.pages(track: track).flatMap(\.parameters).flatMap { $0.messages(voice.value($0.id), channel: track) }
            + A4Map.trackLevel.messages(voice.level, channel: track)
    }

    public static func messages(from old: A4Kit, to new: A4Kit, track: Int) -> [(key: String, bytes: [[UInt8]])] {
        guard (0..<5).contains(track), old.tracks.indices.contains(track), new.tracks.indices.contains(track) else { return [] }
        let a = old.tracks[track]
        let b = new.tracks[track]
        let pages = A4Map.pages(track: track)
        var result = pages.flatMap(\.parameters).compactMap { p -> (String, [[UInt8]])? in
            a.value(p.id) == b.value(p.id) ? nil : ("a4.\(track).\(p.id)", p.messages(b.value(p.id), channel: track))
        }
        if track < 4 {
            if a.level != b.level { result.append(("a4.\(track).level", A4Map.trackLevel.messages(b.level, channel: track))) }
            if a.isMuted != b.isMuted { result.append(("a4.\(track).mute", A4Map.mute.messages(b.isMuted ? 1 : 0, channel: track))) }
        }
        return result
    }
}
