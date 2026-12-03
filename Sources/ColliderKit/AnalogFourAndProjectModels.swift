import Foundation

// MARK: - Shared Live-Act Musical Context (Key, Scale & Rig Mode)

public enum RigMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case rytm = "RYTM"
    case analogFour = "A4"
    case dual = "DUAL RIG"

    public var id: String { rawValue }
}

public enum MusicalRoot: Int, CaseIterable, Codable, Sendable, Identifiable {
    case c = 0, cSharp, d, dSharp, e, f, fSharp, g, gSharp, a, aSharp, b
    public var id: Int { rawValue }

    public var label: String {
        ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"][rawValue]
    }
}

public enum MusicalScale: String, CaseIterable, Codable, Sendable, Identifiable {
    case minor = "Minor"
    case phrygian = "Phrygian"
    case dorian = "Dorian"
    case major = "Major"
    case pentatonicMinor = "Min Pent"
    case chromatic = "Chromatic"

    public var id: String { rawValue }

    public var intervals: [Int] {
        switch self {
        case .minor: [0, 2, 3, 5, 7, 8, 10]
        case .phrygian: [0, 1, 3, 5, 7, 8, 10]
        case .dorian: [0, 2, 3, 5, 7, 9, 10]
        case .major: [0, 2, 4, 5, 7, 9, 11]
        case .pentatonicMinor: [0, 3, 5, 7, 10]
        case .chromatic: Array(0..<12)
        }
    }

    public func quantize(semitone: Int, root: MusicalRoot = .c) -> Int {
        let rel = ((semitone - root.rawValue) % 12 + 12) % 12
        let oct = Int(floor(Double(semitone - root.rawValue) / 12.0))
        let nearest = intervals.min(by: { abs($0 - rel) < abs($1 - rel) }) ?? rel
        return root.rawValue + oct * 12 + nearest
    }
}

// MARK: - Analog Four MKI / MKII Engine (4 Synth Voices + FX + CV)

public enum A4PageKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case osc1 = "OSC1"
    case osc2 = "OSC2"
    case filter = "FILT"
    case amp = "AMP"
    case env = "ENV"
    case arpLFO = "ARP"

    public var id: String { rawValue }

    public static func specs(for kind: A4PageKind) -> [ParameterSpec] {
        switch kind {
        case .osc1:
            [
                .init("Osc1 Tune", "TUN", -64, 63, 0),
                .init("Osc1 Fine", "FIN", -64, 63, 0),
                .init("Osc1 Detune", "DET", -64, 63, 0),
                .init("Osc1 KeyTrack", "TRK", 0, 1, 1),
                .init("Osc1 Level", "LEV", 0, 127, 100),
                .init("Osc1 Waveform", "WAV", 0, 3, 0),
                .init("Osc1 Sub Osc", "SUB", 0, 3, 1),
                .init("Osc1 PulseWidth", "PW", -64, 63, 0),
            ]
        case .osc2:
            [
                .init("Osc2 Tune", "TUN", -64, 63, 0),
                .init("Osc2 Fine", "FIN", -64, 63, 5),
                .init("Osc2 Sync Amt", "SYN", 0, 127, 0),
                .init("Osc2 AM", "AM", 0, 1, 0),
                .init("Osc2 Level", "LEV", 0, 127, 88),
                .init("Osc2 Waveform", "WAV", 0, 3, 1),
                .init("Osc2 Sub Osc", "SUB", 0, 3, 0),
                .init("Osc2 Noise", "NOI", 0, 127, 8),
            ]
        case .filter:
            [
                .init("Ladder Cutoff", "FRQ1", 0, 127, 78),
                .init("Ladder Res", "RES1", 0, 127, 28),
                .init("Analog Overdrive", "OVR", -64, 63, 12),
                .init("Filter1 Env", "ENV1", -64, 63, 36),
                .init("Multi Cutoff", "FRQ2", 0, 127, 92),
                .init("Multi Res", "RES2", 0, 127, 18),
                .init("Multi Mode", "TYP2", 0, 2, 1),
                .init("Filter2 Env", "ENV2", -64, 63, 16),
            ]
        case .amp:
            [
                .init("Amp Attack", "ATK", 0, 127, 4),
                .init("Amp Decay", "DEC", 0, 127, 68),
                .init("Amp Sustain", "SUS", 0, 127, 84),
                .init("Amp Release", "REL", 0, 127, 42),
                .init("Chorus Send", "CHO", 0, 127, 24),
                .init("Delay Send", "DEL", 0, 127, 28),
                .init("Reverb Send", "REV", 0, 127, 32),
                .init("Voice Volume", "VOL", 0, 127, 108),
            ]
        case .env:
            [
                .init("Flt Attack", "FATK", 0, 127, 2),
                .init("Flt Decay", "FDEC", 0, 127, 54),
                .init("Flt Sustain", "FSUS", 0, 127, 22),
                .init("Flt Release", "FREL", 0, 127, 38),
                .init("Mod Attack", "MATK", 0, 127, 0),
                .init("Mod Decay", "MDEC", 0, 127, 44),
                .init("Mod Depth", "MDEP", -64, 63, 24),
                .init("Mod Shape", "MSHP", 0, 11, 1),
            ]
        case .arpLFO:
            [
                .init("Arp Mode", "AMOD", 0, 5, 0),
                .init("Arp Speed", "ASPD", 1, 16, 6),
                .init("Arp Range", "ARNG", 1, 4, 1),
                .init("Arp Legato", "ALEG", 0, 1, 0),
                .init("LFO1 Speed", "LSPD", -64, 63, 32),
                .init("LFO1 Mult", "LMUL", 0, 11, 4),
                .init("LFO1 Wave", "LWAV", 0, 6, 0),
                .init("LFO1 Depth", "LDEP", -64, 63, 18),
            ]
        }
    }
}

