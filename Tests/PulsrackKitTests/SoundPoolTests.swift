import Foundation
import Testing
@testable import PulsrackKit

/// Optional local sound corpus (`PULSRACK_TEST_SOUNDS_DIR` and/or `PULSRACK_TEST_SYX_DUMP`), never in git.
/// Corpus tests are skipped automatically when unset.
private var soundsFolder: URL? {
    guard let path = ProcessInfo.processInfo.environment["PULSRACK_TEST_SOUNDS_DIR"],
          !path.isEmpty,
          FileManager.default.fileExists(atPath: path) else { return nil }
    return URL(filePath: path)
}
private var projectDump: URL? {
    guard let path = ProcessInfo.processInfo.environment["PULSRACK_TEST_SYX_DUMP"],
          !path.isEmpty,
          FileManager.default.fileExists(atPath: path) else { return nil }
    return URL(filePath: path)
}
private var hasSoundsFolder: Bool { soundsFolder != nil }
private var hasProjectDump: Bool { projectDump != nil }

private func blankSound(_ size: Int) -> [UInt8] {
    var raw = [UInt8](repeating: 0, count: size)
    raw.replaceSubrange(0..<4, with: [0xBE, 0xEF, 0xBA, 0xCE])
    raw.replaceSubrange((size - 4)..<size, with: [0xBA, 0xCE, 0xF0, 0x0C])
    return raw
}

private func sample() -> PoolSound {
    var track = RytmTrack(role: .bd, machine: .syRaw)
    track.sound.name = "WIRE BASS"
    track.sound.filterPage[short: "FRQ"]?.value = 41
    track.sound.synthPage[short: "TUN"]?.value = -7
    return PoolSound(track: track, origin: "test")
}

@Test(arguments: [162, 168])
func writtenSoundComesBack(size: Int) throws {
    let device = try #require(RytmDeviceSound(raw: blankSound(size))).writing(sample())
    let read = try #require(device.poolSound(origin: "test"))
    #expect(read.name == "WIRE BASS")
    #expect(read.machine == .syRaw)
    #expect(read.track.sound.filterPage[short: "FRQ"]?.value == 41)
    #expect(read.track.sound.synthPage[short: "TUN"]?.value == -7)
    #expect(device.writing(read).raw == device.raw)
    #expect(SoundFiles.sounds(in: SoundFiles.sysEx([read]), origin: "x").map(\.fingerprint) == [read.fingerprint])
}

@Test func loadingASoundKeepsLevelAndLockedValues() {
    var target = RytmTrack(role: .sd)
    target.level = 17
    target.sound.filterPage.parameters[4].isLocked = true
    let locked = target.sound.filterPage.parameters[4]
    let out = sample().applied(to: target)
    #expect(out.level == 17)
    #expect(out.machine == .syRaw)
    #expect(out.sound.filterPage.parameters[4] == locked)
    #expect(out.sound.synthPage.trackNumber == 2)
    #expect(sample().fits(.bd))
    #expect(!sample().fits(.oh))
}

@Test func damagedFilesGiveNoSounds() {
    #expect(SoundFiles.sounds(in: Data([0x50, 0x4B, 1, 2, 3]), origin: "x").isEmpty)
    #expect(SoundFiles.unpack(Data([0xAC, 0x11, 0xD3, 0x03] + [UInt8](repeating: 0xFF, count: 40))) == nil)
    #expect(SoundFiles.unpack(Data([0xAC, 0x11, 0xD3, 0x03, 0xAC, 0x01, 0x0C, 0, 0, 0, 3, 0x0F, 9, 9])) == nil)
}

@Test(.enabled(if: hasSoundsFolder)) func everyPrivatePresetAndPoolSoundRoundTrips() throws {
    let folder = try #require(soundsFolder)
    var presets = 0, pooled = 0
    let files = try #require(FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil))
    for case let url as URL in files where SoundFiles.extensions.contains(url.pathExtension.lowercased()) {
        let sounds = SoundFiles.sounds(in: try Data(contentsOf: url), origin: url.lastPathComponent)
        if url.pathExtension.lowercased() == "arsnd" {
            #expect(sounds.count == 1, "\(url.lastPathComponent)")
            presets += sounds.count
        } else {
            pooled += sounds.count
        }
        for sound in sounds {
            let raw = try #require(sound.deviceRaw)
            let device = try #require(RytmDeviceSound(raw: raw))
            #expect(device.writing(sound).raw == raw, "\(sound.name) changed without an edit")
            #expect(RytmTrackRole.allCases.contains { sound.fits($0) }, "\(sound.name)")
        }
    }
    #expect(presets + pooled > 0)
}

@Test(.enabled(if: hasProjectDump)) func aKitsTrackSoundIsAPoolSound() throws {
    let dumpURL = try #require(projectDump)
    let frames = ProjectOrganizer.splitSysExFrames(try Data(contentsOf: dumpURL))
    let dump = try #require(frames.lazy.compactMap(ElektronSysEx.parse).first { $0.object == .kit })
    let kit = try #require(RytmDeviceKit(raw: dump.raw))
    for track in 0..<12 {
        let raw = try #require(kit.soundRaw(track: track))
        let sound = try #require(RytmDeviceSound(raw: raw), "track \(track + 1): \(raw.prefix(4))")
        #expect(sound.poolSound(origin: "kit").map { $0.machine.rawValue } == Int(raw[0x7C]))
    }
}
