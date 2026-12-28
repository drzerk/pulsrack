import Foundation
import Testing
@testable import PulsrackKit

/// Optional local project `.syx` dump (`PULSRACK_TEST_SYX_DUMP=/path/to/Project.syx`), never in git.
/// Corpus tests are skipped automatically when unset.
private var projectDump: URL? {
    guard let path = ProcessInfo.processInfo.environment["PULSRACK_TEST_SYX_DUMP"],
          !path.isEmpty,
          FileManager.default.fileExists(atPath: path) else { return nil }
    return URL(filePath: path)
}
private var hasDump: Bool { projectDump != nil }

private func dumps(_ object: ElektronSysEx.Object) throws -> [(frame: Data, dump: ElektronSysEx.Dump)] {
    let dumpURL = try #require(projectDump)
    return ProjectOrganizer.splitSysExFrames(try Data(contentsOf: dumpURL)).compactMap { frame in
        ElektronSysEx.parse(frame).flatMap { $0.object == object ? (frame, $0) : nil }
    }
}

/// Everything a kit says, without the identities Pulsrack hands out on each read.
private func content(_ kit: RytmKit) throws -> Data {
    var kit = kit
    let zero = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    kit.id = zero
    for p in 0..<12 {
        for i in kit.scenes[p].entries.indices { kit.scenes[p].entries[i].id = zero }
        for i in kit.performances[p].entries.indices { kit.performances[p].entries[i].id = zero }
    }
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    return try encoder.encode(kit)
}

private func blankKit(_ size: Int) -> RytmDeviceKit { RytmDeviceKit(raw: [UInt8](repeating: 0, count: size))! }

@Test func requestsAskForWorkingMemory() {
    #expect([UInt8](ElektronSysEx.workingRequest(.kit)) == [0xF0, 0, 0x20, 0x3C, 7, 0, 0x68, 1, 1, 0, 0, 0, 0, 5, 0xF7])
    #expect(ElektronSysEx.workingRequest(.pattern)[6] == 0x6A)
}

@Test func dumpsRoundTripAndDamageIsRefused() throws {
    let raw = (0..<2610).map { UInt8($0 % 256) }
    var frame = ElektronSysEx.encode(.init(object: .kit, isWorking: true, number: 3, raw: raw))
    #expect(frame.dropFirst().dropLast().allSatisfy { $0 < 0x80 })
    #expect(ElektronSysEx.parse(frame) == .init(object: .kit, isWorking: true, number: 3, raw: raw))
    frame[30] ^= 1
    #expect(ElektronSysEx.parse(frame) == nil)
}

@Test(arguments: [2610, 2682])
func writtenKitValuesComeBack(size: Int) throws {
    var kit = RytmKit(name: "WIRE TEST")
    kit.tracks[0].machine = .syRaw
    kit.tracks[0].sound.synthPage[short: "TUN"]?.value = -12
    kit.tracks[0].sound.filterPage[short: "FRQ"]?.value = 71
    kit.tracks[0].sound.samplePage[short: "TUN"]?.value = -24
    kit.tracks[11].sound.lfoPage[short: "DEP"]?.value = -90
    kit.tracks[11].sound.lfoPage[short: "DST"]?.value = RytmDestination.filterFrequency.rawValue
    kit.tracks[8].retrig = RytmRetrig(rate: 11, length: 30, velocityCurve: -40, alwaysOn: true)
    kit.tracks[1].velocityMods[0] = RytmModSlot(id: 0, destinationCode: RytmDestination.ampDecay.rawValue, amount: -33)
    kit.mfx.delayPage[short: "TIM"]?.value = 96
    kit.mfx.compressorPage[short: "THR"]?.value = 11
    kit.scenes[2].entries = [RytmMacroEntry(trackIndex: 4, destinationCode: 20, value: 99)]
    kit.performances[11].entries = [RytmMacroEntry(trackIndex: 0, destinationCode: 31, value: -128)]

    let back = blankKit(size).writing(kit).kit()
    #expect(back.name == "WIRE TEST")
    #expect(back.tracks[0].machine == .syRaw)
    #expect(back.tracks[0].sound.synthPage[short: "TUN"]?.value == -12)
    #expect(back.tracks[0].sound.filterPage[short: "FRQ"]?.value == 71)
    #expect(back.tracks[0].sound.samplePage[short: "TUN"]?.value == -24)
    #expect(back.tracks[11].sound.lfoPage[short: "DEP"]?.value == -90)
    #expect(back.tracks[11].sound.lfoPage[short: "DST"]?.value == 20)
    #expect(back.tracks[8].retrig.rate == 11)
    #expect(back.tracks[8].retrig.velocityCurve == -40)
    #expect(back.tracks[8].retrig.alwaysOn)
    #expect(!back.tracks[0].retrig.alwaysOn)
    #expect(back.tracks[1].velocityMods[0].amount == -33)
    #expect(back.mfx.delayPage[short: "TIM"]?.value == 96)
    #expect(back.mfx.compressorPage[short: "THR"]?.value == 11)
    #expect(back.scenes[2].entries.map(\.value) == [99])
    #expect(back.performances[11].entries.map(\.value) == [-128])
}