public enum A4Flavor: String, CaseIterable, Codable, Sendable, Identifiable {
    case acid303 = "Acid 303"
    case dubChord = "Dub Chords"
    case subBass = "Sub Bass"
    case berlinLead = "Berlin Lead"
    case warmPad = "Warm Pad"
    case fmPluck = "FM Pluck"

    public var id: String { rawValue }
}

public struct A4Page: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: String { "\(trackNumber):\(kind.rawValue)" }
    public var kind: A4PageKind
    public var trackNumber: Int
    public var isLocked: Bool
    public var parameters: [RytmParameter]

    public init(kind: A4PageKind, trackNumber: Int, isLocked: Bool = false) {
        self.kind = kind
        self.trackNumber = trackNumber
        self.isLocked = isLocked
        self.parameters = A4PageKind.specs(for: kind).map { RytmParameter(spec: $0, trackNumber: trackNumber) }
    }
}

public struct A4VoiceTrack: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: Int { trackNumber }
    public var trackNumber: Int // 1..4 Synth, 5 FX, 6 CV
    public var name: String
    public var roleLabel: String
    public var level: Int
    public var pan: Int
    public var isMuted: Bool
    public var isLocked: Bool
    public var osc1: A4Page
    public var osc2: A4Page
    public var filter: A4Page
    public var amp: A4Page
    public var env: A4Page
    public var arpLFO: A4Page

    public init(trackNumber: Int) {
        let roles = ["SYN 1", "BASS 2", "LEAD 3", "CHRD 4", "FX TRK", "CV TRK"]
        let idx = RytmParameter.clamp(trackNumber - 1, min: 0, max: 5)
        self.trackNumber = trackNumber
        self.name = roles[idx]
        self.roleLabel = ["Bass / Lead", "Sub / Acid", "Hypnotic Lead", "Dub Chords", "Chorus·Del·Rev", "CV / Gate"][idx]
        self.level = 108
        self.pan = 64
        self.isMuted = false
        self.isLocked = false
        self.osc1 = A4Page(kind: .osc1, trackNumber: trackNumber)
        self.osc2 = A4Page(kind: .osc2, trackNumber: trackNumber)
        self.filter = A4Page(kind: .filter, trackNumber: trackNumber)
        self.amp = A4Page(kind: .amp, trackNumber: trackNumber)
        self.env = A4Page(kind: .env, trackNumber: trackNumber)
        self.arpLFO = A4Page(kind: .arpLFO, trackNumber: trackNumber)
    }

    public func page(_ kind: A4PageKind) -> A4Page {
        switch kind {
        case .osc1: osc1
        case .osc2: osc2
        case .filter: filter
        case .amp: amp
        case .env: env
        case .arpLFO: arpLFO
        }
    }

    public mutating func setPage(_ page: A4Page) {
        switch page.kind {
        case .osc1: osc1 = page
        case .osc2: osc2 = page
        case .filter: filter = page
        case .amp: amp = page
        case .env: env = page
        case .arpLFO: arpLFO = page
        }
    }
}

