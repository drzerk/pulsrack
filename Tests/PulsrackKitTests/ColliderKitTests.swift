import Foundation
import Testing
@testable import PulsrackKit

@Suite("PulsrackKit Domain, Generator, Importer & MIDI Tests")
struct PulsrackKitTests {

    @Test("All 34 OS 1.70 machines initialize valid parameters and respect hardware track allow-lists")
    func catalogAndMachines() {
        #expect(RytmMachine.allCases.count == 34)
        let kit = RytmKit(name: "  808   Warehouse  ")
        #expect(kit.name == "808 Warehouse")
        #expect(kit.tracks.count == 12)

        // Track 1 (BD) supports OS 1.70 SY Raw, SY Chip, BD Acoustic, and SY Dual VCO, but not HH Lab
        var bd = kit.tracks[0]
        #expect(bd.role.allowedMachines.contains(.syRaw))
        #expect(bd.role.allowedMachines.contains(.syChip))
        #expect(bd.role.allowedMachines.contains(.bdAcoustic))
        #expect(!bd.role.allowedMachines.contains(.hhLab))

        bd.machine = .syChip
        #expect(bd.machine == .syChip)
        #expect(bd.sound.synthPage.parameters.count == 8)

        // Track 9 (CH) supports OS 1.70 HH Lab
        var ch = kit.tracks[8]
        #expect(ch.role.allowedMachines.contains(.hhLab))
        ch.machine = .hhLab
        #expect(ch.machine == .hhLab)
        #expect(ch.sound.synthPage.parameters.first?.shortName == "OS1")
    }

    @Test("Flavors respect Track, Page, and Parameter Locks plus Master Filter Resonance safety cap")
    func flavorsAndLocks() {
        var kit = RytmKit(name: "Lock Test")
        kit.tracks[0].isLocked = true // Lock BD completely
        kit.tracks[1].sound.filterPage.parameters[4].value = 99
        kit.tracks[1].sound.filterPage.parameters[4].isLocked = true // Lock SD Filter Cutoff

        let rolled = GeneratorEngine.applyFlavor(.subs, to: kit, limitFilterResonance: true, seed: 42)
        #expect(rolled.tracks[0] == kit.tracks[0])
        #expect(rolled.tracks[1].sound.filterPage.parameters[4].value == 99)

        for track in rolled.tracks.dropFirst() {
            let res = track.sound.filterPage[short: "RES"]?.value ?? 0
            #expect(res <= 74)
        }
    }

    @Test("Snapshot A/B Morphing interpolates unlocked parameters and preserves locks")
    func snapshotMorphing() {
        var kitA = RytmKit(name: "A")
        var kitB = RytmKit(name: "B")
        kitA.tracks[0].level = 40
        kitB.tracks[0].level = 120
        kitA.tracks[1].level = 55
        kitA.tracks[1].isLocked = true
        kitB.tracks[1].level = 127

        let mid = GeneratorEngine.morph(from: kitA, to: kitB, amount: 0.5, base: kitA)
        #expect(mid.tracks[0].level == 80)
        #expect(mid.tracks[1].level == 55) // Track 2 locked
    }

    @Test("Per-pad Lock protects Scene/Performance pads and Commit bakes macro offsets into base Kit")
    func macrosAndCommit() {
        var kit = RytmKit(name: "Macro Kit")
        kit.performances[0].isLocked = true
        kit.performances[0].entries = [
            RytmMacroEntry(trackIndex: 0, destinationCode: RytmDestination.filterFrequency.rawValue, value: -40),
        ]
        let rerolled = GeneratorEngine.randomizePerformances(in: kit, seed: 7)
        #expect(rerolled.performances[0].entries == kit.performances[0].entries)
        #expect(!rerolled.performances[1].entries.isEmpty)

        // Set Perf 1 to full depth (127) -> Filter Frequency (default 127) + (-40) = 87, depth resets to 0
        var live = rerolled
        live.performances[0].depth = 127
        let committed = GeneratorEngine.commitPerformances(in: live)
        #expect(committed.tracks[0].sound.filterPage[short: "FRQ"]?.value == 87)
        #expect(committed.performances[0].depth == 0)
    }

    @Test("Euclidean generator and Dilla Humanize shape unlocked sequences accurately")
    func euclideanAndHumanize() {
        let tresillo = GeneratorEngine.euclideanMask(pulses: 3, steps: 8, offset: 0)
        #expect(tresillo.filter { $0 }.count == 3)
        #expect(tresillo[0] == true)

        var pattern = GeneratorEngine.applyGroove(.boomBap, to: RytmPattern(name: "Beat"), seed: 99)
        pattern.tracks[0].isLocked = true
        let bdBefore = pattern.tracks[0]
        let humanized = GeneratorEngine.applyDillaHumanize(to: pattern, seed: 101)
        #expect(humanized.tracks[0] == bdBefore)
        let sdActive = humanized.tracks[1].steps.prefix(16).filter(\.isEnabled)
        #expect(!sdActive.isEmpty)
        #expect(sdActive.allSatisfy { $0.microtiming < 0 })
    }

