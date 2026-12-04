import Testing
@testable import PulsrackKit

@Test func placeholderMacroEntriesAreDropped() {
    var kit = RytmKit(name: "x")
    let real = RytmMacroEntry(trackIndex: 3, destinationCode: 20, value: 5)
    kit.scenes[0].entries = [real, RytmMacroEntry(trackIndex: 255, destinationCode: 255, value: 0)]
    kit.performances[1].entries = [RytmMacroEntry(trackIndex: 255, destinationCode: 255, value: 0)]
    let clean = kit.withoutPlaceholderMacros()
    #expect(clean.scenes[0].entries == [real])
    #expect(clean.performances[1].entries.isEmpty)
}
