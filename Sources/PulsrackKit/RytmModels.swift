import Foundation

/// A single controllable Rytm parameter with min/max/default bounds and lock guardrail.
public struct RytmParameter: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: String { "\(trackNumber):\(name):\(shortName)" }
    public var name: String
    public var shortName: String
    public var value: Int
    public var defaultValue: Int
    public var minValue: Int
    public var maxValue: Int
    public var isLocked: Bool
    public var trackNumber: Int

    public init(spec: ParameterSpec, trackNumber: Int, value: Int? = nil, isLocked: Bool = false) {
        self.name = spec.name
        self.shortName = spec.shortName
        self.defaultValue = spec.defaultValue
        self.minValue = spec.minValue
        self.maxValue = spec.maxValue
        self.value = Self.clamp(value ?? spec.defaultValue, min: spec.minValue, max: spec.maxValue)
        self.isLocked = isLocked
        self.trackNumber = trackNumber
    }

    public init(
        name: String,
        shortName: String,
        value: Int,
        defaultValue: Int,
        minValue: Int,
        maxValue: Int,
        isLocked: Bool = false,
        trackNumber: Int
    ) {
        self.name = name
        self.shortName = shortName
        self.defaultValue = defaultValue
        self.minValue = minValue
        self.maxValue = maxValue
        self.value = Self.clamp(value, min: minValue, max: maxValue)
        self.isLocked = isLocked
        self.trackNumber = trackNumber
    }

    public mutating func setClamped(_ newValue: Int) {
        value = Self.clamp(newValue, min: minValue, max: maxValue)
    }

    public mutating func resetToDefault() {
        value = defaultValue
    }

    public var normalized: Double {
        let span = Double(maxValue - minValue)
        guard span > 0 else { return 0 }
        return Double(value - minValue) / span
    }

    public mutating func setNormalized(_ t: Double) {
        let clampedT = min(max(t, 0), 1)
        let raw = Double(minValue) + clampedT * Double(maxValue - minValue)
        setClamped(Int(raw.rounded()))
    }

    public var isBipolar: Bool { minValue < 0 }

    public var formattedValue: String {
        if minValue == 0 && maxValue == 1 {
            return value == 0 ? "OFF" : "ON"
        }
        if isBipolar && value > 0 {
            return "+\(value)"
        }
        return "\(value)"
    }

    public static func clamp(_ v: Int, min lo: Int, max hi: Int) -> Int {
        Swift.min(Swift.max(v, lo), hi)
    }
}

/// A parameter page (`Trig`, `Synth`, `Sample`, `Filter`, `Amp`, `LFO`, or FX page).
public struct RytmPage: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: String { "\(trackNumber):\(kind.rawValue)" }
    public var kind: RytmPageKind
    public var trackNumber: Int
    public var isLocked: Bool
    public var parameters: [RytmParameter]

    public init(kind: RytmPageKind, trackNumber: Int, machine: RytmMachine = .bdHard, isLocked: Bool = false) {
        self.kind = kind
        self.trackNumber = trackNumber
        self.isLocked = isLocked
        self.parameters = RytmPageKind.specs(for: kind, machine: machine).map {
            RytmParameter(spec: $0, trackNumber: trackNumber)
        }
    }

    public init(kind: RytmPageKind, trackNumber: Int, isLocked: Bool, parameters: [RytmParameter]) {
        self.kind = kind
        self.trackNumber = trackNumber
        self.isLocked = isLocked
        self.parameters = parameters
    }

    public subscript(short code: String) -> RytmParameter? {
        get { parameters.first { $0.shortName == code } }
        set {
            guard let newValue, let idx = parameters.firstIndex(where: { $0.shortName == code }) else { return }
            parameters[idx] = newValue
        }
    }
}

/// Track retrig settings (`RYTMRetrig`).
public struct RytmRetrig: Codable, Sendable, Equatable, Hashable {
    /// Device order: index 9 is 1/16.
    public static let rateLabels = [
        "1/1", "1/2", "1/3", "1/4", "1/5", "1/6", "1/8", "1/10", "1/12", "1/16",
        "1/20", "1/24", "1/32", "1/40", "1/48", "1/64", "1/80",
    ]