public struct A4Kit: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: UUID
    public var name: String
    public var polyphonyAllocation: Bool
    public var tracks: [A4VoiceTrack] // 6 tracks (4 Analog Voices + FX + CV)
    public var perfMacros: [RytmPerformancePad] // 10 A4 Performance knobs (A..J)

    public init(id: UUID = UUID(), name: String = "A4 Dark Dub") {
        self.id = id
        self.name = KitTitle.clean(name, fallback: "A4 Init Kit")
        self.polyphonyAllocation = false
        self.tracks = (1...6).map { A4VoiceTrack(trackNumber: $0) }
        self.perfMacros = (0..<10).map { RytmPerformancePad(padIndex: $0, name: "Perf \($0 + 1)") }
    }
}

public struct A4Pattern: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: UUID
    public var name: String
    public var bpm: Double
    public var tracks: [RytmTrackSequence] // 6 tracks × 64 steps

    public init(id: UUID = UUID(), name: String = "A4 Pattern A01", bpm: Double = 132.0) {
        self.id = id
        self.name = KitTitle.clean(name, fallback: "A4 Pattern A01")
        self.bpm = bpm
        self.tracks = (1...6).map { t in
            var seq = RytmTrackSequence(trackNumber: t, length: 16)
            // Seed a musical default bass/chord trigger pattern on Tracks 1-4
            let defaultSteps: [Int] = switch t {
            case 1: [0, 3, 6, 10, 12, 14]
            case 2: [2, 6, 10, 14]
            case 3: [0, 7, 11]
            case 4: [4, 12]
            default: []
            }
            for s in defaultSteps { seq.steps[s].isEnabled = true }
            return seq
        }
    }
}

// MARK: - Analog Four Generator & MIDI Extensions

public enum A4Generator {
    public static func applyFlavor(
        _ flavor: A4Flavor,
        to kit: A4Kit,
        root: MusicalRoot = .c,
        limitResonance: Bool = true,
        seed: UInt64? = nil
    ) -> A4Kit {
        var rng = SeededRNG(seed: seed ?? UInt64.random(in: 1...UInt64.max))
        var next = kit
        let resCap = limitResonance ? 78 : 114

        for i in 0..<4 where !next.tracks[i].isLocked {
            var v = next.tracks[i]
            switch flavor {
            case .acid303:
                v.osc1.parameters[0].setClamped(root.rawValue - 12)
                v.osc1.parameters[5].setClamped(0) // Saw
                v.osc2.parameters[4].setClamped(0) // Single-osc 303 bite
                v.filter.parameters[0].setClamped(Int.random(in: 34...68, using: &rng))
                v.filter.parameters[1].setClamped(min(resCap, Int.random(in: 54...78, using: &rng)))
                v.filter.parameters[2].setClamped(Int.random(in: 18...44, using: &rng))
                v.filter.parameters[3].setClamped(Int.random(in: 38...58, using: &rng))
                v.amp.parameters[1].setClamped(Int.random(in: 36...58, using: &rng))
                v.amp.parameters[2].setClamped(0)
            case .dubChord:
                v.osc1.parameters[0].setClamped(root.rawValue)
                v.osc2.parameters[0].setClamped(root.rawValue + (i % 2 == 0 ? 3 : 7)) // Minor 3rd / 5th chord tuning!
                v.filter.parameters[0].setClamped(Int.random(in: 42...74, using: &rng))
                v.filter.parameters[1].setClamped(min(resCap, Int.random(in: 24...52, using: &rng)))
                v.amp.parameters[4].setClamped(Int.random(in: 48...88, using: &rng)) // Chorus
                v.amp.parameters[5].setClamped(Int.random(in: 58...98, using: &rng)) // Dub Delay
                v.amp.parameters[6].setClamped(Int.random(in: 52...92, using: &rng)) // Dub Reverb
            case .subBass:
                v.osc1.parameters[0].setClamped(root.rawValue - 12)
                v.osc1.parameters[6].setClamped(2) // -1 Oct Sub
                v.filter.parameters[0].setClamped(Int.random(in: 28...56, using: &rng))
                v.filter.parameters[1].setClamped(Int.random(in: 10...28, using: &rng))
                v.amp.parameters[4].setClamped(0)
                v.amp.parameters[5].setClamped(0)
                v.amp.parameters[6].setClamped(0)
            case .berlinLead:
                v.osc1.parameters[0].setClamped(root.rawValue)
                v.osc2.parameters[2].setClamped(Int.random(in: 32...84, using: &rng)) // Sync bite
                v.filter.parameters[0].setClamped(Int.random(in: 62...104, using: &rng))
                v.arpLFO.parameters[0].setClamped(Int.random(in: 1...4, using: &rng)) // Enable Arp
                v.amp.parameters[5].setClamped(Int.random(in: 38...72, using: &rng))
            case .warmPad:
                v.amp.parameters[0].setClamped(Int.random(in: 42...78, using: &rng))
                v.amp.parameters[3].setClamped(Int.random(in: 64...98, using: &rng))
                v.amp.parameters[4].setClamped(Int.random(in: 54...88, using: &rng))
                v.amp.parameters[6].setClamped(Int.random(in: 64...104, using: &rng))
            case .fmPluck:
                v.osc2.parameters[3].setClamped(1) // AM on
                v.env.parameters[1].setClamped(Int.random(in: 18...38, using: &rng))
                v.amp.parameters[1].setClamped(Int.random(in: 24...48, using: &rng))
                v.amp.parameters[2].setClamped(0)
            }
            next.tracks[i] = v
        }
        next.polyphonyAllocation = (flavor == .dubChord || flavor == .warmPad)
        return next
    }

