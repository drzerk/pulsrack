import Testing
@testable import PulsrackKit

private func idea() -> RytmPattern {
    var pattern = RytmPattern(name: "Idee", bpm: 134)
    for i in pattern.tracks.indices { pattern.tracks[i].steps[0].isEnabled = true }
    return pattern
}

@Test func restingTracksLoseTheirTrigsAndTheIdeaStays() {
    let base = idea()
    for phase in LiveArc.phases {
        #expect(LiveArc.playing(LiveArc.pattern(base, for: phase)) == phase.tracks)
    }
    #expect(LiveArc.playing(base).count == 12)
}

@Test func theWavesArcHoldsTogether() {
    let waves = LiveArc.waves
    #expect(LiveArc.review(waves.map { ($0.name, LiveArc.pattern(idea(), for: $0)) }) == [])
    #expect(waves.allSatisfy { $0.bpmOffset == 0 && ($0.bars ?? 0) % 4 == 0 })
    // Breaks come in blocks of eight bars; only the short cut before the drop is shorter.
    #expect(waves.filter { !$0.tracks.contains(1) && $0.name != "Schnitt" }.allSatisfy { $0.bars! % 8 == 0 })
    let total = waves.reduce(0) { $0 + $1.bars! }
    let beforePeak = waves.prefix { $0.energy < 5 }.reduce(0) { $0 + $1.bars! }
    #expect(total == 1580 && (0.65...0.8).contains(Double(beforePeak) / Double(total)))
}

@Test func stageNotesSayLengthAndStart() {
    let notes = LiveArc.stageNotes(Array(LiveArc.waves.prefix(2)), bpm: 120)
    #expect(notes[0].hasPrefix("64 Takte, ab 0:00. ") && notes[1].hasPrefix("112 Takte, ab 2:08. "))
    #expect(LiveArc.stageNotes([LiveArc.phases[0]], bpm: 120) == [LiveArc.phases[0].note])
}

@Test func aSmallIdeaStillFillsTheBreakAndSaysWhatIsMissing() {
    var small = RytmPattern(name: "Klein")
    for track in [0, 8] { small.tracks[track].steps[0].isEnabled = true }
    let entries = LiveArc.phases.map { ($0.name, LiveArc.pattern(small, for: $0)) }
    #expect(entries.allSatisfy { !LiveArc.playing($0.1).isEmpty })
    #expect(LiveArc.playing(entries[3].1) == [9])
    #expect(LiveArc.review(entries).contains { $0.contains("klingt wie der Teil davor") })
}

@Test func theStandardArcHasNothingToComplainAbout() {
    #expect(LiveArc.review(LiveArc.phases.map { ($0.name, LiveArc.pattern(idea(), for: $0)) }) == [])
}

@Test func aFlatOrJumpySetIsNamed() {
    let full = idea()
    var fast = idea()
    fast.bpm = 150
    let flat = LiveArc.review([("a", full), ("b", full), ("c", fast), ("d", full)])
    #expect(flat.contains { $0.contains("Einstieg") })
    #expect(flat.contains { $0.contains("Kein Break") })
    #expect(flat.filter { $0.contains("Tempo springt") }.count == 2)
    #expect(LiveArc.review([("leer", RytmPattern())]).count == 1)
}
