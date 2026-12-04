import Testing
@testable import PulsrackKit

@Test func everyClipLoopsAtItsOwnLength() {
    var short = LoopTrack(MIDIClip(name: "a", notes: [ClipNote(start: 0, length: 1, note: 36, velocity: 100)]))
    var long = LoopTrack(MIDIClip(name: "b", notes: [ClipNote(start: 0, length: 1, note: 40, velocity: 100), ClipNote(start: 30, length: 1, note: 41, velocity: 100)]))
    #expect(short.length == 4 && long.length == 32)
    #expect(short.due(upTo: 31.9).filter { $0.velocity > 0 }.count == 8)
    #expect(long.due(upTo: 31.9).filter { $0.velocity > 0 }.count == 2)
}

@Test func aPatternTrackLoopsOverItsStepsNotItsLastNote() {
    var track = RytmTrackSequence(trackNumber: 1, length: 32)
    track.steps[0].isEnabled = true
    #expect(MIDIImport.clip(of: track).lengthInBeats == 8)
    track.length = 12
    #expect(MIDIImport.clip(of: track).lengthInBeats == 3)
}