    /// The rate `times` as fast: the table's note value closest to it, one place at least where there is one.
    public static func rate(_ index: Int, times: Double) -> Int {
        let values = rateLabels.map { Double($0.dropFirst(2)) ?? 1 }
        let from = min(max(index, 0), values.count - 1)
        let wanted = values[from] * times
        let side = values.indices.filter { times > 1 ? $0 > from : $0 < from }
        return side.min { abs(values[$0] - wanted) < abs(values[$1] - wanted) } ?? from
    }

    public var isLocked: Bool
    public var rate: Int
    public var length: Int
    public var velocityCurve: Int
    public var alwaysOn: Bool

    public init(
        isLocked: Bool = false,
        rate: Int = 9,
        length: Int = 46,
        velocityCurve: Int = 0,
        alwaysOn: Bool = false
    ) {
        self.isLocked = isLocked
        self.rate = RytmParameter.clamp(rate, min: 0, max: 16)
        self.length = RytmParameter.clamp(length, min: 0, max: 127)
        self.velocityCurve = RytmParameter.clamp(velocityCurve, min: -128, max: 127)
        self.alwaysOn = alwaysOn
    }

    public var rateLabel: String {
        Self.rateLabels[RytmParameter.clamp(rate, min: 0, max: Self.rateLabels.count - 1)]
    }
}

/// Velocity or Aftertouch modulation assignment (`RYTMVelocityMod` / `RYTMAfterTouchMod`).
public struct RytmModSlot: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: Int
    public var destinationCode: Int
    public var amount: Int
    public var isLocked: Bool

    public init(id: Int, destinationCode: Int = RytmDestination.none.rawValue, amount: Int = 0, isLocked: Bool = false) {
        self.id = id
        self.destinationCode = destinationCode
        self.amount = RytmParameter.clamp(amount, min: -128, max: 127)
        self.isLocked = isLocked
    }

    public var destination: RytmDestination {
        get { RytmDestination(rawValue: destinationCode) ?? .none }
        set { destinationCode = newValue.rawValue }
    }
}

/// Voice synthesis + sample + filter + amp + LFO sound state (`RYTMSound`).
public struct RytmSound: Codable, Sendable, Equatable, Hashable {
    public var name: String
    public var trackNumber: Int
    public var isLocked: Bool
    public var trigPage: RytmPage
    public var synthPage: RytmPage
    public var samplePage: RytmPage
    public var filterPage: RytmPage
    public var ampPage: RytmPage
    public var lfoPage: RytmPage
    public var chromaticMode: Int
    public var envelopeReset: Bool
    public var velocityToVolume: Bool
    public var legacyFXSend: Bool

    public init(trackNumber: Int, machine: RytmMachine, name: String? = nil) {
        self.name = name ?? "\(machine.shortCode) \(trackNumber)"
        self.trackNumber = trackNumber
        self.isLocked = false
        self.trigPage = RytmPage(kind: .trig, trackNumber: trackNumber, machine: machine)
        self.synthPage = RytmPage(kind: .synth, trackNumber: trackNumber, machine: machine)
        self.samplePage = RytmPage(kind: .sample, trackNumber: trackNumber, machine: machine)
        self.filterPage = RytmPage(kind: .filter, trackNumber: trackNumber, machine: machine)
        self.ampPage = RytmPage(kind: .amp, trackNumber: trackNumber, machine: machine)
        self.lfoPage = RytmPage(kind: .lfo, trackNumber: trackNumber, machine: machine)
        self.chromaticMode = 3
        self.envelopeReset = true
        self.velocityToVolume = true
        self.legacyFXSend = false
    }

    public mutating func setPage(_ page: RytmPage) {
        switch page.kind {
        case .trig: trigPage = page
        case .synth: synthPage = page
        case .sample: samplePage = page
        case .filter: filterPage = page
        case .amp: ampPage = page
        case .lfo: lfoPage = page
        default: break
        }
    }

