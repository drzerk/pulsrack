import AVFoundation
import Foundation
import Testing
@testable import PulsrackKit

@Test func midiFileHoldsATrackPerChannelAndClosesHeldNotes() {
    let data = [UInt8](MIDIFile.data(events: [
        .init(time: 0, bytes: [0x90, 36, 100]), .init(time: 0.5, bytes: [0x80, 36, 0]),
        .init(time: 1, bytes: [0x99, 40, 90]), .init(time: 1.2, bytes: [0xF8]),
    ], bpm: 120))
    #expect(Array(data.prefix(4)) == Array("MThd".utf8))
    #expect(data[11] == 3, "tempo track plus two channels")
    // The held note on channel 10 gets its note-off.
    #expect(data.indices.dropLast(2).contains { data[$0] == 0x89 && data[$0 + 1] == 40 })
    #expect(MIDIFile.variableLength(480) == [0x83, 0x60])
}

@Test func lanesPairLeftAndRight() {
    let lanes = RecordLane.lanes(channelNames: ["Main L", "Main R", "BD", "SD", "Input L"])
    #expect(lanes.map(\.name) == ["Main", "BD", "SD", "Input L"])
    #expect(lanes[0].channels == [0, 1])
    #expect(RecordLane(channels: [0], name: "BD/SD: 1").fileName(index: 2) == "03 BD-SD- 1.wav")
}

@Test func writerPutsEachArmedLaneInItsOwnFile() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "pulsrack-rec-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    let layout = try #require(AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_DiscreteInOrder | 4))
    let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channelLayout: layout)
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4800))
    buffer.frameLength = 4800
    for channel in 0..<4 {
        for frame in 0..<4800 { buffer.floatChannelData![channel][frame] = Float(channel) * 0.2 }
    }
    var lanes = RecordLane.lanes(channelNames: ["Main L", "Main R", "BD", "SD"])
    lanes[2].isArmed = false
    do {
        let writer = try MultitrackWriter(folder: folder, lanes: lanes, sampleRate: 48_000)
        #expect(writer.fileCount == 2)
        try writer.write(buffer)
    }
    let peaks = MultitrackWriter.peaks(buffer, lanes: lanes)
    #expect(abs(peaks[1] - 0.4) < 0.001)
    let bd = try AVAudioFile(forReading: folder.appending(path: "02 BD.wav"))
    #expect(bd.length == 4800 && bd.fileFormat.channelCount == 1)
    let read = try #require(AVAudioPCMBuffer(pcmFormat: bd.processingFormat, frameCapacity: 4800))
    try bd.read(into: read)
    #expect(abs(read.floatChannelData![0][100] - 0.4) < 0.001)
    #expect(try AVAudioFile(forReading: folder.appending(path: "01 Main.wav")).fileFormat.channelCount == 2)
    #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "03 SD.wav").path))
}

@Test func channelMessagesComeOutOfUniversalPackets() {
    // A note on, a two-word SysEx part (whose data must not be read), and a program change.
    let words: [UInt32] = [0x2090_2464, 0x3016_0020, 0x2093_0000, 0x20C1_0500]
    #expect(SysExAssembler.channelMessages(words: words) == [[0x90, 36, 100], [0xC1, 5]])
}

@Test func deviceStreamsBecomeOneChannelEach() throws {
    var first: [Float32] = [0.1, 0.2, 0.1, 0.2]
    var second: [Float32] = [0.3, 0.3]
    let format = try #require(MultitrackWriter.format(channels: 3, sampleRate: 48_000))
    first.withUnsafeMutableBytes { a in
        second.withUnsafeMutableBytes { b in
            let list = AudioBufferList.allocate(maximumBuffers: 2)
            defer { free(list.unsafeMutablePointer) }
            list[0] = AudioBuffer(mNumberChannels: 2, mDataByteSize: UInt32(a.count), mData: a.baseAddress)
            list[1] = AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(b.count), mData: b.baseAddress)
            let buffer = MultitrackWriter.deinterleave(list.unsafePointer, format: format)
            #expect(buffer?.frameLength == 2)
            #expect(buffer?.floatChannelData?[0][1] == 0.1)
            #expect(buffer?.floatChannelData?[1][1] == 0.2)
            #expect(buffer?.floatChannelData?[2][1] == 0.3)
        }
    }
}
