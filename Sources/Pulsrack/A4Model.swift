import Foundation
import PulsrackKit

/// The page tiles of the Analog Four screen and the parameter pages each one shows.
enum A4Section: String, CaseIterable, Identifiable {
    case osc1 = "OSC1", osc2 = "OSC2", filter = "FLT", amp = "AMP", envelopes = "ENV", lfo = "LFO"
    case chorus = "CHR", delay = "DEL", reverb = "REV"

    var id: String { rawValue }

    var pageIDs: [String] {
        switch self {
        case .osc1: ["osc1", "noise"]
        case .osc2: ["osc2", "com"]
        case .filter: ["flt"]
        case .amp: ["amp"]
        case .envelopes: ["envf", "env2"]
        case .lfo: ["lfo1", "lfo2"]
        case .chorus: ["cho"]
        case .delay: ["del"]
        case .reverb: ["rev"]
        }
    }

    var isEffect: Bool { self == .chorus || self == .delay || self == .reverb }
}

enum A4Panel: String, CaseIterable, Identifiable {
    case parameters = "PARAMS", keys = "KEYS", mods = "MODS", mixer = "MIXER", banks = "BANKS"
    var id: String { rawValue }
}

enum A4PadMode: String, CaseIterable, Identifiable {
    case track = "Track", mute = "Mute", lock = "Lock"
    var id: String { rawValue }
}

/// Where a drag on the keyboard goes.
enum A4KeyControl: String, CaseIterable, Identifiable {
    case pulseWidth = "PW 1", noise = "Noise", filter1 = "Filter 1", filter2 = "Filter 2", osc2Level = "Osc 2 Level"
    case sends = "FX Sends", envelopeDepth = "Env Depth", lfoDepth = "LFO Depth", none = "Off"

    var id: String { rawValue }

    var targets: [String] {
        switch self {
        case .pulseWidth: ["osc1.pw"]
        case .noise: ["noi.lev"]
        case .filter1: ["f1.frq"]
        case .filter2: ["f2.frq"]
        case .osc2Level: ["osc2.lev"]
        case .sends: ["amp.cho", "amp.del", "amp.rev"]
        case .envelopeDepth: ["f1.env"]
        case .lfoDepth: ["lfo1.dpa"]
        case .none: []
        }
    }
}

extension AppModel {
    var a4TrackIndex: Int { min(max(selectedA4TrackNumber - 1, 0), 3) }

    /// Synth Tracks an edit works on: the selected one, or all four with All on.
    var a4Targets: [Int] { a4AllTracks ? [0, 1, 2, 3] : [a4TrackIndex] }

    /// A live change from a bar, fader or key. Sends only what changed.
    func changeA4(_ body: (inout A4Kit) -> Void) {
        let old = liveA4Kit
        body(&liveA4Kit)
        sendA4(from: old, to: liveA4Kit)
    }

    /// A button edit: one undo step.
    func replaceA4(_ next: A4Kit, _ name: String) {
        guard next != liveA4Kit else {
            statusMessage = "\(name): nichts zu ändern (gesperrt oder schon so)"
            return
        }
        pushUndoSnapshot()
        let old = liveA4Kit
        liveA4Kit = next
        sendA4(from: old, to: next)
        statusMessage = a4MIDIOutputID == nil ? "\(name) (kein Analog-Four-Ausgang gewählt)" : name
    }

    /// Sends differences to the Analog Four, and only to the output chosen for it.
    func sendA4(from old: A4Kit, to new: A4Kit) {
        guard let destination = a4MIDIOutputID else { return }
        let changes = (0..<5).flatMap { A4Tools.messages(from: old, to: new, track: $0) }
        guard !changes.isEmpty else { return }
        Task {
            for change in changes {
                for (index, bytes) in change.bytes.enumerated() {
                    // NRPN messages share controller numbers, so only single messages are de-duplicated.
                    let key = change.bytes.count == 1 ? "\(change.key).\(index)" : nil
                    await RytmMIDIService.shared.sendBytes(bytes, dedupeKey: key, to: destination)
                }
                if changes.count > 8 { try? await Task.sleep(for: .milliseconds(2)) }
            }
        }
    }

    func runA4Tool(_ tool: A4Tool) {
        replaceA4(A4Tools.apply(tool, to: liveA4Kit, tracks: a4Targets), tool.rawValue)
    }

    func runA4Recipe(_ recipe: A4Recipe) {
        replaceA4(A4Tools.apply(recipe, to: liveA4Kit, tracks: a4Targets, root: musicalRoot.rawValue, limitResonance: limitFilterResonance), recipe.rawValue)
    }

