import Foundation

/// Playback speed of one Track, as a multiple of the Pattern tempo.
public enum TrackSpeed: String, CaseIterable, Codable, Sendable, Identifiable {
    case eighth = "1/8×"
    case quarter = "1/4×"
    case half = "1/2×"
    case threeQuarters = "3/4×"
    case normal = "1×"
    case threeHalves = "3/2×"
    case double = "2×"

    public var id: String { rawValue }

    /// The device numbers speeds from fastest to slowest.
    public static let deviceOrder: [TrackSpeed] = [.double, .threeHalves, .normal, .threeQuarters, .half, .quarter, .eighth]
}

/// One edit on a single Track. Every edit leaves a locked Track alone.
public enum TrackEdit: Sendable, Equatable {
    case shiftLeft, shiftRight
    case microLater, microEarlier, microClear
    case velocityDown, velocityUp, velocityReset, velocityRamp
    case swapHalves
    case nudge
    case collapse, double, spread
    case ghosts
    case randomNotes, clearNotes
    case randomVelocity, randomMicro, randomLength
    case randomProbability, randomRatios, addFill, clearConditions
    case randomPLocks, clearPLocks
    case randomRetrigs, clearRetrigs, halveRetrigs, doubleRetrigs
    case cross(Int) // that many even hits across the Track length
    case every(Int)
    case randomTrigs, mirror, invert, fibonacci
    case clearPage(Int) // first step of a 32-step page
    case clearAll
}

public enum PatternTools {
    public static func apply(_ edit: TrackEdit, to track: RytmTrackSequence, rng: inout SeededRNG) -> RytmTrackSequence {
        guard !track.isLocked else { return track }
        var t = track
        let n = max(1, min(64, t.length))

        func eachTrig(_ body: (inout RytmStepTrig, inout SeededRNG) -> Void) {
            for i in 0..<n where t.steps[i].isEnabled { body(&t.steps[i], &rng) }
        }
        /// Puts the content of `source` onto step `target`, keeping the step's own number.
        func place(_ source: RytmStepTrig, at target: Int) {
            var s = source
            s.stepIndex = target
            t.steps[target] = s
        }
        func setMask(_ mask: [Bool]) {
            for i in 0..<n { t.steps[i].isEnabled = mask[i] }
        }

        switch edit {
        case .shiftLeft, .shiftRight:
            let by = edit == .shiftRight ? 1 : n - 1
            for i in 0..<n { place(track.steps[i], at: (i + by) % n) }
        case .microLater: eachTrig { s, _ in s.microtiming = min(23, s.microtiming + 1) }
        case .microEarlier: eachTrig { s, _ in s.microtiming = max(-23, s.microtiming - 1) }
        case .microClear: eachTrig { s, _ in s.microtiming = 0 }
        case .velocityDown: eachTrig { s, _ in s.velocity = max(1, s.velocity - 8) }
        case .velocityUp: eachTrig { s, _ in s.velocity = min(127, s.velocity + 8) }
        case .velocityReset: eachTrig { s, _ in s.velocity = 100 }
        case .velocityRamp: for i in 0..<n where t.steps[i].isEnabled { t.steps[i].velocity = 50 + 77 * i / max(1, n - 1) }
        case .swapHalves:
            let half = n / 2
            for i in 0..<half {
                place(track.steps[i + half], at: i)
                place(track.steps[i], at: i + half)
            }
        case .nudge: eachTrig { s, r in s.microtiming = max(-23, min(23, s.microtiming + Int.random(in: -3...3, using: &r))) }
        case .collapse:
            for i in 0..<n { place(RytmStepTrig(stepIndex: i), at: i) }
            for i in 0..<n where track.steps[i].isEnabled { place(track.steps[i], at: i / 2) }
        case .double:
            let length = min(64, n * 2)
            for i in n..<length { place(track.steps[i - n], at: i) }
            t.length = length
        case .spread:
            let length = min(64, n * 2)
            for i in 0..<length { place(RytmStepTrig(stepIndex: i), at: i) }
            for i in 0..<n where track.steps[i].isEnabled && i * 2 < length { place(track.steps[i], at: i * 2) }
            t.length = length
        case .ghosts:
            for i in 0..<n where !track.steps[i].isEnabled && track.steps[(i + 1) % n].isEnabled {
                t.steps[i].isEnabled = true
                t.steps[i].velocity = Int.random(in: 28...48, using: &rng)
            }
        case .randomNotes: eachTrig { s, r in s.noteOffset = Int.random(in: -12...12, using: &r) }
        case .clearNotes: eachTrig { s, _ in s.noteOffset = 0 }
        case .randomVelocity: eachTrig { s, r in s.velocity = Int.random(in: 56...127, using: &r) }
        case .randomMicro: eachTrig { s, r in s.microtiming = Int.random(in: -8...8, using: &r) }
        case .randomLength: eachTrig { s, r in s.length = Int.random(in: 4...48, using: &r) }
        case .randomProbability: eachTrig { s, r in s.condition = [.always, .p75, .p50, .p25].randomElement(using: &r) ?? .always }
        case .randomRatios: eachTrig { s, r in s.condition = [.always, .ratio1_2, .ratio2_2, .ratio1_4, .ratio4_4].randomElement(using: &r) ?? .always }
        case .addFill:
            for i in max(0, n - 4)..<n where !t.steps[i].isEnabled {
                t.steps[i].isEnabled = true
                t.steps[i].condition = .fill
                t.steps[i].velocity = Int.random(in: 70...110, using: &rng)
            }
        case .clearConditions: eachTrig { s, _ in s.condition = .always }
        case .randomPLocks:
            let destinations: [RytmDestination] = [.filterFrequency, .ampDecay, .ampDelaySend, .ampReverbSend]
            eachTrig { s, r in
                guard Int.random(in: 0...2, using: &r) == 0, let d = destinations.randomElement(using: &r) else { return }
                s.pLocks = [RytmStepPLock(destinationCode: d.rawValue, value: Int.random(in: 24...110, using: &r))]
            }
        case .clearPLocks: eachTrig { s, _ in s.pLocks = [] }
        case .randomRetrigs:
            eachTrig { s, r in
                s.retrigEnabled = Int.random(in: 0...3, using: &r) == 0
                // 1/8 to 1/48
                if s.retrigEnabled { s.retrigRate = Int.random(in: 6...14, using: &r) }
            }
        case .clearRetrigs: eachTrig { s, _ in s.retrigEnabled = false }
        case .halveRetrigs: eachTrig { s, _ in s.retrigRate = RytmRetrig.rate(s.retrigRate, times: 0.5) }
        case .doubleRetrigs: eachTrig { s, _ in s.retrigRate = RytmRetrig.rate(s.retrigRate, times: 2) }
        case .cross(let hits): setMask(GeneratorEngine.euclideanMask(pulses: hits, steps: n))
        case .every(let gap): setMask((0..<n).map { $0 % max(1, gap) == 0 })
        case .randomTrigs: setMask((0..<n).map { _ in Int.random(in: 0...3, using: &rng) == 0 })
        case .mirror: for i in 0..<n { place(track.steps[n - 1 - i], at: i) }
        case .invert: for i in 0..<n { t.steps[i].isEnabled.toggle() }
        case .fibonacci:
            let hits: Set<Int> = [0, 1, 2, 3, 5, 8, 13, 21, 34, 55]
            setMask((0..<n).map { hits.contains($0) })
        case .clearPage(let first):
            for i in max(0, first)..<min(64, first + 32) { place(RytmStepTrig(stepIndex: i), at: i) }
        case .clearAll:
            for i in 0..<64 { place(RytmStepTrig(stepIndex: i), at: i) }
        }
        return t
    }