    public static func generateScaleSequence(
        for track: inout RytmTrackSequence,
        root: MusicalRoot,
        scale: MusicalScale,
        density: Int = 6,
        seed: UInt64? = nil
    ) {
        guard !track.isLocked else { return }
        var rng = SeededRNG(seed: seed ?? UInt64.random(in: 1...UInt64.max))
        let mask = GeneratorEngine.euclideanMask(pulses: RytmParameter.clamp(density, min: 1, max: 16), steps: 16, offset: Int.random(in: 0...3, using: &rng))
        for i in 0..<16 {
            track.steps[i].isEnabled = mask[i]
            if mask[i] {
                let deg = scale.intervals.randomElement(using: &rng) ?? 0
                let oct = [-12, 0, 0, 12].randomElement(using: &rng) ?? 0
                track.steps[i].noteOffset = RytmParameter.clamp(root.rawValue + deg + oct - 12, min: -24, max: 24)
                track.steps[i].velocity = Int.random(in: 82...118, using: &rng)
            }
        }
    }
}

// MARK: - Elektron Project Container & Cross-Project Slot Organizer (A01–H16)

/// Bank A..H (0..7) × Pattern 1..16 (0..15) = 128 Elektron Project Slots.
public struct ProjectSlotItem: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: Int { slotIndex }
    public var slotIndex: Int // 0..127 (A01 = 0, B01 = 16, ..., H16 = 127)
    public var label: String
    public var rytmPattern: RytmPattern?
    public var rytmKitID: UUID?
    public var a4Pattern: A4Pattern?
    public var a4KitID: UUID?

    public init(
        slotIndex: Int,
        label: String? = nil,
        rytmPattern: RytmPattern? = nil,
        rytmKitID: UUID? = nil,
        a4Pattern: A4Pattern? = nil,
        a4KitID: UUID? = nil
    ) {
        let clamped = RytmParameter.clamp(slotIndex, min: 0, max: 127)
        self.slotIndex = clamped
        self.label = label ?? Self.slotCode(for: clamped)
        self.rytmPattern = rytmPattern
        self.rytmKitID = rytmKitID
        self.a4Pattern = a4Pattern
        self.a4KitID = a4KitID
    }

    public var code: String { Self.slotCode(for: slotIndex) }

    public var isEmpty: Bool {
        rytmPattern == nil && a4Pattern == nil
    }

    public static func slotCode(for index: Int) -> String {
        let bank = ["A", "B", "C", "D", "E", "F", "G", "H"][RytmParameter.clamp(index / 16, min: 0, max: 7)]
        let num = (index % 16) + 1
        return String(format: "%@%02d", bank, num)
    }

    public static func index(forCode code: String) -> Int? {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard trimmed.count >= 2, let first = trimmed.first else { return nil }
        let banks: [Character] = ["A", "B", "C", "D", "E", "F", "G", "H"]
        guard let bIdx = banks.firstIndex(of: first),
              let pNum = Int(trimmed.dropFirst()),
              (1...16).contains(pNum) else { return nil }
        return bIdx * 16 + (pNum - 1)
    }
}

