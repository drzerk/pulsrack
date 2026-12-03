import Testing
@testable import ColliderKit

@Suite("Scene and Performance tools")
struct MacroToolsTests {
    private func kit() -> RytmKit { MacroTools.add(4, to: .performances, pad: 0, in: RytmKit(name: "M"), seed: 2) }

    @Test("Add stops at 48 entries per side")
    func cap() {
        var k = RytmKit(name: "Cap")
        for pad in 0..<12 { k = MacroTools.add(6, to: .scenes, pad: pad, in: k, seed: UInt64(pad + 1)) }
        #expect(MacroTools.total(of: .scenes, in: k) == 48)
    }

    @Test("Invert flips offsets; locked pads and entries stay")
    func invertAndLocks() {
        var k = kit()
        k.performances[0].entries[0].isLocked = true
        let r = MacroTools.apply(.invert, to: .performances, in: k)
        #expect(r.performances[0].entries[0] == k.performances[0].entries[0])
        #expect(r.performances[0].entries[1].value == -k.performances[0].entries[1].value)
        #expect(MacroTools.apply(.clear, to: .performances, in: r).performances[0].entries.count == 1)
        k.performances[0].isLocked = true
        #expect(MacroTools.apply(.clear, to: .performances, in: k) == k)
    }

    @Test("Collapse drops repeated targets")
    func collapse() {
        var k = RytmKit(name: "C")
        let e = RytmMacroEntry(trackIndex: 1, destinationCode: RytmDestination.ampDecay.rawValue, value: 40)
        k = MacroTools.paste([e, e], to: .scenes, pad: 3, in: k)
        #expect(MacroTools.apply(.collapse, to: .scenes, in: k).scenes[3].entries.count == 1)
    }

    @Test("Commit writes a Scene value into the Kit")
    func commit() {
        let e = RytmMacroEntry(trackIndex: 0, destinationCode: RytmDestination.ampDecay.rawValue, value: 33)
        let k = MacroTools.paste([e], to: .scenes, pad: 0, in: RytmKit(name: "S"))
        #expect(MacroTools.target(of: e, in: MacroTools.commitScene(0, in: k))?.value == 33)
    }
}
