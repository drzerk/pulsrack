import Foundation
import Testing
@testable import PulsrackKit

/// Every drum track with a trig, the kick on the quarters.
private func idea() -> RytmPattern {
    var pattern = RytmPattern(name: "Idee", bpm: 135)
    for i in pattern.tracks.indices { pattern.tracks[i].steps[i == 0 ? 0 : 1].isEnabled = true }
    for step in [4, 8, 12] { pattern.tracks[0].steps[step].isEnabled = true }
    return pattern
}

@Test func theShowLastsEightyMinutesInEightPhases() {
    let parts = LiveShow.parts()
    #expect(abs(LiveShow.minutes(parts) - 80) < 0.5)
    #expect(Set(parts.map(\.phase)) == Set(1 ... 8))
    #expect(parts.map(\.phase) == parts.map(\.phase).sorted())
    for phase in 1 ... 8 { #expect(abs(LiveShow.minutes(parts.filter { $0.phase == phase }) - 10) < 0.3) }
    #expect(parts.allSatisfy { $0.bars % 8 == 0 && (135 ... 138).contains($0.bpm) })
}

@Test func theShowStretchesToTwoHours() {
    #expect(abs(LiveShow.minutes(LiveShow.parts(minutes: 120)) - 120) < 1)
    #expect(LiveShow.parts(minutes: 120).allSatisfy { $0.bars % 8 == 0 })
}

@Test func theShowPassesTheDramaturgyReview() {
    let parts = LiveShow.parts()
    let entries = parts.map { part in
        (part.name, LiveArc.pattern(idea(), for: LivePhase(name: part.name, energy: part.energy, tracks: part.drums, bpmOffset: 0, note: "")))
    }
    let four = parts.map { LiveShow.fourPattern(for: $0, root: .f, scale: .minor, base: idea()) }
    #expect(LiveArc.review(entries, four: four) == [])
}

@Test func neighbouringPartsAlwaysDiffer() {
    let parts = LiveShow.parts()
    let four = parts.map { LiveShow.fourPattern(for: $0, root: .f, scale: .minor, base: idea()).tracks }
    for i in parts.indices.dropFirst() {
        #expect(parts[i].drums != parts[i - 1].drums || four[i] != four[i - 1], "\(parts[i].name)")
    }
}

@Test func theBassStaysOffTheKickAndInTheKey() {
    let base = idea()
    let allowed = Set(MusicalScale.minor.intervals.map { ($0 + MusicalRoot.f.rawValue) % 12 })
    for part in LiveShow.parts() {
        let pattern = LiveShow.fourPattern(for: part, root: .f, scale: .minor, base: base)
        #expect(LiveShow.playingVoices(pattern) == part.voices)
        let bass = pattern.tracks[0]
        if part.drums.contains(1) {
            for step in 0 ..< bass.length where bass.steps[step].isEnabled { #expect(!base.tracks[0].steps[step % 16].isEnabled) }
        }
        for (index, track) in pattern.tracks.prefix(4).enumerated() {
            for step in track.steps where step.isEnabled {
                #expect(allowed.contains((FourPlayer.baseNotes[index] + step.noteOffset) % 12))
            }
        }
    }
}

@Test func sharedVoiceClashesAreNamed() {
    var base = RytmPattern(name: "Eng")
    base.tracks[8].steps[2].isEnabled = true
    base.tracks[9].steps[2].isEnabled = true
    #expect(LiveShow.voiceConflicts(base) == ["CH und OH teilen sich eine Stimme: 4 von 64 Steps fallen zusammen."])
}

@Test func changesNameWhatComesAndGoes() {
    #expect(LiveShow.changes(drums: ([1, 9], [1, 10]), voices: ([4], [1, 4])) == "Dazu: OH, Bass · Weg: CH")
    #expect(LiveShow.changes(drums: ([1], [1]), voices: ([], [])) == "Gleiche Spuren, nur Bewegung")
}

private func onlyBass(_ steps: [Int], length: Int = 10) -> A4Pattern {
    var pattern = A4Pattern()
    for i in pattern.tracks.indices { pattern.tracks[i] = RytmTrackSequence(trackNumber: i + 1, length: 16) }
    for step in steps { pattern.tracks[0].steps[step] = RytmStepTrig(stepIndex: step, isEnabled: true, length: length) }
    return pattern
}

@Test func notesFallOnTheirStepsAndEnd() {
    var player = FourPlayer(pattern: onlyBass([0, 2]))
    var ons: [Int] = [], offs: [Int] = []
    for clock in 0 ..< 96 {
        for bytes in player.messages(atClock: clock) { if bytes[0] == 0x90 { ons.append(clock) } else { offs.append(clock) } }
    }
    #expect(ons == [0, 12])
    #expect(offs == [4, 16])
}

@Test func aHeldNoteEndsOnlyWithTheNextOneOrASilentVoice() {
    var player = FourPlayer(pattern: onlyBass([0], length: 127))
    var log: [(Int, UInt8)] = []
    for clock in 0 ..< 200 {
        if clock == 100 { player.change(to: onlyBass([])) }
        for bytes in player.messages(atClock: clock) { log.append((clock, bytes[0])) }
    }
    // On at 0, replaced by itself at 96, released when the silent Pattern takes over at the bar.
    #expect(log.map(\.0) == [0, 96, 96, 192])
    #expect(log.map(\.1) == [0x90, 0x80, 0x90, 0x80])
}

@Test func aNewPatternWaitsForTheBar() {
    var player = FourPlayer(pattern: onlyBass([0]))
    _ = player.messages(atClock: 0)
    player.change(to: onlyBass([1]))
    for clock in 1 ..< 96 { #expect(player.messages(atClock: clock).allSatisfy { $0[0] != 0x90 }) }
    _ = player.messages(atClock: 96)
    #expect(player.messages(atClock: 102).contains { $0[0] == 0x90 })
}

@Test func releaseEndsEveryNoteThatWasStarted() {
    var player = FourPlayer(pattern: onlyBass([0], length: 127))
    _ = player.messages(atClock: 0)
    #expect(player.release() == [[0x80, 36, 0]])
    #expect(player.release() == [])
}

@Test func allSoundMessagesCoverOneTrackOnly() {
    let messages = A4Tools.allMessages(LiveShow.fourKit(root: .f), track: 1)
    #expect(messages.count > 50)
    #expect(messages.allSatisfy { $0.count == 3 && $0[0] == 0xB1 })
}
