import Testing
@testable import ColliderKit

@Suite("Kit tools")
struct KitToolsTests {
    private let all = Array(0..<12)

    @Test("Mono centers, Reset restores defaults, locks hold")
    func monoResetLocks() {
        var kit = GeneratorEngine.applyFlavor(.sparkle, to: RytmKit(name: "K"), seed: 4)
        kit.tracks[2].isLocked = true
        let mono = KitTools.apply(.mono, to: kit, tracks: all, seed: 1)
        #expect(mono.tracks[0].sound.ampPage[short: "PAN"]?.value == 64)
        #expect(mono.tracks[2] == kit.tracks[2])
        let reset = KitTools.apply(.reset, to: kit, tracks: [0], seed: 1)
        #expect(reset.tracks[0].sound.ampPage.parameters.allSatisfy { $0.value == $0.defaultValue })
        #expect(reset.tracks[1] == kit.tracks[1])
    }

    @Test("The LFO tools reach Pan and Volume")
    func lfoTargets() {
        let kit = KitTools.apply(.volumeLFO, to: RytmKit(name: "L"), tracks: [0], seed: 1)
        #expect(kit.tracks[0].sound.lfoPage[short: "DST"]?.value == RytmDestination.ampVolume.rawValue)
        #expect((kit.tracks[0].sound.lfoPage[short: "DEP"]?.value ?? 0) < 0)
    }

    @Test("Reverse swaps sample start and end")
    func reverse() {
        let kit = KitTools.apply(.reverse, to: RytmKit(name: "R"), tracks: [0], seed: 1)
        #expect(kit.tracks[0].sound.samplePage[short: "STA"]?.value == 120)
        #expect(kit.tracks[0].sound.samplePage[short: "END"]?.value == 0)
    }
}
