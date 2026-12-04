import AVFoundation
import Foundation

/// How loud the voices should sit against the kick on a loud system.
public enum MixProfile: String, CaseIterable, Sendable, Identifiable {
    case club = "Club (Kick vorn)"
    case even = "Ausgeglichen"
    case soft = "Weiche Höhen"
    public var id: String { rawValue }

    /// Decibels below the bass drum.
    public func trim(for role: RytmTrackRole) -> Double {
        let club: Double = switch role {
        case .bd: 0
        case .sd: -4
        case .cp: -5
        case .rs: -9
        case .bt: -5
        case .lt, .mt, .ht: -8
        case .ch: -12
        case .oh: -11
        case .cy: -13
        case .cb: -13
        }
        switch self {
        case .club: return club
        case .even: return club / 2
        case .soft: return [.ch, .oh, .cy, .cb].contains(role) ? club - 4 : club
        }
    }
}

public struct MixSuggestion: Sendable, Equatable, Identifiable {
    public var track: Int
    public var measured: Double?
    public var oldLevel: Int
    public var newLevel: Int
    public var note: String
    public var id: Int { track }
}

public enum AutoMix {
    /// Assumed loudness of a track level against full level, in dB. Measuring again after applying closes the remaining gap.
    static func gain(_ level: Int) -> Double { 40 * log10(Double(max(level, 1)) / 127) }
    static func level(gain: Double) -> Int { Int((127 * pow(10, gain / 40)).rounded()) }
    /// Changes below this are not worth touching a mix for.
    static let tolerance = 1.0
    /// Never move a fader further than this at once.
    static let limit = 12.0

    /// A starting balance when nothing can be measured.
    public static func byRole(_ kit: RytmKit, profile: MixProfile, kickLevel: Int = 120) -> [MixSuggestion] {
        kit.tracks.map { track in
            guard !skips(track, kit) else { return kept(track, nil, "gesperrt oder stumm") }
            // Half the target spread: the sounds themselves already differ in loudness.
            let new = min(127, max(1, level(gain: gain(kickLevel) + profile.trim(for: track.role) / 2)))
            return MixSuggestion(track: track.trackNumber, measured: nil, oldLevel: track.level, newLevel: new, note: "nach Rolle")
        }
    }

    /// New levels from what each track measured, in dB full scale. Tracks that share one output give the same value.
    public static func balance(_ kit: RytmKit, measured: [Int: Double], profile: MixProfile) -> [MixSuggestion] {
        let heard = kit.tracks.filter { measured[$0.trackNumber] != nil && !skips($0, kit) }
        // Each voice says where the kick would have to be for the mix to be right as it stands; the kick decides if it played.
        let implied = heard.map { measured[$0.trackNumber]! - profile.trim(for: $0.role) }.sorted()
        guard !implied.isEmpty else { return kit.tracks.map { kept($0, measured[$0.trackNumber], "nichts gemessen") } }
        let reference = heard.first { $0.role == .bd }.map { measured[$0.trackNumber]! } ?? implied[implied.count / 2]

        var wanted: [Int: Double] = [:]
        for track in heard {
            let change = reference + profile.trim(for: track.role) - measured[track.trackNumber]!
            wanted[track.trackNumber] = abs(change) < tolerance ? gain(track.level) : gain(track.level) + min(max(change, -limit), limit)
        }
        // Faders end at 127: if one needs more, the whole mix comes down and keeps its balance.
        let over = max(0, wanted.values.max() ?? 0)
        return kit.tracks.map { track in
            guard !skips(track, kit) else { return kept(track, measured[track.trackNumber], "gesperrt oder stumm") }
            guard let target = wanted[track.trackNumber] else { return kept(track, nil, "still") }
            let new = min(127, max(1, level(gain: target - over)))
            return MixSuggestion(track: track.trackNumber, measured: measured[track.trackNumber], oldLevel: track.level, newLevel: new,
                                 note: new == track.level ? "passt" : new > track.level ? "lauter" : "leiser")
        }
    }

    private static func skips(_ track: RytmTrack, _ kit: RytmKit) -> Bool { kit.isLocked || track.isLocked || track.isMuted }

    private static func kept(_ track: RytmTrack, _ measured: Double?, _ note: String) -> MixSuggestion {
        MixSuggestion(track: track.trackNumber, measured: measured, oldLevel: track.level, newLevel: track.level, note: note)
    }

    /// The tracks an input named like "BD" or "CH/OH" carries.
    public static func tracks(inLane name: String) -> [Int] {
        let words = name.uppercased().split { !$0.isLetter }.map(String.init)
        guard !words.contains("MAIN") else { return [] }
        return RytmTrackRole.allCases.filter { words.contains($0.code) }.map(\.rawValue)
    }
}

/// Collects the loudness of every lane while something plays.
public struct LoudnessMeter: Sendable {
    private var blocks: [[Float]]
    public init(lanes: Int) { blocks = Array(repeating: [], count: lanes) }

    public mutating func add(_ buffer: AVAudioPCMBuffer, lanes: [RecordLane]) {
        guard let data = buffer.floatChannelData, buffer.frameLength > 0, blocks.count == lanes.count else { return }
        let inputs = Int(buffer.format.channelCount)
        for (index, lane) in lanes.enumerated() {
            let channels = lane.channels.filter { $0 < inputs }
            guard !channels.isEmpty, blocks[index].count < 100_000 else { continue }
            var sum: Float = 0
            for channel in channels {
                for frame in 0..<Int(buffer.frameLength) { sum += data[channel][frame] * data[channel][frame] }
            }
            blocks[index].append(sum / Float(channels.count * Int(buffer.frameLength)))
        }
    }

    /// dB full scale of each lane's louder half, so pauses between hits do not count. Nil for a silent lane.
    public func loudness() -> [Double?] {
        blocks.map { values in
            let sounding = values.filter { $0 > 1e-6 }.sorted(by: >)
            guard !sounding.isEmpty else { return nil }
            let top = sounding.prefix(max(1, sounding.count / 2))
            return 10 * log10(Double(top.reduce(0, +)) / Double(top.count))
        }
    }
}
