import Foundation

// Taken over from PatchwERK (FourMap.swift, Parameter.swift). CC and NRPN numbers
// come from the Analog Four MKII user manual, appendix D. Not tested on hardware.


/// One adjustable value on a device, with the MIDI messages that set it.
public struct A4Parameter: Identifiable, Equatable, Sendable {
    public enum Address: Hashable, Sendable {
        case cc(UInt8)
        /// A 14-bit value across two controllers.
        case cc14(UInt8, UInt8)
        case nrpn(UInt8, UInt8)
    }

    public struct Choice: Equatable, Sendable {
        public let value: Int
        public let label: String
    }

    /// Stable within a device, for example "flt.frq" or "syn.2".
    public let id: String
    public let short: String
    public let name: String
    /// The values as shown. The MIDI value is the shown value plus `offset`.
    public let range: ClosedRange<Int>
    public let standard: Int
    public let offset: Int
    public let address: Address
    public let choices: [Choice]
    /// Where the value sits in a sound or in a kit's effect block (Rytm).
    public let rawOffset: Int?

    public init(_ id: String, _ short: String, _ name: String, range: ClosedRange<Int> = 0...127,
                standard: Int = 0, offset: Int = 0, address: Address, choices: [String] = [],
                labeled: [Choice] = [], raw: Int? = nil) {
        self.id = id
        self.short = short
        self.name = name
        let all = labeled.isEmpty ? choices.enumerated().map { Choice(value: $0.offset, label: $0.element) } : labeled
        self.choices = all
        self.range = choices.isEmpty ? range : 0...(choices.count - 1)
        self.standard = standard
        self.offset = offset
        self.address = address
        self.rawOffset = raw
    }

    /// A value around zero: shown -64...63, sent 0...127.
    public static func bipolar(_ id: String, _ short: String, _ name: String, range: ClosedRange<Int> = -64...63,
                               standard: Int = 0, address: Address, raw: Int? = nil) -> A4Parameter {
        A4Parameter(id, short, name, range: range, standard: standard, offset: 64, address: address, raw: raw)
    }

    public func clamp(_ value: Int) -> Int { min(max(value, range.lowerBound), range.upperBound) }

    public func text(_ value: Int) -> String {
        if let choice = choices.first(where: { $0.value == value }) { return choice.label }
        return offset != 0 && value > 0 ? "+\(value)" : "\(value)"
    }

    /// The messages that set `value` on MIDI channel `channel` (0...15).
    public func messages(_ value: Int, channel: Int) -> [[UInt8]] {
        let status = UInt8(0xB0 | (channel & 0x0F))
        let shown = clamp(value)
        switch address {
        case .cc(let number):
            return [[status, number, UInt8(min(max(shown + offset, 0), 127))]]
        case .cc14(let high, let low):
            let wire = min(max((shown + 128) * 64, 0), 0x3FFF)
            return [[status, high, UInt8(wire >> 7)], [status, low, UInt8(wire & 0x7F)]]
        case .nrpn(let msb, let lsb):
            return [[status, 99, msb], [status, 98, lsb], [status, 6, UInt8(min(max(shown + offset, 0), 127))]]
        }
    }
}

public struct A4ParameterPage: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let parameters: [A4Parameter]

    public init(_ id: String, _ title: String, _ parameters: [A4Parameter]) {
        self.id = id
        self.title = title
        self.parameters = parameters
    }
}


/// The Analog Four MKII's parameters. CC and NRPN numbers: user manual, appendix D.
/// Values are the MIDI values; knobs around a middle are shown -64...63.
public enum A4Map {
    public static let trackShorts = ["T1", "T2", "T3", "T4", "FX"]
    public static let trackNames = ["Synth 1", "Synth 2", "Synth 3", "Synth 4", "Effects"]
    public static let fxTrack = 4

    public static let trackLevel = A4Parameter("level", "LEV", "Track Level", standard: 100, address: .cc(95))
    public static let mute = A4Parameter("mute", "MUT", "Mute", range: 0...1, address: .cc(94))

