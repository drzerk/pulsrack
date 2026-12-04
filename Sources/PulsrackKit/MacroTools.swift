import Foundation

/// Scenes set a value; Performances add an offset.
public enum MacroSide: String, Sendable {
    case scenes, performances

    public var valueRange: ClosedRange<Int> { self == .scenes ? 0...127 : -128...127 }
}

public enum MacroEdit: Sendable, Equatable {
    case randomize, morph, invert, clear, less, more, collapse
}

/// Pure edits on the Scene and Performance entries of a Kit. Locked Kits, pads and entries stay.
public enum MacroTools {
    public static let maxEntries = 48

    private static let destinations: [RytmDestination] = [
        .synthParam2, .synthParam3, .synthParam4, .synthParam5, .sampleBitReduction,
        .filterFrequency, .filterResonance, .filterDecay, .ampDecay, .ampOverdrive,
        .ampDelaySend, .ampReverbSend, .lfoDepth, .lfoSpeed,
    ]

    public static func entries(of side: MacroSide, pad: Int, in kit: RytmKit) -> [RytmMacroEntry] {
        guard (0..<12).contains(pad) else { return [] }
        return side == .scenes ? kit.scenes[pad].entries : kit.performances[pad].entries
    }

    public static func total(of side: MacroSide, in kit: RytmKit) -> Int {
        (0..<12).reduce(0) { $0 + entries(of: side, pad: $1, in: kit).count }
    }

    private static func isLocked(_ side: MacroSide, _ pad: Int, _ kit: RytmKit) -> Bool {
        kit.isLocked || (side == .scenes ? kit.scenes[pad].isLocked : kit.performances[pad].isLocked)
    }

    /// Rewrites the entries of every unlocked pad in `pads`.
    private static func update(_ side: MacroSide, pads: some Sequence<Int>, in kit: RytmKit,
                               _ body: ([RytmMacroEntry]) -> [RytmMacroEntry]) -> RytmKit {
        var next = kit
        for pad in pads where (0..<12).contains(pad) && !isLocked(side, pad, kit) {
            let result = body(entries(of: side, pad: pad, in: kit))
            if side == .scenes { next.scenes[pad].entries = result } else { next.performances[pad].entries = result }
        }
        return next
    }

    private static func clamped(_ value: Int, _ side: MacroSide) -> Int {
        min(max(value, side.valueRange.lowerBound), side.valueRange.upperBound)
    }

    private static func randomValue(_ side: MacroSide, _ destination: RytmDestination, _ rng: inout SeededRNG) -> Int {
        // Resonance stays moderate, as it does everywhere else in the app.
        let high = destination == .filterResonance ? 68 : 112
        if side == .scenes { return Int.random(in: 8...high, using: &rng) }
        let delta = Int.random(in: -64...min(64, high), using: &rng)
        return delta == 0 ? 32 : delta
    }

    private static func randomEntry(_ side: MacroSide, track: Int, _ rng: inout SeededRNG) -> RytmMacroEntry {
        let destination = destinations.randomElement(using: &rng) ?? .filterFrequency
        return RytmMacroEntry(trackIndex: track, destinationCode: destination.rawValue, value: randomValue(side, destination, &rng))
    }

    public static func apply(_ edit: MacroEdit, to side: MacroSide, pads: [Int] = Array(0..<12),
                             in kit: RytmKit, seed: UInt64? = nil) -> RytmKit {
        var rng = SeededRNG(seed: seed ?? UInt64.random(in: 1...UInt64.max))
        return update(side, pads: pads, in: kit) { list in
            if edit == .clear { return list.filter(\.isLocked) }
            if edit == .collapse {
                var seen = Set<[Int]>()
                return list.filter { e in
                    e.isLocked || (e.isAssigned && (side == .scenes || e.value != 0)
                        && seen.insert([e.trackIndex, e.destinationCode]).inserted)
                }
            }
            return list.map { entry in
                guard !entry.isLocked else { return entry }
                var e = entry
                switch edit {
                case .randomize: e.value = randomValue(side, e.destination, &rng)
                case .morph: e.value = clamped(e.value + (randomValue(side, e.destination, &rng) - e.value) / 4, side)
                case .invert: e.value = clamped(side == .scenes ? 127 - e.value : -e.value, side)
                case .less: e.value = e.value * 4 / 5
                case .more: e.value = clamped(e.value * 5 / 4 + e.value.signum(), side)
                case .clear, .collapse: break
                }
                return e
            }
        }
    }

