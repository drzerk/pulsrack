import Foundation

/// The names the Rytm shows instead of numbers.
public enum ValueNames {
    public static let filterTypes = ["LP2", "LP1", "BP", "HP1", "HP2", "BS", "PK"]
    public static let lfoWaves = ["TRI", "SIN", "SQR", "SAW", "EXP", "RMP", "RND"]
    public static let lfoModes = ["FREE", "TRIG", "HOLD", "ONE", "HALF"]
    public static let lfoMultipliers = ["×1", "×2", "×4", "×8", "×16", "×32", "×64", "×128", "×256", "×512", "×1k", "×2k",
                                        "·1", "·2", "·4", "·8", "·16", "·32", "·64", "·128", "·256", "·512", "·1k", "·2k"]
    public static let compressorAttacks = [".03ms", ".1ms", ".3ms", "1ms", "3ms", "10ms", "30ms"]
    public static let compressorReleases = ["0.1s", "0.2s", "0.4s", "0.6s", "1s", "2s", "A1", "A2"]
    public static let compressorRatios = ["1:2", "1:4", "1:8", "MAX"]
    public static let compressorSidechains = ["OFF", "LPF", "HPF", "HIT"]

    private static let soundDestinations: [Int: String] = [
        8: "SMP TUN", 9: "SMP FIN", 10: "SMP SLT", 11: "SMP BR", 12: "SMP STA", 13: "SMP END", 14: "SMP LOP", 15: "SMP LEV",
        16: "FLT ATK", 17: "FLT SUS", 18: "FLT DEC", 19: "FLT REL", 20: "FLT FRQ", 21: "FLT RES", 22: "FLT TYP", 23: "FLT ENV",
        24: "AMP ATK", 25: "AMP HLD", 26: "AMP DEC", 27: "AMP OVR", 28: "DEL SND", 29: "REV SND", 30: "PAN", 31: "VOLUME",
        32: "ACCENT", 33: "LFO SPD", 34: "LFO MUL", 35: "LFO FAD", 36: "LFO DST", 37: "LFO WAV", 38: "LFO SPH",
        39: "LFO MOD", 40: "LFO DEP", 41: "NONE",
    ]

    private static let fxDestinations: [Int: String] = [
        0: "DEL TIM", 1: "DEL X", 2: "DEL WID", 3: "DEL FDB", 4: "DEL HPF", 5: "DEL LPF", 6: "DEL REV", 7: "DEL VOL",
        8: "DEL OVR", 10: "REV PRE", 11: "REV DEC", 12: "REV FRQ", 13: "REV GAI", 14: "REV HPF", 15: "REV LPF",
        16: "REV VOL", 18: "DST AMT", 19: "DST SYM", 21: "CMP THR", 22: "CMP ATK", 23: "CMP REL", 24: "CMP RAT",
        25: "CMP SEQ", 26: "CMP MUP", 27: "CMP MIX", 28: "CMP VOL", 37: "NONE",
    ]

    static func soundDestination(_ code: Int, machine: RytmMachine?) -> String? {
        if (0..<8).contains(code) {
            let spec = machine?.synthParameters.first { $0.slot == code }
            return "SYN \(spec?.shortName ?? String(code + 1))"
        }
        return soundDestinations[code]
    }

    static func fxDestination(_ code: Int) -> String? { fxDestinations[code] }
}

extension RytmParameter {
    /// What the device shows for this value. `machine` names the synth targets of a sound's LFO.
    public func displayValue(machine: RytmMachine? = nil) -> String {
        func pick(_ list: [String]) -> String { list.indices.contains(value) ? list[value] : formattedValue }
        switch name {
        case "Filter Mode": return pick(ValueNames.filterTypes)
        case "LFO Waveform", "FX LFO Waveform": return pick(ValueNames.lfoWaves)
        case "LFO Trig Mode", "FX LFO Trig Mode": return pick(ValueNames.lfoModes)
        case "LFO Multiplier", "FX LFO Multiplier": return pick(ValueNames.lfoMultipliers)
        case "Compressor Attack": return pick(ValueNames.compressorAttacks)
        case "Compressor Release": return pick(ValueNames.compressorReleases)
        case "Compressor Ratio": return pick(ValueNames.compressorRatios)
        case "Compressor SEQ": return pick(ValueNames.compressorSidechains)
        case "LFO Destination": return ValueNames.soundDestination(value, machine: machine) ?? formattedValue
        case "FX LFO Destination": return ValueNames.fxDestination(value) ?? formattedValue
        default: return formattedValue
        }
    }
}