    private static func cc(_ id: String, _ short: String, _ name: String, _ number: UInt8, _ standard: Int = 0) -> A4Parameter {
        A4Parameter(id, short, name, standard: standard, address: .cc(number))
    }
    private static func bi(_ id: String, _ short: String, _ name: String, _ number: UInt8) -> A4Parameter {
        .bipolar(id, short, name, address: .cc(number))
    }
    private static func nr(_ id: String, _ short: String, _ name: String, _ lsb: UInt8, page: UInt8 = 1) -> A4Parameter {
        A4Parameter(id, short, name, address: .nrpn(page, lsb))
    }
    private static func nb(_ id: String, _ short: String, _ name: String, _ lsb: UInt8, page: UInt8 = 1) -> A4Parameter {
        .bipolar(id, short, name, address: .nrpn(page, lsb))
    }

    private static func oscillator(_ n: Int, _ cc0: UInt8, _ pitch: UInt8, _ nrpn: UInt8) -> A4ParameterPage {
        let id = "osc\(n)"
        return A4ParameterPage(id, "OSC\(n)", [
            cc("\(id).tun", "TUN", "Osc \(n) Pitch", pitch, 64),
            nb("\(id).det", "DET", "Osc \(n) Detune", nrpn + 2),
            nr("\(id).trk", "TRK", "Osc \(n) Keytracking", nrpn + 3),
            cc("\(id).lev", "LEV", "Osc \(n) Level", cc0, 100),
            cc("\(id).wav", "WAV", "Osc \(n) Waveform", cc0 + 1),
            cc("\(id).sub", "SUB", "Osc \(n) Sub Oscillator", cc0 + 2),
            cc("\(id).pw", "PW", "Osc \(n) Pulsewidth", cc0 + 3, 64),
            cc("\(id).spd", "SPD", "Osc \(n) PWM Speed", cc0 + 4),
            cc("\(id).pwm", "PWM", "Osc \(n) PWM Depth", cc0 + 5),
        ])
    }

    private static func envelope(_ id: String, _ title: String, _ first: UInt8) -> [A4Parameter] {
        [cc("\(id).atk", "ATK", "\(title) Attack", first),
         cc("\(id).dec", "DEC", "\(title) Decay", first + 1, 64),
         cc("\(id).sus", "SUS", "\(title) Sustain", first + 2),
         cc("\(id).rel", "REL", "\(title) Release", first + 3, 64)]
    }

    private static func modulation(_ id: String, _ title: String, _ cc: UInt8, _ nrpn: UInt8) -> [A4Parameter] {
        [nr("\(id).dsa", "DSA", "\(title) Destination A", nrpn),
         bi("\(id).dpa", "DPA", "\(title) Depth A", cc),
         nr("\(id).dsb", "DSB", "\(title) Destination B", nrpn + 2),
         bi("\(id).dpb", "DPB", "\(title) Depth B", cc + 1)]
    }

    private static func lfo(_ n: Int, _ speed: UInt8, _ depth: UInt8, _ nrpn: UInt8) -> A4ParameterPage {
        let id = "lfo\(n)"
        return A4ParameterPage(id, "LFO\(n)", [
            bi("\(id).spd", "SPD", "LFO \(n) Speed", speed),
            cc("\(id).mul", "MUL", "LFO \(n) Multiplier", speed + 1),
            nb("\(id).fad", "FAD", "LFO \(n) Fade", nrpn + 2),
            nr("\(id).sph", "SPH", "LFO \(n) Start Phase", nrpn + 3),
            nr("\(id).mod", "MOD", "LFO \(n) Mode", nrpn + 4),
            nr("\(id).wav", "WAV", "LFO \(n) Waveform", nrpn + 5),
        ] + modulation(id, "LFO \(n)", depth, nrpn + 6))
    }