    @Test("NRPN 4-CC encoding and Elektron 7-bit SysEx pack/unpack round-trip cleanly")
    func midiAndSysExCodec() throws {
        let profile = RytmMIDIProfile(hardwareModel: .mk2, useNRPN: true)
        let nrpn = RytmMIDICodec.parameterMessages(
            page: .filter,
            parameterIndex: 4,
            rawValue: 90,
            minValue: 0,
            trackNumber: 2,
            profile: profile
        )
        // Track 2 = channel 1 (0xB1), Filter Freq = NRPN 1:20, value = 90
        #expect(nrpn == [0xB1, 99, 1, 0xB1, 98, 20, 0xB1, 6, 90, 0xB1, 38, 0])

        var original = RytmKit(name: "SysEx Roundtrip")
        original.tracks[0].machine = .syRaw
        let syx = try RytmMIDICodec.exportKitSysEx(original, slot: 3, workbuffer: true)
        #expect(syx.first == 0xF0)
        #expect(syx.last == 0xF7)
        let decoded = RytmMIDICodec.importKitSysEx(syx)
        #expect(decoded?.name == "SysEx Roundtrip")
        #expect(decoded?.tracks[0].machine == .syRaw)
    }

    @Test("Rytm pad and CC/NRPN sound edits decode on the correct track")
    func incomingRytmMIDI() {
        let profile = RytmMIDIProfile()
        var input = RytmMIDIInput()
        #expect(input.receive([0x90, 0, 108], profile: profile) == .pad(track: 1))
        #expect(input.receive([0x9B, 11, 100], profile: profile) == .pad(track: 12))
        #expect(input.receive([0x90, 0, 0], profile: profile) == nil)
        #expect(input.receive([0xB0, 99, 1], profile: profile) == nil)
        #expect(input.receive([0xB0, 98, 20], profile: profile) == nil)
        #expect(input.receive([0xB0, 6, 90], profile: profile) == .parameter(track: 1, page: .filter, slot: 4, rawValue: 90))
        #expect(input.receive([0xB1, 6, 40], profile: profile) == nil)
        #expect(input.receive([0xB1, 74, 77], profile: profile) == .parameter(track: 2, page: .filter, slot: 4, rawValue: 77))
        #expect(input.receive([0xB0, 16, 64], profile: profile) == .parameter(track: 1, page: .synth, slot: 0, rawValue: 64))
        #expect(input.receive([0xB2, 11, 1], profile: profile) == .parameter(track: 3, page: .trig, slot: 3, rawValue: 1))
        #expect(input.receive([0xB0, 99, 3], profile: profile) == nil)
        #expect(input.receive([0xB0, 98, 1], profile: profile) == nil)
        #expect(input.receive([0xB0, 6, 105], profile: profile) == .parameter(track: 1, page: .trig, slot: 1, rawValue: 105))
        #expect(RytmMIDICodec.parameterMessages(page: .trig, parameterIndex: 3, rawValue: 1, minValue: 0,
                                                trackNumber: 3, profile: profile) == [0xB2, 99, 3, 0xB2, 98, 3, 0xB2, 6, 1, 0xB2, 38, 0])
        #expect(input.receive([0xB0, 99, 2], profile: profile) == nil)
        #expect(input.receive([0xB0, 98, 0], profile: profile) == nil)
        #expect(input.receive([0xB0, 6, 91], profile: profile) == nil)
    }

    @Test("Real Collider.imazingapp archive imports all 18 Kits and 8 Snapshot Banks with full fidelity")
    func importRealColliderArchive() throws {
        let archiveURL = URL(fileURLWithPath: "/Users/a/Documents/elektron collider/Collider.imazingapp")
        guard FileManager.default.fileExists(atPath: archiveURL.path) else { return }
        let imported = try ColliderArchiveImporter.importFromURL(archiveURL)
        #expect(imported.kits.count == 18)
        #expect(imported.snapshotBanks.count == 8)
        #expect(imported.standaloneTracks.count == 4)
        #expect(imported.standaloneMFX.count == 2)
        #expect(imported.limitMasterFilterResonance == true)
        #expect(imported.snapshotBanks.first?.slots.compactMap { $0 }.count == 12)
        #expect(imported.kits.contains { $0.name.contains("DVCO + 808") })
    }

    @Test("Analog Four flavors and Cross-Project Slot+Kit transfer preserve linked Rytm & A4 Kits cleanly")
    func analogFourAndProjectTransfer() throws {
        var projA = ElektronProject(name: "Project A", musicalRoot: .f, musicalScale: .minor)
        var projB = ElektronProject(name: "Project B", musicalRoot: .c, musicalScale: .phrygian)

        var rKit = RytmKit(name: "Shared Name")
        rKit.tracks[0].machine = .syRaw
        let aKit = A4Generator.applyFlavor(.dubChord, to: A4Kit(name: "A4 Chord Kit"), root: .f, seed: 5)
        projA.rytmKits = [rKit]
        projA.a4Kits = [aKit]
        projA.slots[0] = ProjectSlotItem(
            slotIndex: 0,
            rytmPattern: RytmPattern(name: "Opening Groove"),
            rytmKitID: rKit.id,
            a4Pattern: A4Pattern(name: "Opening Chords"),
            a4KitID: aKit.id
        )

        // Project B already has a DIFFERENT kit named "Shared Name" -> organizer must clone without overwriting!
        projB.rytmKits = [RytmKit(name: "Shared Name")]

        ProjectOrganizer.transferSlot(from: &projA, sourceIndex: 0, to: &projB, destIndex: 16, move: false)
        #expect(!projB.slots[16].isEmpty)
        #expect(projB.rytmKits.count == 2)
        #expect(projB.rytmKit(for: projB.slots[16])?.tracks[0].machine == .syRaw)
        #expect(projB.a4Kit(for: projB.slots[16])?.polyphonyAllocation == true)

        // Multi-message .syx project bundle round-trip
        let syxBundle = try ProjectOrganizer.exportProjectSysExBundle(projB)
        let restored = ProjectOrganizer.importSysExBundle(syxBundle)
        #expect(restored.name == "Project B")
        #expect(!restored.slots[16].isEmpty)
    }
}
