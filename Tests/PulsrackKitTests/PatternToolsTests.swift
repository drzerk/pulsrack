import Foundation
import Testing
@testable import PulsrackKit

@Suite("Pattern tools")
struct PatternToolsTests {
    private func track(_ on: [Int], length: Int = 16) -> RytmTrackSequence {
        var t = RytmTrackSequence(trackNumber: 1, length: length)
        for i in on { t.steps[i].isEnabled = true }
        return t
    }

    private func hits(_ t: RytmTrackSequence) -> [Int] { (0..<64).filter { t.steps[$0].isEnabled } }

    private func run(_ edit: TrackEdit, _ t: RytmTrackSequence) -> RytmTrackSequence {
        var rng = SeededRNG(seed: 7)
        return PatternTools.apply(edit, to: t, rng: &rng)
    }

    @Test("Shift wraps inside the length and keeps step numbers")
    func shift() {
        let r = run(.shiftRight, track([0, 15]))
        #expect(hits(r) == [0, 1])
        #expect(r.steps.enumerated().allSatisfy { $0.offset == $0.element.stepIndex })
        #expect(hits(run(.shiftLeft, track([0]))) == [15])
    }

    @Test("Double repeats, Spread stretches, Collapse squeezes")
    func shapes() {
        #expect(hits(run(.double, track([0, 4]))) == [0, 4, 16, 20])
        #expect(hits(run(.spread, track([0, 4]))) == [0, 8])
        #expect(hits(run(.collapse, track([0, 8]))) == [0, 4])
        #expect(run(.double, track([0])).length == 32)
    }

    @Test("Every edit leaves a locked Track alone")
    func locks() {
        var t = track([0, 4])
        t.isLocked = true
        for edit: TrackEdit in [.shiftRight, .clearAll, .randomTrigs, .double, .randomPLocks] {
            #expect(run(edit, t) == t)
        }
    }

    @Test("Ghosts are quiet and sit before trigs")
    func ghosts() {
        let r = run(.ghosts, track([4]))
        #expect(hits(r) == [3, 4])
        #expect(r.steps[3].velocity < 50)
    }

    @Test("A Pattern saved without the new fields still decodes")
    func oldPatterns() throws {
        let data = try JSONEncoder().encode(RytmPattern(name: "Old"))
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("mfxSteps") && !text.contains("speed"))
        #expect(try JSONDecoder().decode(RytmPattern.self, from: data).name == "Old")
    }

    @Test("Variations start with the original and keep the kick")
    func variations() {
        let base = GeneratorEngine.applyGroove(.techno, to: RytmPattern(name: "A"), seed: 1)
        let takes = PatternTools.variations(of: base, seed: 3)
        #expect(takes.count == 12)
        #expect(takes[0].tracks == base.tracks)
        #expect(takes.allSatisfy { $0.tracks[0] == base.tracks[0] })
        #expect(takes[11].tracks != base.tracks)
    }
}