    public func page(for kind: RytmPageKind) -> RytmPage? {
        switch kind {
        case .trig: trigPage
        case .synth: synthPage
        case .sample: samplePage
        case .filter: filterPage
        case .amp: ampPage
        case .lfo: lfoPage
        default: nil
        }
    }
}

/// Complete Analog Rytm drum track (`1...12`).
public struct RytmTrack: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: Int { trackNumber }
    public var trackNumber: Int
    public var name: String
    public var isLocked: Bool
    public var level: Int
    public var isMuted: Bool
    public var isSoloed: Bool
    public var machineID: Int
    public var sound: RytmSound
    public var retrig: RytmRetrig
    public var velocityMods: [RytmModSlot]
    public var aftertouchMods: [RytmModSlot]

    public init(role: RytmTrackRole, machine: RytmMachine? = nil) {
        let chosen = machine ?? role.defaultMachine
        self.trackNumber = role.rawValue
        self.name = role.code
        self.isLocked = false
        self.level = 110
        self.isMuted = false
        self.isSoloed = false
        self.machineID = chosen.rawValue
        self.sound = RytmSound(trackNumber: role.rawValue, machine: chosen, name: "\(role.code) \(chosen.shortCode)")
        self.retrig = RytmRetrig()
        self.velocityMods = (0..<4).map { RytmModSlot(id: $0) }
        self.aftertouchMods = (0..<4).map { RytmModSlot(id: $0) }
    }

    public var role: RytmTrackRole {
        RytmTrackRole(rawValue: trackNumber) ?? .bd
    }

    public var machine: RytmMachine {
        get { RytmMachine(rawValue: machineID) ?? role.defaultMachine }
        set {
            guard role.allowedMachines.contains(newValue) else { return }
            let wasSynthLocked = sound.synthPage.isLocked
            machineID = newValue.rawValue
            sound.synthPage = RytmPage(kind: .synth, trackNumber: trackNumber, machine: newValue, isLocked: wasSynthLocked)
        }
    }
}

/// Master FX track (`trackNumber = 13`: Delay, Reverb, Distortion, Compressor, FX LFO).
public struct RytmMasterFX: Codable, Sendable, Equatable, Hashable {
    public var name: String
    public var isLocked: Bool
    public var level: Int
    public var delayPage: RytmPage
    public var reverbPage: RytmPage
    public var distortionPage: RytmPage
    public var compressorPage: RytmPage
    public var lfoPage: RytmPage

    public init(name: String = "MASTER FX") {
        self.name = name
        self.isLocked = false
        self.level = 110
        self.delayPage = RytmPage(kind: .delay, trackNumber: 13)
        self.reverbPage = RytmPage(kind: .reverb, trackNumber: 13)
        self.distortionPage = RytmPage(kind: .distortion, trackNumber: 13)
        self.compressorPage = RytmPage(kind: .compressor, trackNumber: 13)
        self.lfoPage = RytmPage(kind: .fxLFO, trackNumber: 13)
    }

    public func page(for kind: RytmPageKind) -> RytmPage? {
        switch kind {
        case .delay: delayPage
        case .reverb: reverbPage
        case .distortion: distortionPage
        case .compressor: compressorPage
        case .fxLFO: lfoPage
        default: nil
        }
    }

    public mutating func setPage(_ page: RytmPage) {
        switch page.kind {
        case .delay: delayPage = page
        case .reverb: reverbPage = page
        case .distortion: distortionPage = page
        case .compressor: compressorPage = page
        case .fxLFO: lfoPage = page
        default: break
        }
    }
}