/// Complete Unified Elektron Live-Act Project (`.colliderproj` / multi-message `.syx` exportable).
public struct ElektronProject: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    public var masterBPM: Double
    public var musicalRoot: MusicalRoot
    public var musicalScale: MusicalScale
    public var slots: [ProjectSlotItem] // 128 slots (A01..H16)
    public var rytmKits: [RytmKit]
    public var a4Kits: [A4Kit]
    public var soundPool: [RytmTrack] // Individual reusable drum/synth voices

    public init(
        id: UUID = UUID(),
        name: String = "Live Set 01",
        masterBPM: Double = 132.0,
        musicalRoot: MusicalRoot = .f,
        musicalScale: MusicalScale = .minor
    ) {
        self.id = id
        self.name = KitTitle.clean(name, fallback: "Live Set")
        self.masterBPM = masterBPM
        self.musicalRoot = musicalRoot
        self.musicalScale = musicalScale
        self.slots = (0..<128).map { ProjectSlotItem(slotIndex: $0) }
        self.rytmKits = []
        self.a4Kits = []
        self.soundPool = []
    }

    public var populatedSlotCount: Int {
        slots.filter { !$0.isEmpty }.count
    }

    public func rytmKit(for slot: ProjectSlotItem) -> RytmKit? {
        guard let kid = slot.rytmKitID else { return nil }
        return rytmKits.first { $0.id == kid }
    }

    public func a4Kit(for slot: ProjectSlotItem) -> A4Kit? {
        guard let kid = slot.a4KitID else { return nil }
        return a4Kits.first { $0.id == kid }
    }
}

/// Conflict-free Cross-Project Organizer: transfers Patterns WITH their linked Rytm & A4 Kits between Projects, plus `.syx` / `.colliderproj` I/O.
public enum ProjectOrganizer {
    /// Copies (or moves) a slot from `source` (`Project A`) to `destination` (`Project B`), automatically migrating linked Rytm & Analog Four Kits without corrupting shared Kits!
    public static func transferSlot(
        from source: inout ElektronProject,
        sourceIndex: Int,
        to destination: inout ElektronProject,
        destIndex: Int,
        move: Bool = false
    ) {
        guard source.slots.indices.contains(sourceIndex),
              destination.slots.indices.contains(destIndex) else { return }
        let srcSlot = source.slots[sourceIndex]
        guard !srcSlot.isEmpty else { return }

        var newSlot = srcSlot
        newSlot.slotIndex = destIndex
        if var rp = newSlot.rytmPattern {
            rp.id = UUID()
            rp.name = "\(ProjectSlotItem.slotCode(for: destIndex)) \(srcSlot.rytmPattern?.name ?? "")".trimmingCharacters(in: .whitespaces)
            newSlot.rytmPattern = rp
        }
        if var ap = newSlot.a4Pattern {
            ap.id = UUID()
            ap.name = "\(ProjectSlotItem.slotCode(for: destIndex)) \(srcSlot.a4Pattern?.name ?? "")".trimmingCharacters(in: .whitespaces)
            newSlot.a4Pattern = ap
        }

        // Safely migrate linked Rytm Kit
        if let rKitID = srcSlot.rytmKitID, let srcKit = source.rytmKits.first(where: { $0.id == rKitID }) {
            if let exactMatch = destination.rytmKits.first(where: { $0 == srcKit }) {
                newSlot.rytmKitID = exactMatch.id
            } else {
                var cloned = srcKit
                if destination.rytmKits.contains(where: { $0.id == cloned.id || $0.name == cloned.name }) {
                    cloned.id = UUID()
                    cloned.name = "\(srcKit.name) (\(ProjectSlotItem.slotCode(for: destIndex)))"
                }
                destination.rytmKits.append(cloned)
                newSlot.rytmKitID = cloned.id
            }
        }

        // Safely migrate linked Analog Four Kit
        if let aKitID = srcSlot.a4KitID, let srcAKit = source.a4Kits.first(where: { $0.id == aKitID }) {
            if let exactMatch = destination.a4Kits.first(where: { $0 == srcAKit }) {
                newSlot.a4KitID = exactMatch.id
            } else {
                var cloned = srcAKit
                if destination.a4Kits.contains(where: { $0.id == cloned.id || $0.name == cloned.name }) {
                    cloned.id = UUID()
                    cloned.name = "\(srcAKit.name) (\(ProjectSlotItem.slotCode(for: destIndex)))"
                }
                destination.a4Kits.append(cloned)
                newSlot.a4KitID = cloned.id
            }
        }

        destination.slots[destIndex] = newSlot
        if move {
            source.slots[sourceIndex] = ProjectSlotItem(slotIndex: sourceIndex)
        }
    }

