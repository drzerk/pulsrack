import AVFoundation
import Foundation

/// One track of a recording: one input channel, or a left and right pair.
public struct RecordLane: Sendable, Equatable, Identifiable {
    public var channels: [Int]
    public var name: String
    public var isArmed: Bool
    public var id: Int { channels.first ?? 0 }

    public init(channels: [Int], name: String, isArmed: Bool = true) {
        self.channels = channels
        self.name = name
        self.isArmed = isArmed
    }

    /// A lane per input. Neighbors named left and right become one stereo lane.
    public static func lanes(channelNames: [String]) -> [RecordLane] {
        var out: [RecordLane] = []
        var index = 0
        func stem(_ name: String, _ endings: [String]) -> String? {
            endings.first { name.hasSuffix($0) }.map { String(name.dropLast($0.count)) }
        }
        while index < channelNames.count {
            let name = channelNames[index].trimmingCharacters(in: .whitespaces)
            if index + 1 < channelNames.count, let left = stem(name, [" L", " Left"]),
               stem(channelNames[index + 1].trimmingCharacters(in: .whitespaces), [" R", " Right"]) == left {
                out.append(RecordLane(channels: [index, index + 1], name: left))
                index += 2
            } else {
                out.append(RecordLane(channels: [index], name: name.isEmpty ? "Input \(index + 1)" : name))
                index += 1
            }
        }
        return out
    }

    /// A file name for lane number `index`, safe on any disk.
    public func fileName(index: Int) -> String {
        let safe = name.map { $0.isLetter || $0.isNumber || " -_.".contains($0) ? $0 : "-" }
        let number = String(format: "%02d", index + 1)
        return "\(number) \(String(safe).trimmingCharacters(in: .whitespaces).prefix(48)).wav"
    }
}

/// Writes the armed lanes of a multichannel input into one 24-bit WAV each.
public final class MultitrackWriter {
    private let files: [(lane: RecordLane, file: AVAudioFile)]
    public let folder: URL

    public init(folder: URL, lanes: [RecordLane], sampleRate: Double) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        self.folder = folder
        files = try lanes.enumerated().filter(\.element.isArmed).map { index, lane in
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: lane.channels.count,
                AVLinearPCMBitDepthKey: 24, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
            ]
            let file = try AVAudioFile(forWriting: folder.appending(path: lane.fileName(index: index)), settings: settings,
                                       commonFormat: .pcmFormatFloat32, interleaved: false)
            return (lane, file)
        }
    }

    public var fileCount: Int { files.count }

    /// `buffer` holds every input channel, deinterleaved.
    public func write(_ buffer: AVAudioPCMBuffer) throws {
        guard let source = buffer.floatChannelData, buffer.frameLength > 0 else { return }
        let inputs = Int(buffer.format.channelCount)
        for (lane, file) in files where lane.channels.allSatisfy({ $0 < inputs }) {
            guard let part = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: buffer.frameLength),
                  let target = part.floatChannelData else { continue }
            part.frameLength = buffer.frameLength
            for (place, channel) in lane.channels.enumerated() {
                target[place].update(from: source[channel], count: Int(buffer.frameLength))
            }
            try file.write(from: part)
        }
    }

    /// A format with `channels` independent channels.
    public static func format(channels: Int, sampleRate: Double) -> AVAudioFormat? {
        guard channels > 0, let layout = AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_DiscreteInOrder | UInt32(channels)) else { return nil }
        return AVAudioFormat(standardFormatWithSampleRate: sampleRate, channelLayout: layout)
    }

    /// The device's buffers (one per stream, each interleaved Float32) as one deinterleaved buffer.
    public static func deinterleave(_ list: UnsafePointer<AudioBufferList>, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let streams = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: list))
        let frames = streams.filter { $0.mNumberChannels > 0 }
            .map { Int($0.mDataByteSize) / (MemoryLayout<Float32>.size * Int($0.mNumberChannels)) }.min() ?? 0
        guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)),
              let target = buffer.floatChannelData else { return nil }
        buffer.frameLength = AVAudioFrameCount(frames)
        let total = Int(format.channelCount)
        var channel = 0
        for stream in streams {
            let width = Int(stream.mNumberChannels)
            guard let data = stream.mData?.assumingMemoryBound(to: Float32.self) else { continue }
            for place in 0..<width where channel + place < total {
                for frame in 0..<frames { target[channel + place][frame] = data[frame * width + place] }
            }
            channel += width
        }
        return buffer
    }

    /// Loudest sample of each lane in `buffer`, 0...1.
    public static func peaks(_ buffer: AVAudioPCMBuffer, lanes: [RecordLane]) -> [Float] {
        guard let source = buffer.floatChannelData else { return lanes.map { _ in 0 } }
        let inputs = Int(buffer.format.channelCount)
        return lanes.map { lane in
            lane.channels.filter { $0 < inputs }.reduce(Float(0)) { peak, channel in
                var top = peak
                for frame in 0..<Int(buffer.frameLength) { top = max(top, abs(source[channel][frame])) }
                return min(top, 1)
            }
        }
    }
}
