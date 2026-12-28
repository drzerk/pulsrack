import Foundation
import Testing
@testable import PulsrackKit

private func old(_ page: inout RytmPage, destinationMax: Int, value: Int) {
    var parameter = page[short: "DST"]!
    parameter.maxValue = destinationMax
    parameter.value = value
    page[short: "DST"] = parameter
}

@Test func oldLFOTargetsBecomeDeviceTargetsOnce() throws {
    var kit = RytmKit(name: "old")
    // Eight synth knobs: position 0 is none, 1...8 the knobs, then the sample page.
    old(&kit.tracks[0].sound.lfoPage, destinationMax: 32, value: 9)
    // Four synth knobs: the sample page starts at position 5.
    kit.tracks[8].machineID = RytmMachine.utImpulse.rawValue
    kit.tracks[8].sound.synthPage = RytmPage(kind: .synth, trackNumber: 9, machine: .utImpulse)
    old(&kit.tracks[8].sound.lfoPage, destinationMax: 28, value: 5)
    old(&kit.mfx.lfoPage, destinationMax: 26, value: 4)
    #expect(kit.needsUpgrade)
    let new = kit.current
    #expect(new.tracks[0].sound.lfoPage[short: "DST"]?.value == 8)
    #expect(new.tracks[8].sound.lfoPage[short: "DST"]?.value == 8)
    #expect(new.mfx.lfoPage[short: "DST"]?.value == 3)
    #expect(!new.needsUpgrade && new.current == new)
    #expect(!RytmKit(name: "new").needsUpgrade)
}

@Test func oldKnobNamesAndMovedMachinesKeepTheirValues() throws {
    var kit = RytmKit(name: "old")
    var page = RytmPage(kind: .synth, trackNumber: 1, machine: .syDualVCO)
    page.parameters[0].value = -7
    page.parameters[0].shortName = "O1 TUN"
    page.parameters[1].shortName = "O2 DET"
    page.parameters[2].shortName = "O1 DEC"
    page.parameters[3].shortName = "O2 DEC"
    page.parameters[2].value = 33
    kit.tracks[0].machineID = RytmMachine.syDualVCO.rawValue
    kit.tracks[0].sound.synthPage = page
    old(&kit.tracks[0].sound.lfoPage, destinationMax: 32, value: 0)
    // The old number of SY Raw, with its old knobs.
    var raw = RytmPage(kind: .synth, trackNumber: 2, machine: .syRaw)
    for (i, short) in ["TUN", "SWP", "WV1", "DEC", "DET", "WV2", "BAL", "LEV"].enumerated() where raw.parameters.indices.contains(i) {
        raw.parameters[i].shortName = short
    }
    kit.tracks[1].machineID = 29
    kit.tracks[1].sound.synthPage = raw
    old(&kit.tracks[1].sound.lfoPage, destinationMax: 28, value: 0)
    let new = kit.current
    #expect(new.tracks[0].sound.synthPage[short: "TUN"]?.value == -7)
    #expect(new.tracks[0].sound.synthPage[short: "DE1"]?.value == 33)
    #expect(new.tracks[1].machine == .syRaw)
}

private let archivePath = ProcessInfo.processInfo.environment["PULSRACK_TEST_ARCHIVE"] ?? ""

@Test(.enabled(if: !archivePath.isEmpty && FileManager.default.fileExists(atPath: archivePath)))
func theWholeArchiveArrivesInDeviceNumbering() throws {
    let result = try ColliderArchiveImporter.importFromURL(URL(fileURLWithPath: archivePath))
    let kits = result.kits + result.snapshotBanks.flatMap { $0.slots.compactMap { $0 } }
    #expect(!kits.isEmpty)
    for kit in kits {
        #expect(!kit.needsUpgrade, "\(kit.name)")
        for track in kit.tracks {
            #expect(track.sound.synthPage.parameters.map(\.shortName)
                    == RytmPage(kind: .synth, trackNumber: track.trackNumber, machine: track.machine).parameters.map(\.shortName), "\(kit.name) \(track.trackNumber)")
        }
    }
}

@Test func fasterAndSlowerRetrigsFollowTheNoteValues() {
    #expect(RytmRetrig.rate(9, times: 2) == 12)    // 1/16 to 1/32
    #expect(RytmRetrig.rate(9, times: 0.5) == 6)   // 1/16 to 1/8
    #expect(RytmRetrig.rate(16, times: 2) == 16)
    #expect(RytmRetrig.rate(0, times: 0.5) == 0)
}