/// Single parameter lock or bipolar offset inside a Scene or Performance pad (`RYTMSceneEntry` / `RYTMPerformanceEntry`).
public struct RytmMacroEntry: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: UUID = UUID()
    public var trackIndex: Int // 0..11, or 255 when unassigned
    public var destinationCode: Int // RytmDestination.rawValue, or 255 when unassigned
    public var value: Int // 0..127 for Scene lock; -128..127 bipolar delta for Performance
    public var isLocked: Bool

    public init(trackIndex: Int = 255, destinationCode: Int = 255, value: Int = 0, isLocked: Bool = false) {
        self.trackIndex = trackIndex
        self.destinationCode = destinationCode
        self.value = value
        self.isLocked = isLocked
    }

    public var isAssigned: Bool {
        trackIndex >= 0 && trackIndex < 12 && destinationCode != 255 && destinationCode != RytmDestination.none.rawValue
    }

    public var destination: RytmDestination {
        RytmDestination(rawValue: destinationCode) ?? .none
    }
}

/// One of 12 Scene pads (`S1`–`S12`) with per-pad Lock protection.
public struct RytmScenePad: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: Int { padIndex }
    public var padIndex: Int
    public var name: String
    public var isLocked: Bool
    public var entries: [RytmMacroEntry]

    public init(padIndex: Int, name: String? = nil, isLocked: Bool = false, entries: [RytmMacroEntry] = []) {
        self.padIndex = padIndex
        self.name = name ?? "Scene \(padIndex + 1)"
        self.isLocked = isLocked
        self.entries = entries
    }

    public var assignedCount: Int { entries.filter(\.isAssigned).count }
}

/// One of 12 Performance macro pads (`P1`–`P12`) with live macro depth (`0...127`) and per-pad Lock protection.
public struct RytmPerformancePad: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: Int { padIndex }
    public var padIndex: Int
    public var name: String
    public var isLocked: Bool
    public var depth: Int // 0..127 live macro slider
    public var entries: [RytmMacroEntry]

    public init(padIndex: Int, name: String? = nil, isLocked: Bool = false, depth: Int = 0, entries: [RytmMacroEntry] = []) {
        self.padIndex = padIndex
        self.name = name ?? "Perf \(padIndex + 1)"
        self.isLocked = isLocked
        self.depth = RytmParameter.clamp(depth, min: 0, max: 127)
        self.entries = entries
    }

    public var assignedCount: Int { entries.filter(\.isAssigned).count }
}

/// Complete Analog Rytm Kit (`RYTMKit`).
public struct RytmKit: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: UUID
    public var name: String
    public var isLocked: Bool
    public var tracks: [RytmTrack]
    public var mfx: RytmMasterFX
    public var activeSceneIndex: Int? // 0..11 or nil
    public var scenes: [RytmScenePad]
    public var performances: [RytmPerformancePad]

    public init(id: UUID = UUID(), name: String = "Init Kit") {
        self.id = id
        self.name = KitTitle.clean(name)
        self.isLocked = false
        self.tracks = RytmTrackRole.allCases.map { RytmTrack(role: $0) }
        self.mfx = RytmMasterFX()
        self.activeSceneIndex = nil
        self.scenes = (0..<12).map { RytmScenePad(padIndex: $0) }
        self.performances = (0..<12).map { RytmPerformancePad(padIndex: $0) }
    }

    /// Summary badge string (e.g. "BDHD · SDCL · DVCO") for sidebar display.
    public var machineSummary: String {
        let codes = tracks.prefix(4).map { $0.machine.shortCode }
        return codes.joined(separator: " · ")
    }
}

/// A 12-slot Snapshot Bank (`Kit Snapshots` in Pulsrack) supporting A/B continuous morphing.
public struct RytmSnapshotBank: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: UUID
    public var name: String
    public var slots: [RytmKit?]
    public var slotA: Int
    public var slotB: Int

    public init(id: UUID = UUID(), name: String = "Snapshot Bank", slots: [RytmKit?] = Array(repeating: nil, count: 12)) {
        self.id = id
        self.name = KitTitle.clean(name, fallback: "Snapshot Bank")
        var normalized = Array(slots.prefix(12))
        while normalized.count < 12 { normalized.append(nil) }
        self.slots = normalized
        self.slotA = 0
        self.slotB = 1
    }

    public var occupiedCount: Int { slots.compactMap { $0 }.count }
}