    /// Applies one edit to the Tracks at `indices`.
    public static func apply(_ edit: TrackEdit, to pattern: RytmPattern, tracks indices: [Int], seed: UInt64? = nil) -> RytmPattern {
        var rng = SeededRNG(seed: seed ?? UInt64.random(in: 1...UInt64.max))
        var next = pattern
        for i in indices where next.tracks.indices.contains(i) {
            next.tracks[i] = apply(edit, to: next.tracks[i], rng: &rng)
        }
        return next
    }

    /// Exchanges the steps of two Tracks. Nothing moves if either is locked.
    public static func swapTracks(_ a: Int, _ b: Int, in pattern: RytmPattern) -> RytmPattern {
        guard pattern.tracks.indices.contains(a), pattern.tracks.indices.contains(b),
              !pattern.tracks[a].isLocked, !pattern.tracks[b].isLocked else { return pattern }
        var next = pattern
        next.tracks[a].steps = pattern.tracks[b].steps
        next.tracks[a].length = pattern.tracks[b].length
        next.tracks[b].steps = pattern.tracks[a].steps
        next.tracks[b].length = pattern.tracks[a].length
        return next
    }

    /// Sets the length of every unlocked Track.
    public static func setLength(_ length: Int, in pattern: RytmPattern) -> RytmPattern {
        var next = pattern
        let value = max(1, min(64, length))
        for i in next.tracks.indices where !next.tracks[i].isLocked { next.tracks[i].length = value }
        next.masterLength = max(16, value)
        return next
    }

    /// Twelve takes on a Pattern: the original, then ones that drift further from it.
    public static func variations(of pattern: RytmPattern, count: Int = 12, seed: UInt64? = nil) -> [RytmPattern] {
        var rng = SeededRNG(seed: seed ?? UInt64.random(in: 1...UInt64.max))
        let moves: [TrackEdit] = [.randomVelocity, .ghosts, .shiftRight, .randomProbability, .randomRetrigs, .nudge]
        var current = pattern
        return (0..<count).map { index in
            if index > 0 {
                // The first Track (kick) stays put so the takes still belong together.
                // Only Tracks that play something: editing an empty one changes nothing.
                let playing = current.tracks.indices.dropFirst().filter { i in
                    !current.tracks[i].isLocked && current.tracks[i].activeTrigCount > 0
                }
                if let target = playing.randomElement(using: &rng) {
                    let move = moves.randomElement(using: &rng) ?? .nudge
                    current.tracks[target] = apply(move, to: current.tracks[target], rng: &rng)
                }
            }
            var copy = current
            copy.name = "\(pattern.name) V\(index + 1)"
            return copy
        }
    }
}