    public static let synthPages: [A4ParameterPage] = [
        oscillator(1, 69, 16, 0),
        A4ParameterPage("noise", "NOISE", [
            cc("noi.smh", "S&H", "Noise Sample and Hold", 75),
            bi("noi.fad", "FAD", "Noise Fade", 76),
            cc("noi.lev", "LEV", "Noise Level", 77),
        ]),
        oscillator(2, 78, 17, 20),
        A4ParameterPage("com", "OSC 1+2", [
            nr("com.am1", "AM1", "Osc 1 AM", 30), nr("com.smd", "SMD", "Sync Mode", 31),
            cc("com.snc", "SNC", "Sync Amount", 84), cc("com.bnd", "BND", "Bend Amount", 85, 64),
            cc("com.sli", "SLI", "Slide Time", 5), nr("com.am2", "AM2", "Osc 2 AM", 35),
            nr("com.syn", "TRG", "Note Sync", 36), nb("com.vfd", "FAD", "Vibrato Fade", 37),
            cc("com.vsp", "SPD", "Vibrato Speed", 87), cc("com.vib", "VIB", "Vibrato Depth", 88),
        ]),
        A4ParameterPage("flt", "FILTER", [
            cc("f1.frq", "FRQ1", "Filter 1 Frequency", 18, 127), cc("f1.res", "RES1", "Filter 1 Resonance", 89),
            bi("f.ovr", "OVR", "Filter Overdrive", 86), nr("f1.trk", "TRK1", "Filter 1 Keytracking", 43),
            bi("f1.env", "DEP1", "Filter 1 Envelope Depth", 102),
            cc("f2.frq", "FRQ2", "Filter 2 Frequency", 19), cc("f2.res", "RES2", "Filter 2 Resonance", 90),
            nr("f2.typ", "TYP2", "Filter 2 Type", 47), nr("f2.trk", "TRK2", "Filter 2 Keytracking", 48),
            bi("f2.env", "DEP2", "Filter 2 Envelope Depth", 103),
        ]),
        A4ParameterPage("amp", "AMP", envelope("amp", "Amp", 104) + [
            nr("amp.shp", "SHP", "Amp Envelope Shape", 54), cc("amp.cho", "CHO", "Chorus Send", 91),
            cc("amp.del", "DEL", "Delay Send", 92), cc("amp.rev", "REV", "Reverb Send", 93),
            bi("amp.pan", "PAN", "Pan", 10), cc("amp.vol", "VOL", "Volume", 7, 100),
        ]),
        A4ParameterPage("envf", "ENVF", envelope("envf", "Filter Envelope", 108) + [
            nr("envf.shp", "SHP", "Filter Envelope Shape", 64), nr("envf.len", "LEN", "Filter Envelope Gate Length", 65),
        ] + modulation("envf", "Filter Envelope", 20, 66)),
        A4ParameterPage("env2", "ENV2", envelope("env2", "Envelope 2", 112) + [
            nr("env2.shp", "SHP", "Envelope 2 Shape", 74), nr("env2.len", "LEN", "Envelope 2 Gate Length", 75),
        ] + modulation("env2", "Envelope 2", 22, 76)),
        lfo(1, 116, 24, 80),
        lfo(2, 118, 26, 90),
    ]

    private static func effect(_ id: String, _ title: String, _ items: [(String, String, UInt8)]) -> A4ParameterPage {
        A4ParameterPage(id, title, items.map { nr("\(id).\($0.0.lowercased())", $0.0, "\(title.capitalized) \($0.1)", $0.2, page: 2) })
    }

    public static let fxPages: [A4ParameterPage] = [
        effect("cho", "CHORUS", [("PRE", "Predelay", 40), ("SPD", "Speed", 41), ("DEP", "Depth", 42), ("WID", "Width", 43),
                                 ("FDB", "Feedback", 44), ("HPF", "Highpass", 45), ("LPF", "Lowpass", 46),
                                 ("DEL", "Delay Send", 47), ("REV", "Reverb Send", 48), ("VOL", "Send Level", 49)]),
        effect("del", "DELAY", [("TIM", "Time", 50), ("MOD", "Mode", 51), ("WID", "Width", 53), ("FDB", "Feedback", 54),
                                ("HPF", "Highpass", 55), ("LPF", "Lowpass", 56), ("OVR", "Overdrive", 57),
                                ("REV", "Reverb Send", 58), ("VOL", "Send Level", 59)]),
        effect("rev", "REVERB", [("PRE", "Predelay", 60), ("DEC", "Decay", 61), ("FRQ", "Shelving Frequency", 62),
                                 ("GAI", "Shelving Gain", 63), ("HPF", "Highpass", 65), ("LPF", "Lowpass", 66),
                                 ("VOL", "Send Level", 69)]),
    ]

    public static func pages(track: Int) -> [A4ParameterPage] { track == fxTrack ? fxPages : synthPages }
}

extension A4Map {
    private static let index: [String: A4Parameter] = Dictionary(
        (synthPages + fxPages).flatMap(\.parameters).map { ($0.id, $0) },
        uniquingKeysWith: { first, _ in first }
    )

    public static func parameter(_ id: String) -> A4Parameter? { index[id] }

    public static func page(_ id: String) -> A4ParameterPage? { (synthPages + fxPages).first { $0.id == id } }

    /// Short name with its page, for lists and menus.
    public static func label(_ id: String) -> String { parameter(id)?.name ?? "Unused" }
}
