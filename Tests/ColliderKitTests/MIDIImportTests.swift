import Foundation
import Testing
@testable import ColliderKit

private func drumFile() -> Data {
    MIDIFile.data(events: [
        .init(time: 0, bytes: [0x99, 36, 110]), .init(time: 0.1, bytes: [0x89, 36, 0]),
        .init(time: 0.5, bytes: [0x99, 38, 90]), .init(time: 0.6, bytes: [0x89, 38, 0]),
        .init(time: 0.75, bytes: [0x99, 42, 70]), .init(time: 0.8, bytes: [0x89, 42, 0]),
        .init(time: 1.52, bytes: [0x99, 36, 100]), .init(time: 1.6, bytes: [0x89, 36, 0]),
    ], bpm: 120)
}

@Test func aDrumFileSpreadsOverItsTracks() throws {
    let clip = try #require(MIDIImport.clip(from: drumFile(), name: "beat"))
    #expect(clip.notes.count == 4 && clip.bpm == 120)
    #expect(MIDIImport.looksLikeDrums(clip))
    let result = MIDIImport.place(clip, into: RytmPattern(name: "x"))
    #expect(result.tracks == [1, 2, 9] && result.placed == 4 && result.left == 0)
    #expect(result.pattern.tracks[1].steps[4].isEnabled)
    let late = result.pattern.tracks[0].steps[12]
    #expect(late.isEnabled && late.microtiming > 0 && late.velocity == 100)
    #expect(result.pattern.bpm == 120)
}

@Test func oneTrackKeepsPitchesAndLocksHold() throws {
    let clip = MIDIClip(name: "bass", notes: [
        ClipNote(start: 0, length: 0.5, note: 40, velocity: 100), ClipNote(start: 1, length: 0.5, note: 40, velocity: 100),
        ClipNote(start: 2, length: 0.5, note: 43, velocity: 80), ClipNote(start: 20, length: 0.5, note: 40, velocity: 80),
    ])
    var pattern = RytmPattern(name: "x")
    let result = MIDIImport.place(clip, into: pattern, track: 5)
    #expect(result.placed == 3 && result.left == 1)
    #expect(result.pattern.tracks[4].steps[8].noteOffset == 3 && result.pattern.tracks[4].length == 64)
    #expect(MIDIImport.clip(of: result.pattern.tracks[4]).notes.map(\.note) == [48, 48, 51])
    pattern.tracks[4].isLocked = true
    #expect(MIDIImport.place(clip, into: pattern, track: 5).placed == 0)
}

@Test func brokenFilesAreRefused() {
    #expect(MIDIImport.clip(from: Data("nonsense".utf8), name: "x") == nil)
    var cut = [UInt8](drumFile())
    cut.removeLast(20)
    _ = MIDIImport.clip(from: Data(cut), name: "cut")
    #expect(MIDIImport.clip(from: Data(Array("MThd".utf8) + [0, 0, 0, 6, 0, 1, 0, 1, 1, 224] + Array("MTrk".utf8) + [255, 255, 255, 255]), name: "x") == nil)
}