    /// Adds `count` random entries to a pad, up to 48 per side.
    public static func add(_ count: Int, to side: MacroSide, pad: Int, track: Int? = nil,
                           in kit: RytmKit, seed: UInt64? = nil) -> RytmKit {
        var rng = SeededRNG(seed: seed ?? UInt64.random(in: 1...UInt64.max))
        let room = max(0, min(count, maxEntries - total(of: side, in: kit)))
        return update(side, pads: [pad], in: kit) { list in
            list + (0..<room).map { _ in randomEntry(side, track: track ?? Int.random(in: 0..<12, using: &rng), &rng) }
        }
    }

    public static func remove(_ id: UUID, from side: MacroSide, pad: Int, in kit: RytmKit) -> RytmKit {
        update(side, pads: [pad], in: kit) { $0.filter { $0.id != id || $0.isLocked } }
    }

    public static func change(_ id: UUID, in side: MacroSide, pad: Int, kit: RytmKit,
                              _ body: (inout RytmMacroEntry) -> Void) -> RytmKit {
        update(side, pads: [pad], in: kit) { list in
            list.map { entry in
                guard entry.id == id, !entry.isLocked else { return entry }
                var e = entry
                body(&e)
                e.value = clamped(e.value, side)
                return e
            }
        }
    }

    public static func randomDestination(seed: UInt64? = nil) -> RytmDestination {
        var rng = SeededRNG(seed: seed ?? UInt64.random(in: 1...UInt64.max))
        return destinations.randomElement(using: &rng) ?? .filterFrequency
    }

    /// Pastes copies of `source` over the unlocked part of a pad.
    public static func paste(_ source: [RytmMacroEntry], to side: MacroSide, pad: Int, in kit: RytmKit) -> RytmKit {
        update(side, pads: [pad], in: kit) { list in
            list.filter(\.isLocked) + source.filter { s in !list.contains { $0.isLocked && $0.id == s.id } }.map {
                RytmMacroEntry(trackIndex: $0.trackIndex, destinationCode: $0.destinationCode, value: clamped($0.value, side))
            }
        }
    }

    /// The Kit parameter an entry points at.
    public static func target(of entry: RytmMacroEntry, in kit: RytmKit) -> RytmParameter? {
        guard entry.isAssigned, let (kind, index) = entry.destination.location(machine: kit.tracks[entry.trackIndex].machine),
              let page = kit.tracks[entry.trackIndex].sound.page(for: kind),
              page.parameters.indices.contains(index) else { return nil }
        return page.parameters[index]
    }

    /// Writes the values of one Scene into the Kit's own parameters.
    public static func commitScene(_ pad: Int, in kit: RytmKit) -> RytmKit {
        guard !kit.isLocked, (0..<12).contains(pad) else { return kit }
        var next = kit
        for entry in kit.scenes[pad].entries where entry.isAssigned {
            guard !next.tracks[entry.trackIndex].isLocked,
                  let (kind, index) = entry.destination.location(machine: next.tracks[entry.trackIndex].machine),
                  var page = next.tracks[entry.trackIndex].sound.page(for: kind),
                  !page.isLocked, page.parameters.indices.contains(index),
                  !page.parameters[index].isLocked else { continue }
            page.parameters[index].value = page.parameters[index].shown(fromRaw: entry.value)
            next.tracks[entry.trackIndex].sound.setPage(page)
        }
        return next
    }
}