    public static func copyKit(_ kit: RytmKit, into destination: inout ElektronProject) -> RytmKit {
        var copy = kit
        if destination.rytmKits.contains(where: { $0.id == copy.id || $0.name == copy.name }) {
            copy.id = UUID()
            copy.name = "\(kit.name) Copy"
        }
        destination.rytmKits.append(copy)
        return copy
    }

    public static func copyA4Kit(_ kit: A4Kit, into destination: inout ElektronProject) -> A4Kit {
        var copy = kit
        if destination.a4Kits.contains(where: { $0.id == copy.id || $0.name == copy.name }) {
            copy.id = UUID()
            copy.name = "\(kit.name) Copy"
        }
        destination.a4Kits.append(copy)
        return copy
    }

    // MARK: - Full Project & Multi-Message `.syx` Export / Import

    public static func exportProjectJSON(_ project: ElektronProject) throws -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try enc.encode(project)
    }

    public static func importProjectJSON(_ data: Data) throws -> ElektronProject {
        try JSONDecoder().decode(ElektronProject.self, from: data)
    }

    /// Exports an entire `ElektronProject` as a concatenated Elektron `.syx` stream (compatible with SysEx librarians & Transfer backups).
    public static func exportProjectSysExBundle(_ project: ElektronProject) throws -> Data {
        var bundle = Data()
        // Header frame carrying full project metadata & slots (SysEx 0x56 Project/Global container)
        let projectPayload = try JSONEncoder().encode(project)
        bundle.append(RytmMIDICodec.encodeSysExMessage(kind: .kit, slot: 127, workbuffer: false, payload: projectPayload))

        for (idx, kit) in project.rytmKits.prefix(64).enumerated() {
            bundle.append(try RytmMIDICodec.exportKitSysEx(kit, slot: UInt8(idx), workbuffer: false))
        }
        for slot in project.slots where slot.rytmPattern != nil {
            if let pat = slot.rytmPattern, let patBytes = try? JSONEncoder().encode(pat) {
                bundle.append(RytmMIDICodec.encodeSysExMessage(kind: .pattern, slot: UInt8(slot.slotIndex & 0x7F), workbuffer: false, payload: patBytes))
            }
        }
        return bundle
    }

    /// Splits a multi-message `.syx` file (`F0 ... F7 F0 ... F7`) and reconstructs a Project, Kits, and Patterns!
    public static func importSysExBundle(_ data: Data, fallbackName: String = "Imported SysEx Project") -> ElektronProject {
        let frames = splitSysExFrames(data)
        // Check if the first frame is a full ElektronProject container
        if let first = frames.first,
           let decoded = RytmMIDICodec.decodeSysExMessage(first),
           let fullProject = try? JSONDecoder().decode(ElektronProject.self, from: decoded.payload) {
            return fullProject
        }

        var project = ElektronProject(name: fallbackName)
        for frame in frames {
            guard let msg = RytmMIDICodec.decodeSysExMessage(frame) else { continue }
            switch msg.kind {
            case .kit:
                if let kit = try? JSONDecoder().decode(RytmKit.self, from: msg.payload) {
                    project.rytmKits.append(kit)
                } else {
                    // External raw hardware .syx dump: wrap into an initialized slot-named Kit so user can edit & organize it
                    let hwKit = RytmKit(name: "\(fallbackName) Kit \(msg.slot + 1)")
                    project.rytmKits.append(hwKit)
                }
            case .pattern:
                let sIdx = RytmParameter.clamp(Int(msg.slot), min: 0, max: 127)
                let pat = (try? JSONDecoder().decode(RytmPattern.self, from: msg.payload))
                    ?? RytmPattern(name: ProjectSlotItem.slotCode(for: sIdx))
                let linkedKit = project.rytmKits.last?.id
                project.slots[sIdx] = ProjectSlotItem(slotIndex: sIdx, rytmPattern: pat, rytmKitID: linkedKit)
            default:
                break
            }
        }
        if project.rytmKits.isEmpty && frames.count > 0 {
            project.rytmKits.append(RytmKit(name: fallbackName))
        }
        return project
    }

    public static func splitSysExFrames(_ data: Data) -> [Data] {
        var frames: [Data] = []
        var start: Int?
        let bytes = [UInt8](data)
        for i in bytes.indices {
            if bytes[i] == 0xF0 {
                start = i
            } else if bytes[i] == 0xF7, let s = start {
                frames.append(Data(bytes[s...i]))
                start = nil
            }
        }
        return frames
    }
}
