import Foundation

/// Kits from the iPad archive, and Kits saved before the catalog followed the device's numbering,
/// list synth knobs under older places and LFO destinations as positions in a menu.
/// An LFO destination whose range is not the device's marks such data, so converting twice changes nothing.
extension RytmKit {
    public var needsUpgrade: Bool {
        tracks.contains(where: \.needsUpgrade) || mfx.needsUpgrade
    }

    /// This Kit in the device's numbering, without the empty places archives list as entries.
    public var current: RytmKit {
        var kit = self
        kit.tracks = kit.tracks.map(\.upgraded)
        kit.mfx = kit.mfx.upgraded
        return kit.withoutPlaceholderMacros()
    }
}

extension RytmTrack {
    var needsUpgrade: Bool {
        sound.lfoPage[short: "DST"].map { $0.maxValue != RytmDestination.none.rawValue } ?? false
    }

    var upgraded: RytmTrack {
        guard needsUpgrade, let destination = sound.lfoPage[short: "DST"] else { return self }
        var track = self
        let source = sound.synthPage
        // Four machine numbers moved. Their old knobs tell such a track apart from an archive's.
        let shorts = source.parameters.map(\.shortName)
        if let moved = Self.moved[track.machineID], shorts == moved.oldShorts { track.machineID = moved.number }
        let machine = track.machine
        track.sound.synthPage = Self.onCatalog(source, machine: machine, trackNumber: track.trackNumber)

        // The menu is: none, the machine's synth knobs, then the same 24 targets for everyone.
        let slots = Self.shownParameters(machine).compactMap(\.slot).sorted()
        let synthCount = min(max(destination.maxValue - 24, 0), 8)
        let synth = slots.count == synthCount ? slots : Array(0..<synthCount)
        let menu = [RytmDestination.none.rawValue] + synth + Array(8...15) + [23, 16, 18, 17, 19, 20, 21, 24, 25, 26, 27, 31, 30, 32, 28, 29]
        track.sound.lfoPage[short: "DST"] = destination.remapped(through: menu, none: RytmDestination.none.rawValue)
        return track
    }

    private static let moved: [Int: (number: Int, oldShorts: [String])] = [
        29: (32, ["TUN", "SWP", "WV1", "DEC", "DET", "WV2", "BAL", "LEV"]),
        30: (29, ["TUN", "SWP", "DEC", "WAV", "SPD", "OF2", "OF3", "LEV"]),
        31: (30, ["TUN", "SWP", "HLD", "DEC", "WAV", "IMP", "PNC", "LEV"]),
        32: (31, ["TUN", "SWP", "BDY", "NOD", "COL", "BUZ", "IMP", "LEV"]),
    ]

    private static func shownParameters(_ machine: RytmMachine) -> [ParameterSpec] {
        // Archives show no sweep depth for the bass tom and no pulse widths for the cowbells.
        let hidden: Set<Int> = switch machine {
        case .btClassic: [3]
        case .cbClassic, .cbMetallic: [4, 5]
        default: []
        }
        return machine.synthParameters.filter { !hidden.contains($0.slot ?? -1) }
    }

    /// Knobs are matched by name where both pages know the same names, else by position.
    private static func onCatalog(_ page: RytmPage, machine: RytmMachine, trackNumber: Int) -> RytmPage {
        var next = RytmPage(kind: .synth, trackNumber: trackNumber, machine: machine)
        next.isLocked = page.isLocked
        let shown = shownParameters(machine)
        let renamed = ["O1 TUN": "TUN", "O2 DET": "DET", "O1 DEC": "DE1", "O2 DEC": "DE2"]
        let named = page.parameters.map { (entry: $0, short: renamed[$0.shortName] ?? $0.shortName) }
        let byName = Set(named.map(\.short)).isSubset(of: Set(next.parameters.map(\.shortName))) || shown.count != page.parameters.count
        let pairs = byName ? named : zip(page.parameters, shown).map { (entry: $0.0, short: $0.1.shortName) }
        for (entry, short) in pairs {
            guard var parameter = next[short: short] else { continue }
            parameter.setClamped(parameter.minValue < 0 && entry.minValue >= 0 ? entry.value - 64 : entry.value)
            parameter.isLocked = entry.isLocked
            next[short: short] = parameter
        }
        return next
    }
}

extension RytmMasterFX {
    private static let noDestination = 37

    var needsUpgrade: Bool { lfoPage[short: "DST"].map { $0.maxValue != Self.noDestination } ?? false }

    var upgraded: RytmMasterFX {
        guard needsUpgrade, let destination = lfoPage[short: "DST"] else { return self }
        var mfx = self
        let menu = [Self.noDestination] + Array(0...8) + Array(10...16) + [18, 19] + Array(21...28)
        mfx.lfoPage[short: "DST"] = destination.remapped(through: menu, none: Self.noDestination)
        return mfx
    }
}

private extension RytmParameter {
    func remapped(through menu: [Int], none: Int) -> RytmParameter {
        var out = self
        out.minValue = 0
        out.maxValue = none
        out.defaultValue = none
        out.value = menu.indices.contains(value) ? menu[value] : none
        return out
    }
}

extension RytmSnapshotBank {
    public var needsUpgrade: Bool { slots.contains { $0?.needsUpgrade ?? false } }

    public var current: RytmSnapshotBank {
        var bank = self
        bank.slots = bank.slots.map { $0?.current }
        return bank
    }
}

extension ElektronProject {
    public var current: ElektronProject {
        var project = self
        project.rytmKits = project.rytmKits.map(\.current)
        return project
    }
}