@Test(arguments: [13101, 13205])
func writtenPatternValuesComeBack(size: Int) throws {
    var empty = [UInt8](repeating: 0, count: size)
    // Free lock lanes, as a device sends them.
    let lanes = size == 13101 ? 4 + 13 * 641 : 4 + 13 * 649
    for lane in 0..<72 { empty[lanes + lane * 66] = 0xFF; empty[lanes + lane * 66 + 1] = 0xFF }
    let device = try #require(RytmDevicePattern(raw: empty))
    var pattern = device.pattern()
    pattern.bpm = 134.5
    pattern.swing = 62
    pattern.masterLength = 48
    for t in 0..<12 { pattern.tracks[t].length = 48 }
    pattern.tracks[2].length = 12
    pattern.tracks[3].speed = .double
    pattern.tracks[0].steps[63] = RytmStepTrig(stepIndex: 63, isEnabled: true, isAccent: true, noteOffset: 7, velocity: 91,
                                               length: 30, microtiming: -17, retrigEnabled: true, retrigRate: 13,
                                               condition: .notFill, pLocks: [RytmStepPLock(destinationCode: 20, value: 44)])
    pattern.tracks[11].steps[5].isEnabled = true
    pattern.tracks[11].steps[5].condition = TrigCondition(deviceCode: 64)
    var mfx = Array(repeating: false, count: 64)
    mfx[8] = true
    pattern.mfxSteps = mfx

    let back = try device.writing(pattern).pattern()
    #expect(back.bpm == 134.5)
    #expect(back.swing == 62)
    #expect(back.masterLength == 48)
    #expect(back.tracks.map(\.length) == pattern.tracks.map(\.length))
    #expect(back.tracks[3].speed == .double)
    #expect(back.tracks[0].steps[63] == pattern.tracks[0].steps[63])
    #expect(back.tracks[11].steps[5].condition.rawValue == "8:8")
    #expect(back.tracks[0].steps[0].isEnabled == false)
    #expect(back.mfxSteps == mfx)

    var cleared = back
    cleared.tracks[0].steps[63].pLocks = []
    #expect(try #require(RytmDevicePattern(raw: device.writing(pattern).raw)).writing(cleared).pattern().tracks[0].steps[63].pLocks.isEmpty)

    for t in 0..<12 { for d in 0..<7 { pattern.tracks[t].steps[0].pLocks.append(RytmStepPLock(destinationCode: d, value: 1)) } }
    #expect(throws: RytmDevicePattern.Refusal.self) { try device.writing(pattern) }
}

@Test(.enabled(if: hasDump)) func everyRealKitIsReadAndLeftAloneWhenUnchanged() throws {
    let kits = try dumps(.kit)
    #expect(kits.count == 128)
    var outOfRange: [String: Int] = [:]
    for (frame, dump) in kits {
        #expect(ElektronSysEx.encode(dump) == frame)
        let device = try #require(RytmDeviceKit(raw: dump.raw))
        let kit = device.kit()
        #expect(device.writing(kit).raw == dump.raw, "\(kit.name)")
        for track in kit.tracks {
            #expect(track.role.allowedMachines.contains(track.machine), "\(kit.name) \(track.name) \(track.machine.name)")
            let size = dump.raw.count == 2682 ? 168 : 162
            for spec in track.machine.synthParameters {
                let raw = Int(dump.raw[0x2E + (track.trackNumber - 1) * size + 0x1C + spec.slot! * 2])
                let shown = raw - (spec.minValue < 0 ? 64 : 0)
                if shown < spec.minValue || shown > spec.maxValue { outOfRange["\(track.machine.shortCode) \(spec.shortName) \(shown)", default: 0] += 1 }
            }
        }
    }
    #expect(outOfRange.isEmpty, "\(outOfRange.keys.sorted())")
}

