import AVFoundation
import Testing
@testable import PulsrackKit

@Test func measuredTracksMoveTowardTheProfile() {
    var kit = RytmKit(name: "Mix")
    for i in kit.tracks.indices { kit.tracks[i].level = 100 }
    kit.tracks[3].isLocked = true
    // Kick at -12 dB; snare far too loud, closed hat too quiet, rim shot where it belongs, clap locked.
    let result = AutoMix.balance(kit, measured: [1: -12, 2: -8, 3: -21, 4: -2, 9: -26], profile: .club)
    #expect(result[0].newLevel == 100)
    #expect(result[1].newLevel < 100)
    #expect(result[2].newLevel == 100 && result[2].note == "passt")
    #expect(result[3].newLevel == 100 && result[3].note == "gesperrt oder stumm")
    #expect(result[8].newLevel > 100)
    #expect(result[4].note == "still")
}

@Test func theMixStaysBelowTheEndOfTheFader() {
    var kit = RytmKit(name: "Mix")
    for i in kit.tracks.indices { kit.tracks[i].level = 125 }
    let result = AutoMix.balance(kit, measured: [1: -12, 2: -30], profile: .club)
    #expect(result[1].newLevel == 127)
    #expect(result[0].newLevel < 125, "the kick comes down so the balance holds")
    #expect(AutoMix.byRole(kit, profile: .club).allSatisfy { (1...127).contains($0.newLevel) })
}

@Test func loudnessIgnoresPausesAndLanesFindTheirTracks() throws {
    let format = try #require(MultitrackWriter.format(channels: 2, sampleRate: 48_000))
    let lanes = RecordLane.lanes(channelNames: ["BD", "SD"])
    var meter = LoudnessMeter(lanes: 2)
    for block in 0..<8 {
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 64))
        buffer.frameLength = 64
        for frame in 0..<64 {
            buffer.floatChannelData![0][frame] = block % 4 == 0 ? 0.5 : 0
            buffer.floatChannelData![1][frame] = 0
        }
        meter.add(buffer, lanes: lanes)
    }
    let values = meter.loudness()
    #expect(abs((values[0] ?? 0) + 6.02) < 0.1)
    #expect(values[1] == nil)
    #expect(AutoMix.tracks(inLane: "CH/OH") == [9, 10])
    #expect(AutoMix.tracks(inLane: "Main L") == [])
    #expect(AutoMix.tracks(inLane: "BD") == [1])
}
