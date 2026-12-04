import Foundation
import Testing
@testable import PulsrackKit

@Suite("Analog Four tools")
struct A4ToolsTests {
    @Test("Parameter ids are unique and CC numbers follow the manual")
    func map() {
        let ids = (A4Map.synthPages + A4Map.fxPages).flatMap(\.parameters).map(\.id)
        #expect(Set(ids).count == ids.count)
        #expect(A4Map.parameter("f1.frq")?.messages(100, channel: 1) == [[0xB1, 18, 100]])
    }

    @Test("Recipes shape only the chosen unlocked Tracks")
    func recipes() {
        var kit = A4Kit(name: "R")
        kit.tracks[1].isLocked = true
        let next = A4Tools.apply(.bass, to: kit, tracks: [0, 1], seed: 3)
        #expect(next.tracks[0].value("osc2.lev") == 0)
        #expect(next.tracks[1] == kit.tracks[1])
        #expect(next.tracks[2] == kit.tracks[2])
    }

    @Test("Locked parameters survive recipes and Reset")
    func locks() {
        var kit = A4Kit(name: "L")
        kit.tracks[0].set("f1.frq", 33)
        kit.tracks[0].lockedParameters = ["f1.frq"]
        #expect(A4Tools.apply(.pad, to: kit, tracks: [0], seed: 1).tracks[0].value("f1.frq") == 33)
        #expect(A4Tools.apply(.reset, to: kit, tracks: [0]).tracks[0].value("f1.frq") == 33)
    }

    @Test("Only changed values are sent")
    func messages() {
        let old = A4Kit(name: "M")
        var new = old
        new.tracks[0].set("f1.res", 40)
        #expect(A4Tools.messages(from: old, to: new, track: 0).map(\.key) == ["a4.0.f1.res"])
        #expect(A4Tools.messages(from: new, to: new, track: 0).isEmpty)
    }

    @Test("Tracks saved with the older page layout still decode")
    func oldKits() throws {
        let json = #"{"trackNumber":2,"name":"OLD","level":90,"osc1":{}}"#
        let voice = try JSONDecoder().decode(A4VoiceTrack.self, from: Data(json.utf8))
        #expect(voice.name == "OLD" && voice.level == 90 && voice.sound.isEmpty)
    }
}