@Test(.enabled(if: hasDump)) func realKitsSurviveBeingWrittenOverEachOther() throws {
    let kits = try dumps(.kit).compactMap { RytmDeviceKit(raw: $0.dump.raw) }
    for i in stride(from: 0, to: kits.count - 1, by: 3) {
        let wanted = kits[i + 1].kit()
        let written = kits[i].writing(wanted).kit()
        let a = String(decoding: try content(written), as: UTF8.self), b = String(decoding: try content(wanted), as: UTF8.self)
        if a != b {
            let at = zip(a, b).prefix { $0 == $1 }.count
            print("DIFF", wanted.name, "\n written", a.dropFirst(max(0, at - 300)).prefix(360), "\n wanted ", b.dropFirst(max(0, at - 300)).prefix(360))
        }
        #expect(a == b, "\(wanted.name)")
    }
}

@Test(.enabled(if: hasDump)) func everyRealPatternIsReadAndSurvives() throws {
    let patterns = try dumps(.pattern)
    #expect(patterns.count == 128)
    var previous: RytmDevicePattern?
    var trigs = 0, locks = 0
    for (frame, dump) in patterns {
        #expect(ElektronSysEx.encode(dump) == frame)
        let device = try #require(RytmDevicePattern(raw: dump.raw))
        let pattern = device.pattern()
        #expect(try device.writing(pattern).raw == dump.raw)
        trigs += pattern.tracks.reduce(0) { $0 + $1.activeTrigCount }
        locks += pattern.tracks.flatMap(\.steps).reduce(0) { $0 + $1.pLocks.count }
        if let previous {
            let written = try previous.writing(pattern).pattern()
            #expect(written.tracks.map(\.steps) == pattern.tracks.map(\.steps))
            #expect(written.tracks.map(\.length) == pattern.tracks.map(\.length))
            #expect(written.bpm == pattern.bpm)
            #expect(written.mfxSteps == pattern.mfxSteps)
        }
        previous = device
    }
    #expect(trigs > 100)
    #expect(locks > 10)
}

@Test func incomingPacketsRebuildADump() {
    // Data bytes in 0x30...0x3F sit where a packet header would show type 3.
    let frame = [UInt8]([0xF0]) + (0..<200).map { UInt8(0x30 + $0 % 16) } + [0xF7]
    let data = Array(frame.dropFirst().dropLast())
    let chunks = stride(from: 0, to: data.count, by: 6).map { Array(data[$0..<min($0 + 6, data.count)]) }
    var words: [UInt32] = []
    for (i, chunk) in chunks.enumerated() {
        let part: UInt32 = i == 0 ? 1 : i == chunks.count - 1 ? 3 : 2
        let b = chunk.map(UInt32.init) + Array(repeating: 0, count: 6 - chunk.count)
        words += [3 << 28 | part << 20 | UInt32(chunk.count) << 16 | b[0] << 8 | b[1], b[2] << 24 | b[3] << 16 | b[4] << 8 | b[5]]
        words += [0x10F8_0000]
    }
    var assembler = SysExAssembler()
    var out = assembler.feed(words: Array(words.prefix(30)))
    out += assembler.feed(words: Array(words.dropFirst(30)))
    #expect(out == [Data(frame)])
}

@Test(.enabled(if: hasDump)) func aRealProjectDumpImports() throws {
    let dumpURL = try #require(projectDump)
    let project = ProjectOrganizer.importSysExBundle(try Data(contentsOf: dumpURL), fallbackName: "Imported")
    #expect(!project.rytmKits.isEmpty)
    #expect(!project.rytmKits[0].name.isEmpty)
    let first = try #require(project.slots.compactMap(\.rytmPattern).first)
    #expect((30.0...300.0).contains(first.bpm))
    #expect(project.slots[0].rytmKitID != nil)
}
