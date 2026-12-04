import PulsrackKit

/// German labels for choices whose raw values are saved or sent elsewhere and must not change.
extension RigMode {
    var title: String { self == .dual ? "BEIDE" : rawValue }
}

extension MusicalScale {
    var title: String {
        switch self {
        case .minor: "Moll"
        case .major: "Dur"
        case .phrygian: "Phrygisch"
        case .dorian: "Dorisch"
        case .pentatonicMinor: "Moll-Pent."
        case .chromatic: "Chromatisch"
        }
    }
}

extension HardwarePadMode {
    var title: String {
        switch self {
        case .track: "Spur"
        case .lock: "Sperre"
        default: rawValue
        }
    }
}

extension A4PadMode {
    var title: String {
        switch self {
        case .track: "Spur"
        case .lock: "Sperre"
        case .mute: rawValue
        }
    }
}