    func generateA4Kit() {
        var next = liveA4Kit
        let recipes: [A4Recipe] = [.bass, .keys, [.pwm, .classic].randomElement() ?? .classic, [.pad, .drone].randomElement() ?? .pad]
        for (track, recipe) in recipes.enumerated() {
            next = A4Tools.apply(recipe, to: next, tracks: [track], root: musicalRoot.rawValue, limitResonance: limitFilterResonance)
        }
        replaceA4(next, "Kit Gen")
    }

    func pasteA4Track() {
        guard let source = a4Clipboard else { return }
        var next = liveA4Kit
        for i in a4Targets where !next.tracks[i].isLocked {
            let locked = next.tracks[i].lockedParameters
            next.tracks[i].sound = source.sound.filter { !locked.contains($0.key) }
                .merging(next.tracks[i].sound.filter { locked.contains($0.key) }) { _, kept in kept }
            next.tracks[i].modulation = source.modulation
            next.tracks[i].level = source.level
        }
        replaceA4(next, "Spur einsetzen")
    }

    func arpeggiateA4Pattern() {
        pushUndoSnapshot()
        for i in a4Targets {
            A4Generator.generateScaleSequence(for: &liveA4Pattern.tracks[i], root: musicalRoot, scale: musicalScale, density: 8)
        }
        statusMessage = "Arpeggio in \(musicalRoot.label) \(musicalScale.rawValue) (Pattern bleibt in der App)"
    }

    func captureA4Snapshot(_ slot: Int) {
        a4Snapshots[slot] = liveA4Kit
        statusMessage = "Snapshot K\(slot + 1) gespeichert"
    }

    func recallA4Snapshot(_ slot: Int) {
        guard let kit = a4Snapshots[slot] else { return captureA4Snapshot(slot) }
        a4SnapshotSlot = slot
        replaceA4(A4Tools.morph(from: kit, to: kit, amount: 0, base: liveA4Kit), "Snapshot K\(slot + 1) geladen")
    }

    /// Morphs from the selected snapshot to the next stored one.
    func morphA4(to amount: Double) {
        a4Morph = min(max(amount, 0), 1)
        guard let from = a4Snapshots[a4SnapshotSlot],
              let to = (1..<12).lazy.compactMap({ self.a4Snapshots[(self.a4SnapshotSlot + $0) % 12] }).first else {
            statusMessage = "Morph braucht zwei gespeicherte Snapshots"
            return
        }
        changeA4 { $0 = A4Tools.morph(from: from, to: to, amount: a4Morph, base: $0) }
    }

    func fillA4Snapshots() {
        var kit = liveA4Kit
        for slot in 0..<12 {
            a4Snapshots[slot] = kit
            kit = A4Tools.apply([.randomMotion, .filterSweep, .pitchDrift, .slowEnvelope, .fxUp][slot % 5], to: kit, tracks: [slot % 4])
        }
        a4SnapshotSlot = 0
        statusMessage = "K1–K12 mit Variationen gefüllt"
    }

    func playA4Key(note: Int, track: Int) {
        guard let destination = a4MIDIOutputID else {
            statusMessage = "Analog-Four-Ausgang in den Einstellungen wählen (⌘,)"
            return
        }
        let channel = UInt8(track)
        let pitch = UInt8(min(max(note, 0), 127))
        let velocity = UInt8(min(max(a4Velocity, 1), 127))
        Task {
            await RytmMIDIService.shared.sendBytes(RytmMIDICodec.noteOnBytes(channel: channel, note: pitch, velocity: velocity), to: destination)
            try? await Task.sleep(for: .milliseconds(a4Latch ? 2000 : 200))
            await RytmMIDIService.shared.sendBytes(RytmMIDICodec.noteOffBytes(channel: channel, note: pitch), to: destination)
        }
    }

    func loadA4(fromSlot index: Int, patternOnly: Bool) {
        guard projectA.slots.indices.contains(index) else { return }
        let slot = projectA.slots[index]
        if patternOnly, let pattern = slot.a4Pattern {
            pushUndoSnapshot()
            liveA4Pattern = pattern
            statusMessage = "A4-Pattern \(slot.code) geladen"
        } else if !patternOnly, let kit = projectA.a4Kit(for: slot) {
            replaceA4(kit, "A4-Kit \(kit.name) geladen")
        } else {
            statusMessage = "Platz \(slot.code) ist leer"
        }
    }
}
