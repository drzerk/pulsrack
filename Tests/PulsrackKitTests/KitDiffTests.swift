import Testing
@testable import PulsrackKit

@Test func diffNamesEveryChangeAndOneTrackCanComeBack() {
    let old = RytmKit(name: "A")
    var new = old
    new.tracks[2].level = 12
    new.tracks[2].sound.filterPage[short: "TYP"]?.value = 6
    new.tracks[4].level = 13
    let changes = KitDiff.changes(from: old, to: new)
    #expect(changes.count == 3)
    #expect(changes.contains { $0.track == 3 && $0.name == "TYP" && $0.before == "LP2" && $0.after == "PK" })
    let restored = KitDiff.restoring(track: 3, from: old, into: new)
    #expect(KitDiff.changes(from: old, to: restored).map(\.track) == [5])
    #expect(KitDiff.changes(from: old, to: old).isEmpty)
}