/// Step-level P-lock override on a Trig.
public struct RytmStepPLock: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: Int { destinationCode }
    public var destinationCode: Int
    public var value: Int

    public init(destinationCode: Int, value: Int) {
        self.destinationCode = destinationCode
        self.value = value
    }

    public var destination: RytmDestination {
        RytmDestination(rawValue: destinationCode) ?? .none
    }
}

/// A single step (`0...63`) on a Track sequence.
public struct RytmStepTrig: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: Int { stepIndex }
    public var stepIndex: Int
    public var isEnabled: Bool
    public var isAccent: Bool
    public var noteOffset: Int // -24...24
    public var velocity: Int // 1...127
    public var length: Int // 1...127
    public var microtiming: Int // -23...23
    public var retrigEnabled: Bool
    public var retrigRate: Int // 0...16
    public var condition: TrigCondition
    public var pLocks: [RytmStepPLock]

    public init(
        stepIndex: Int,
        isEnabled: Bool = false,
        isAccent: Bool = false,
        noteOffset: Int = 0,
        velocity: Int = 100,
        length: Int = 14,
        microtiming: Int = 0,
        retrigEnabled: Bool = false,
        retrigRate: Int = 9,
        condition: TrigCondition = .always,
        pLocks: [RytmStepPLock] = []
    ) {
        self.stepIndex = stepIndex
        self.isEnabled = isEnabled
        self.isAccent = isAccent
        self.noteOffset = RytmParameter.clamp(noteOffset, min: -24, max: 24)
        self.velocity = RytmParameter.clamp(velocity, min: 1, max: 127)
        self.length = RytmParameter.clamp(length, min: 1, max: 127)
        self.microtiming = RytmParameter.clamp(microtiming, min: -23, max: 23)
        self.retrigEnabled = retrigEnabled
        self.retrigRate = RytmParameter.clamp(retrigRate, min: 0, max: 16)
        self.condition = condition
        self.pLocks = pLocks
    }
}

/// Up to 64-step sequence for one Track, including OS 1.70 Euclidean parameters.
public struct RytmTrackSequence: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: Int { trackNumber }
    public var trackNumber: Int
    public var length: Int // 1...64
    public var isLocked: Bool
    public var euclideanEnabled: Bool
    public var euclideanPulses: Int // 0...64
    public var euclideanSteps: Int // 1...64
    public var euclideanOffset: Int // 0...63
    public var steps: [RytmStepTrig]
    /// Optional so Patterns saved before it existed still decode.
    public var speed: TrackSpeed?

    public init(trackNumber: Int, length: Int = 16) {
        self.trackNumber = trackNumber
        self.length = RytmParameter.clamp(length, min: 1, max: 64)
        self.isLocked = false
        self.euclideanEnabled = false
        self.euclideanPulses = 4
        self.euclideanSteps = 16
        self.euclideanOffset = 0
        self.steps = (0..<64).map { RytmStepTrig(stepIndex: $0) }
    }

    public var activeTrigCount: Int {
        steps.prefix(length).filter(\.isEnabled).count
    }
}

/// Complete 12-track Analog Rytm Pattern (`RYTMPattern`).
public struct RytmPattern: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: UUID
    public var name: String
    public var bpm: Double
    public var swing: Int // 50...80
    public var masterLength: Int // 16...64
    public var tracks: [RytmTrackSequence]
    public var mfxSteps: [Bool]?
    public var quantize: Int? // 0...127
    public var chance: Int? // 0...100

    public init(id: UUID = UUID(), name: String = "Pattern A01", bpm: Double = 128.0) {
        self.id = id
        self.name = KitTitle.clean(name, fallback: "Pattern A01")
        self.bpm = min(max(bpm, 30.0), 300.0)
        self.swing = 50
        self.masterLength = 16
        self.tracks = (1...12).map { RytmTrackSequence(trackNumber: $0) }
    }
}

/// Title sanitizer for Kits, Patterns, and Snapshot Banks.
public enum KitTitle {
    public static func clean(_ text: String, fallback: String = "New Kit") -> String {
        let words = text.split(whereSeparator: \.isWhitespace)
        return words.isEmpty ? fallback : words.joined(separator: " ")
    }
}
