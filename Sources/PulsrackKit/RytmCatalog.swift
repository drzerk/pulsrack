import Foundation

/// Analog Rytm OS 1.70 track definitions (Tracks 1–12).
public enum RytmTrackRole: Int, CaseIterable, Codable, Sendable, Identifiable {
    case bd = 1
    case sd = 2
    case rs = 3
    case cp = 4
    case bt = 5
    case lt = 6
    case mt = 7
    case ht = 8
    case ch = 9
    case oh = 10
    case cy = 11
    case cb = 12

    public var id: Int { rawValue }

    public var code: String {
        switch self {
        case .bd: "BD"
        case .sd: "SD"
        case .rs: "RS"
        case .cp: "CP"
        case .bt: "BT"
        case .lt: "LT"
        case .mt: "MT"
        case .ht: "HT"
        case .ch: "CH"
        case .oh: "OH"
        case .cy: "CY"
        case .cb: "CB"
        }
    }

    public var title: String {
        switch self {
        case .bd: "Bass Drum"
        case .sd: "Snare Drum"
        case .rs: "Rimshot"
        case .cp: "Hand Clap"
        case .bt: "Bass Tom"
        case .lt: "Low Tom"
        case .mt: "Mid Tom"
        case .ht: "High Tom"
        case .ch: "Closed Hat"
        case .oh: "Open Hat"
        case .cy: "Cymbal"
        case .cb: "Cowbell"
        }
    }

    /// Shared analog voice choke partner, if any.
    public var chokePartner: RytmTrackRole? {
        switch self {
        case .rs: .cp
        case .cp: .rs
        case .ch: .oh
        case .oh: .ch
        case .cy: .cb
        case .cb: .cy
        default: nil
        }
    }

    public var defaultMachine: RytmMachine {
        switch self {
        case .bd: .bdHard
        case .sd: .sdClassic
        case .rs: .rsClassic
        case .cp: .cpClassic
        case .bt: .btClassic
        case .lt, .mt, .ht: .xtClassic
        case .ch: .chClassic
        case .oh: .ohClassic
        case .cy: .cyClassic
        case .cb: .cbClassic
        }
    }

    /// Exact Analog Rytm OS 1.70 allowed synthesis machines per hardware voice circuit.
    public var allowedMachines: [RytmMachine] {
        switch self {
        case .bd, .sd:
            [
                .bdHard, .bdClassic, .bdFM, .bdPlastic, .bdSilky, .bdSharp, .bdAcoustic,
                .sdHard, .sdClassic, .sdFM, .sdNatural, .sdAcoustic,
                .syDualVCO, .syRaw, .syChip,
                .utNoise, .utImpulse, .disable,
            ]
        case .rs, .cp:
            [
                .rsHard, .rsClassic, .cpClassic,
                .bdHard, .bdClassic, .bdFM, .bdPlastic, .bdSilky, .bdSharp, .bdAcoustic,
                .sdHard, .sdClassic, .sdFM, .sdNatural, .sdAcoustic,
                .syDualVCO, .syRaw, .syChip,
                .utNoise, .utImpulse, .disable,
            ]
        case .bt:
            [.btClassic, .syRaw, .utNoise, .utImpulse, .disable]
        case .lt, .mt, .ht:
            [.xtClassic, .utNoise, .utImpulse, .disable]
        case .ch, .oh:
            [.chClassic, .ohClassic, .chMetallic, .ohMetallic, .hhBasic, .hhLab, .utNoise, .utImpulse, .disable]
        case .cy, .cb:
            [.cyClassic, .cbClassic, .cyMetallic, .cbMetallic, .cyRide, .hhLab, .utNoise, .utImpulse, .disable]
        }
    }
}

/// All 34 Analog Rytm OS 1.70 synthesis engines.
/// Raw values are the machine numbers the device uses in kit data and on CC 15.
public enum RytmMachine: Int, CaseIterable, Codable, Sendable, Identifiable {
    case bdHard = 0
    case bdClassic = 1
    case sdHard = 2
    case sdClassic = 3
    case rsHard = 4
    case rsClassic = 5
    case cpClassic = 6
    case btClassic = 7
    case xtClassic = 8
    case chClassic = 9
    case ohClassic = 10
    case cyClassic = 11
    case cbClassic = 12
    case bdFM = 13
    case sdFM = 14
    case utNoise = 15
    case utImpulse = 16
    case chMetallic = 17
    case ohMetallic = 18
    case cyMetallic = 19
    case cbMetallic = 20
    case bdPlastic = 21
    case bdSilky = 22
    case sdNatural = 23
    case hhBasic = 24
    case cyRide = 25
    case bdSharp = 26
    case disable = 27
    case syDualVCO = 28
    case syChip = 29
    case bdAcoustic = 30
    case sdAcoustic = 31
    case syRaw = 32
    case hhLab = 33

    public var id: Int { rawValue }

    public var name: String {
        switch self {
        case .bdHard: "BD Hard"
        case .bdClassic: "BD Classic"
        case .sdHard: "SD Hard"
        case .sdClassic: "SD Classic"
        case .rsHard: "RS Hard"
        case .rsClassic: "RS Classic"
        case .cpClassic: "CP Classic"
        case .btClassic: "BT Classic"
        case .xtClassic: "XT Classic"
        case .chClassic: "CH Classic"
        case .ohClassic: "OH Classic"
        case .cyClassic: "CY Classic"
        case .cbClassic: "CB Classic"
        case .bdFM: "BD FM"
        case .sdFM: "SD FM"
        case .utNoise: "UT Noise"
        case .utImpulse: "UT Impulse"
        case .chMetallic: "CH Metallic"
        case .ohMetallic: "OH Metallic"
        case .cyMetallic: "CY Metallic"
        case .cbMetallic: "CB Metallic"
        case .bdPlastic: "BD Plastic"
        case .bdSilky: "BD Silky"
        case .sdNatural: "SD Natural"
        case .hhBasic: "HH Basic"
        case .cyRide: "CY Ride"
        case .bdSharp: "BD Sharp"
        case .disable: "Disable"
        case .syDualVCO: "SY Dual VCO"
        case .syRaw: "SY Raw"
        case .syChip: "SY Chip"
        case .bdAcoustic: "BD Acoustic"
        case .sdAcoustic: "SD Acoustic"
        case .hhLab: "HH Lab"
        }
    }

    public var shortCode: String {
        switch self {
        case .bdHard: "BDHD"
        case .bdClassic: "BDCL"
        case .sdHard: "SDHD"
        case .sdClassic: "SDCL"
        case .rsHard: "RSHD"
        case .rsClassic: "RSCL"
        case .cpClassic: "CPCL"
        case .btClassic: "BTCL"
        case .xtClassic: "XTCL"
        case .chClassic: "CHCL"
        case .ohClassic: "OHCL"
        case .cyClassic: "CYCL"
        case .cbClassic: "CBCL"
        case .bdFM: "BDFM"
        case .sdFM: "SDFM"
        case .utNoise: "NOIS"
        case .utImpulse: "PULS"
        case .chMetallic: "CHMT"
        case .ohMetallic: "OHMT"
        case .cyMetallic: "CYMT"
        case .cbMetallic: "CBMT"
        case .bdPlastic: "BDPL"
        case .bdSilky: "BDSI"
        case .sdNatural: "SDNA"
        case .hhBasic: "HHBA"
        case .cyRide: "CYRD"
        case .bdSharp: "BDSH"
        case .disable: "OFF"
        case .syDualVCO: "DVCO"
        case .syRaw: "SRAW"
        case .syChip: "CHIP"
        case .bdAcoustic: "BDAC"
        case .sdAcoustic: "SDAC"
        case .hhLab: "HHLB"
        }
    }

    public var isOS170Addition: Bool { rawValue >= 29 }

    /// In the order the device shows them. `slot` is the place in the sound data
    /// (Synth destination 0...7, CC 16...23). Table: user manual and libanalogrytm (MIT).
    public var synthParameters: [ParameterSpec] {
        switch self {
        case .disable:
            []
        case .bdHard:
            [
                .init("BDHD Tune", "TUN", -64, 63, 0, slot: 1),
                .init("BDHD Sweep Time", "SWT", 0, 127, 42, slot: 4),
                .init("BDHD Snap", "SNP", 0, 127, 32, slot: 5),
                .init("BDHD Decay", "DEC", 0, 127, 64, slot: 2),
                .init("BDHD Waveform", "WAV", 0, 2, 0, slot: 6),
                .init("BDHD Hold", "HLD", 0, 127, 16, slot: 3),
                .init("BDHD Tick Level", "TIC", 0, 127, 28, slot: 7),
                .init("BDHD Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .bdClassic:
            [
                .init("BDCL Tune", "TUN", -64, 63, 0, slot: 1),
                .init("BDCL Sweep Time", "SWT", 0, 127, 40, slot: 4),
                .init("BDCL Sweep Depth", "SWD", 0, 127, 48, slot: 5),
                .init("BDCL Decay", "DEC", 0, 127, 68, slot: 2),
                .init("BDCL Waveform", "WAV", 0, 2, 0, slot: 6),
                .init("BDCL Hold", "HLD", 0, 127, 12, slot: 3),
                .init("BDCL Transient", "TRA", 0, 127, 2, slot: 7),
                .init("BDCL Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .sdHard:
            [
                .init("SDHD Tune", "TUN", -64, 63, 0, slot: 1),
                .init("SDHD Sweep Time", "SWT", 0, 127, 32, slot: 7),
                .init("SDHD Sweep Depth", "SWD", 0, 127, 44, slot: 3),
                .init("SDHD Decay", "DEC", 0, 127, 52, slot: 2),
                .init("SDHD Tick Level", "TIC", 0, 127, 40, slot: 4),
                .init("SDHD Noise Decay", "NOD", 0, 127, 58, slot: 5),
                .init("SDHD Noise Level", "NOL", 0, 127, 76, slot: 6),
                .init("SDHD Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .sdClassic:
            [
                .init("SDCL Tune", "TUN", -64, 63, 0, slot: 1),
                .init("SDCL Detune", "DET", 0, 127, 28, slot: 3),
                .init("SDCL Osc Balance", "BAL", -64, 63, 0, slot: 7),
                .init("SDCL Decay", "DEC", 0, 127, 48, slot: 2),
                .init("SDCL Snap", "SNP", 0, 127, 64, slot: 4),
                .init("SDCL Noise Decay", "NOD", 0, 127, 56, slot: 5),
                .init("SDCL Noise Level", "NOL", 0, 127, 80, slot: 6),
                .init("SDCL Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .rsHard:
            [
                .init("RSHD Tune", "TUN", -64, 63, 0, slot: 1),
                .init("RSHD Sweep Time", "SWT", 0, 127, 24, slot: 7),
                .init("RSHD Sweep Depth", "SWD", 0, 127, 36, slot: 3),
                .init("RSHD Decay", "DEC", 0, 127, 32, slot: 2),
                .init("RSHD Symmetry", "SYM", -64, 63, 63, slot: 6),
                .init("RSHD Tick Level", "TIC", 0, 127, 50, slot: 4),
                .init("RSHD Noise Level", "NOL", 0, 127, 24, slot: 5),
                .init("RSHD Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .rsClassic:
            [
                .init("RSCL Tune Osc 1", "T1", -64, 63, 0, slot: 1),
                .init("RSCL Tune Osc 2", "T2", -64, 63, 7, slot: 4),
                .init("RSCL Osc Balance", "BAL", 0, 127, 0, slot: 3),
                .init("RSCL Decay", "DEC", 0, 127, 28, slot: 2),
                .init("RSCL Symmetry", "SYM", -64, 63, 0, slot: 5),
                .init("RSCL Tick Level", "TIC", 0, 127, 48, slot: 7),
                .init("RSCL Noise Level", "NOL", 0, 127, 20, slot: 6),
                .init("RSCL Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .cpClassic:
            [
                .init("CPCL Clap Rate", "RAT", 0, 127, 48, slot: 4),
                .init("CPCL Clap Number", "NUM", 0, 127, 40, slot: 3),
                .init("CPCL Random Claps", "RND", 0, 127, 24, slot: 6),
                .init("CPCL Clap Decay", "CPD", 0, 127, 44, slot: 7),
                .init("CPCL Noise Tone", "TON", 0, 127, 64, slot: 1),
                .init("CPCL Noise Decay", "NOD", 0, 127, 56, slot: 2),
                .init("CPCL Noise Level", "NOL", 0, 127, 84, slot: 5),
                .init("CPCL Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .btClassic:
            [
                .init("BTCL Tune", "TUN", -64, 63, 0, slot: 1),
                .init("BTCL Sweep Depth", "SWD", 0, 127, 64, slot: 3),
                .init("BTCL Decay", "DEC", 0, 127, 68, slot: 2),
                .init("BTCL Snap Type", "SNP", 0, 3, 1, slot: 5),
                .init("BTCL Noise Level", "NOL", 0, 127, 18, slot: 4),
                .init("BTCL Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .xtClassic:
            [
                .init("XTCL Tune", "TUN", -64, 63, 0, slot: 1),
                .init("XTCL Sweep Time", "SWT", 0, 127, 36, slot: 4),
                .init("XTCL Sweep Depth", "SWD", 0, 127, 42, slot: 3),
                .init("XTCL Decay", "DEC", 0, 127, 54, slot: 2),
                .init("XTCL Noise Tone", "TON", -64, 63, 0, slot: 7),
                .init("XTCL Noise Decay", "NOD", 0, 127, 24, slot: 5),
                .init("XTCL Noise Level", "NOL", 0, 127, 20, slot: 6),
                .init("XTCL Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .chClassic:
            [
                .init("CHCL Tune", "TUN", -64, 63, 0, slot: 1),
                .init("CHCL Decay", "DEC", 0, 127, 28, slot: 2),
                .init("CHCL Noise Color", "COL", -64, 63, 8, slot: 3),
                .init("CHCL Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .ohClassic:
            [
                .init("OHCL Tune", "TUN", -64, 63, 0, slot: 1),
                .init("OHCL Decay", "DEC", 0, 127, 72, slot: 2),
                .init("OHCL Noise Color", "COL", -64, 63, 8, slot: 3),
                .init("OHCL Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .cyClassic:
            [
                .init("CYCL Tune", "TUN", -64, 63, 0, slot: 1),
                .init("CYCL Tone", "TON", -64, 63, 0, slot: 4),
                .init("CYCL Decay", "DEC", 0, 127, 84, slot: 2),
                .init("CYCL Noise Color", "COL", -64, 63, 0, slot: 3),
                .init("CYCL Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .cbClassic:
            [
                .init("CBCL Tune", "TUN", -64, 63, 0, slot: 1),
                .init("CBCL Decay", "DEC", 0, 127, 44, slot: 2),
                .init("CBCL Detune", "DET", 0, 127, 28, slot: 3),
                .init("CBCL Pulse Width 1", "PW1", -64, 63, 0, slot: 4),
                .init("CBCL Pulse Width 2", "PW2", -64, 63, 0, slot: 5),
                .init("CBCL Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .bdFM:
            [
                .init("BDFM Tune", "TUN", -64, 63, 0, slot: 1),
                .init("BDFM Sweep Time", "SWT", 0, 127, 36, slot: 4),
                .init("BDFM FM Decay", "FMD", 0, 127, 40, slot: 6),
                .init("BDFM Decay", "DEC", 0, 127, 64, slot: 2),
                .init("BDFM FM Tune", "FMT", -64, 63, 0, slot: 7),
                .init("BDFM FM Sweep Time", "FMS", 0, 127, 32, slot: 5),
                .init("BDFM FM Amount", "FMA", 0, 127, 44, slot: 3),
                .init("BDFM Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .sdFM:
            [
                .init("SDFM Tune", "TUN", -64, 63, 0, slot: 1),
                .init("SDFM FM Tune", "FMT", -64, 63, 12, slot: 3),
                .init("SDFM FM Decay", "FMD", 0, 127, 36, slot: 4),
                .init("SDFM Decay", "DEC", 0, 127, 48, slot: 2),
                .init("SDFM FM Amount", "FMA", 0, 127, 54, slot: 7),
                .init("SDFM Noise Decay", "NOD", 0, 127, 52, slot: 5),
                .init("SDFM Noise Level", "NOL", 0, 127, 64, slot: 6),
                .init("SDFM Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .utNoise:
            [
                .init("NOIS Lowpass", "LPF", 0, 127, 96, slot: 1),
                .init("NOIS Lowpass Resonance", "LPQ", 0, 127, 16, slot: 4),
                .init("NOIS Attack", "ATK", 0, 127, 0, slot: 5),
                .init("NOIS Decay", "DEC", 0, 127, 48, slot: 2),
                .init("NOIS Highpass", "HPF", 0, 127, 24, slot: 3),
                .init("NOIS Sweep Depth", "SWD", -64, 63, 0, slot: 7),
                .init("NOIS Sweep Time", "SWT", 0, 127, 32, slot: 6),
                .init("NOIS Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .utImpulse:
            [
                .init("PULS Attack", "ATK", 0, 127, 0, slot: 1),
                .init("PULS Decay", "DEC", 0, 127, 20, slot: 2),
                .init("PULS Polarity", "POL", 0, 1, 0, slot: 7),
                .init("PULS Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .chMetallic:
            [
                .init("CHMT Tune", "TUN", -64, 63, 0, slot: 1),
                .init("CHMT Decay", "DEC", 0, 127, 26, slot: 2),
                .init("CHMT Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .ohMetallic:
            [
                .init("OHMT Tune", "TUN", -64, 63, 0, slot: 1),
                .init("OHMT Decay", "DEC", 0, 127, 74, slot: 2),
                .init("OHMT Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .cyMetallic:
            [
                .init("CYMT Tune", "TUN", -64, 63, 0, slot: 1),
                .init("CYMT Tone", "TON", -64, 63, 0, slot: 3),
                .init("CYMT Transient Decay", "TRD", 0, 127, 64, slot: 4),
                .init("CYMT Decay", "DEC", 0, 127, 88, slot: 2),
                .init("CYMT Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .cbMetallic:
            [
                .init("CBMT Tune", "TUN", -64, 63, 0, slot: 1),
                .init("CBMT Decay", "DEC", 0, 127, 46, slot: 2),
                .init("CBMT Detune", "DET", 0, 127, 12, slot: 3),
                .init("CBMT Pulse Width 1", "PW1", -64, 63, 0, slot: 4),
                .init("CBMT Pulse Width 2", "PW2", -64, 63, 0, slot: 5),
                .init("CBMT Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .bdPlastic:
            [
                .init("BDPL Tune", "TUN", -64, 63, 0, slot: 1),
                .init("BDPL Sweep Time", "SWT", 0, 127, 40, slot: 5),
                .init("BDPL Sweep Depth", "SWD", 0, 127, 52, slot: 6),
                .init("BDPL Decay", "DEC", 0, 127, 60, slot: 2),
                .init("BDPL Modulation Type", "TYP", 0, 1, 0, slot: 3),
                .init("BDPL Modulation Level", "MOD", 0, 127, 24, slot: 4),
                .init("BDPL Tick Level", "TIC", 0, 127, 32, slot: 7),
                .init("BDPL Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .bdSilky:
            [
                .init("BDSI Tune", "TUN", -64, 63, 0, slot: 1),
                .init("BDSI Sweep Time", "SWT", 0, 127, 44, slot: 4),
                .init("BDSI Sweep Depth", "SWD", 0, 127, 50, slot: 5),
                .init("BDSI Decay", "DEC", 0, 127, 72, slot: 2),
                .init("BDSI Hold", "HLD", 0, 127, 20, slot: 3),
                .init("BDSI Dust Level", "DUS", 0, 127, 12, slot: 6),
                .init("BDSI VCO Click", "CLK", 0, 127, 24, slot: 7),
                .init("BDSI Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .sdNatural:
            [
                .init("SDNA Tune", "TUN", -64, 63, 0, slot: 1),
                .init("SDNA Noise Decay", "DEC", 0, 127, 64, slot: 3),
                .init("SDNA Noise Balance", "BAL", 0, 127, 64, slot: 4),
                .init("SDNA Body Decay", "BDY", 0, 127, 44, slot: 2),
                .init("SDNA Noise Highpass", "HPF", 0, 127, 24, slot: 6),
                .init("SDNA Noise Lowpass", "LPF", 0, 127, 96, slot: 5),
                .init("SDNA Noise Resonance", "RES", 0, 127, 18, slot: 7),
                .init("SDNA Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .hhBasic:
            [
                .init("HHBA Tune", "TUN", -64, 63, 0, slot: 1),
                .init("HHBA Tone", "TON", -64, 63, 0, slot: 3),
                .init("HHBA Transient Decay", "TRD", 0, 127, 64, slot: 4),
                .init("HHBA Decay", "DEC", 0, 127, 36, slot: 2),
                .init("HHBA Osc Reset", "RST", 0, 1, 0, slot: 5),
                .init("HHBA Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .cyRide:
            [
                .init("CYRD Tune", "TUN", -64, 63, 0, slot: 1),
                .init("CYRD Cymbal Type", "TYP", 0, 3, 0, slot: 3),
                .init("CYRD Hit Decay", "HIT", 0, 127, 56, slot: 4),
                .init("CYRD Tail Decay", "DEC", 0, 127, 86, slot: 2),
                .init("CYRD Component 1", "C1", 0, 127, 64, slot: 5),
                .init("CYRD Component 2", "C2", 0, 127, 64, slot: 6),
                .init("CYRD Component 3", "C3", 0, 127, 64, slot: 7),
                .init("CYRD Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .bdSharp:
            [
                .init("BDSH Tune", "TUN", -64, 63, 0, slot: 1),
                .init("BDSH Sweep Time", "SWT", 0, 127, 38, slot: 4),
                .init("BDSH Sweep Depth", "SWD", 0, 127, 64, slot: 5),
                .init("BDSH Decay", "DEC", 0, 127, 58, slot: 2),
                .init("BDSH Hold", "HLD", 0, 127, 16, slot: 3),
                .init("BDSH Tick Level", "TIC", 0, 127, 36, slot: 7),
                .init("BDSH Waveform", "WAV", 0, 11, 1, slot: 6),
                .init("BDSH Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .syDualVCO:
            [
                .init("DVCO Osc 1 Tune", "TUN", -64, 63, 0, slot: 1),
                .init("DVCO Osc 2 Detune", "DET", 0, 127, 64, slot: 3),
                .init("DVCO Osc 1 Decay", "DE1", 0, 127, 64, slot: 2),
                .init("DVCO Osc 2 Decay", "DE2", 0, 127, 64, slot: 4),
                .init("DVCO Osc Config", "CFG", 0, 79, 0, slot: 7),
                .init("DVCO Bend", "BND", -64, 63, 0, slot: 5),
                .init("DVCO Balance", "BAL", -64, 63, 0, slot: 6),
                .init("DVCO Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .syChip:
            [
                .init("CHIP Tune", "TUN", -64, 63, 0, slot: 1),
                .init("CHIP Waveform", "WAV", 0, 127, 2, slot: 6),
                .init("CHIP Arpeggio Speed", "SPD", 0, 65, 24, slot: 7),
                .init("CHIP Decay", "DEC", 0, 127, 60, slot: 2),
                .init("CHIP Offset 2", "OF2", 0, 127, 7, slot: 3),
                .init("CHIP Offset 3", "OF3", 0, 127, 12, slot: 4),
                .init("CHIP Offset 4", "OF4", 0, 127, 64, slot: 5),
                .init("CHIP Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .bdAcoustic:
            [
                .init("BDAC Tune", "TUN", -64, 63, 0, slot: 1),
                .init("BDAC Sweep Time", "SWT", 0, 127, 64, slot: 4),
                .init("BDAC Sweep Depth", "SWD", 0, 127, 64, slot: 5),
                .init("BDAC Decay", "DEC", 0, 127, 62, slot: 2),
                .init("BDAC Hold", "HLD", 0, 127, 18, slot: 3),
                .init("BDAC Impact", "IMP", 0, 127, 54, slot: 7),
                .init("BDAC Waveform", "WAV", 0, 11, 11, slot: 6),
                .init("BDAC Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .sdAcoustic:
            [
                .init("SDAC Tune", "TUN", -64, 63, 0, slot: 1),
                .init("SDAC Noise Decay", "NOD", 0, 127, 58, slot: 3),
                .init("SDAC Noise Level", "NOL", 0, 127, 64, slot: 4),
                .init("SDAC Body Decay", "BDY", 0, 127, 48, slot: 2),
                .init("SDAC Hold", "HLD", 0, 127, 64, slot: 5),
                .init("SDAC Impact", "IMP", 0, 127, 60, slot: 7),
                .init("SDAC Sweep Depth", "SWD", 0, 127, 64, slot: 6),
                .init("SDAC Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .syRaw:
            [
                .init("SRAW Osc 1 Tune", "TUN", -64, 63, 0, slot: 1),
                .init("SRAW Osc 1 Wave", "WA1", 0, 6, 0, slot: 5),
                .init("SRAW Detune", "DET", -64, 63, 0, slot: 3),
                .init("SRAW Osc 2 Wave", "WA2", 0, 3, 0, slot: 6),
                .init("SRAW Balance", "BAL", -64, 63, 0, slot: 7),
                .init("SRAW Noise Level", "NOL", 0, 127, 0, slot: 4),
                .init("SRAW Decay", "DEC", 0, 127, 68, slot: 2),
                .init("SRAW Level", "LEV", 0, 127, 100, slot: 0),
            ]
        case .hhLab:
            [
                .init("HHLB Oscillator 1", "OS1", 0, 127, 32, slot: 1),
                .init("HHLB Oscillator 2", "OS2", 0, 127, 47, slot: 3),
                .init("HHLB Oscillator 3", "OS3", 0, 127, 63, slot: 4),
                .init("HHLB Decay", "DEC", 0, 127, 42, slot: 2),
                .init("HHLB Oscillator 4", "OS4", 0, 127, 78, slot: 5),
                .init("HHLB Oscillator 5", "OS5", 0, 127, 94, slot: 6),
                .init("HHLB Oscillator 6", "OS6", 0, 127, 111, slot: 7),
                .init("HHLB Level", "LEV", 0, 127, 100, slot: 0),
            ]
        }
    }
}

/// Template specification for a single Analog Rytm parameter.
public struct ParameterSpec: Codable, Sendable, Equatable, Hashable {
    public var name: String
    public var shortName: String
    public var minValue: Int
    public var maxValue: Int
    public var defaultValue: Int
    /// Synth parameters only: the place in the device's sound data.
    public var slot: Int?

    public init(_ name: String, _ shortName: String, _ minValue: Int, _ maxValue: Int, _ defaultValue: Int, slot: Int? = nil) {
        self.slot = slot
        self.name = name
        self.shortName = shortName
        self.minValue = minValue
        self.maxValue = maxValue
        self.defaultValue = defaultValue
    }
}

/// Parameter page categories matching Pulsrack's `RYTMPage.type` (`0...11`).
public enum RytmPageKind: Int, CaseIterable, Codable, Sendable, Identifiable {
    case trig = 0
    case synth = 1
    case sample = 2
    case filter = 3
    case amp = 4
    case lfo = 5
    case delay = 6
    case reverb = 7
    case distortion = 8
    case compressor = 9
    case fxLFO = 10
    case track = 11

    public var id: Int { rawValue }

    public var title: String {
        switch self {
        case .trig: "Trig"
        case .synth: "Synth"
        case .sample: "Sample"
        case .filter: "Filter"
        case .amp: "Amp"
        case .lfo: "LFO"
        case .delay: "Delay"
        case .reverb: "Reverb"
        case .distortion: "Distortion"
        case .compressor: "Compressor"
        case .fxLFO: "FX LFO"
        case .track: "Track"
        }
    }

    public var shortCode: String {
        switch self {
        case .trig: "TRG"
        case .synth: "SYN"
        case .sample: "SMP"
        case .filter: "FLT"
        case .amp: "AMP"
        case .lfo: "LFO"
        case .delay: "DEL"
        case .reverb: "REV"
        case .distortion: "DST"
        case .compressor: "CMP"
        case .fxLFO: "FXL"
        case .track: "TRK"
        }
    }

    public static func specs(for kind: RytmPageKind, machine: RytmMachine = .bdHard) -> [ParameterSpec] {
        switch kind {
        case .trig:
            [
                .init("Trig Note", "NOT", -24, 24, 0),
                .init("Trig Velocity", "VEL", 0, 127, 100),
                .init("Trig Length", "LEN", 0, 127, 14),
                .init("Trig Synth", "SYN", 0, 1, 1),
                .init("Trig Sample", "SMP", 0, 1, 1),
                .init("Trig Envelope", "ENV", 0, 1, 1),
                .init("Trig LFO", "LFO", 0, 1, 0),
            ]
        case .synth:
            machine.synthParameters
        case .sample:
            [
                .init("Sample Tune", "TUN", -24, 24, 0),
                .init("Sample Fine Tune", "FIN", -64, 63, 0),
                .init("Sample Bit Reduction", "BR", 0, 127, 0),
                .init("Sample", "SMP", 0, 127, 0),
                .init("Sample Start", "STA", 0, 120, 0),
                .init("Sample End", "END", 0, 120, 120),
                .init("Sample Loop", "LOP", 0, 1, 0),
                .init("Sample Level", "LEV", 0, 127, 0),
            ]
        case .filter:
            [
                .init("Filter Attack Time", "ATK", 0, 127, 0),
                .init("Filter Decay Time", "DEC", 0, 127, 64),
                .init("Filter Sustain Level", "SUS", 0, 127, 0),
                .init("Filter Release Time", "REL", 0, 127, 64),
                .init("Filter Frequency", "FRQ", 0, 127, 127),
                .init("Filter Resonance", "RES", 0, 127, 0),
                .init("Filter Mode", "TYP", 0, 6, 0),
                .init("Filter Env Depth", "ENV", -64, 63, 0),
            ]
        case .amp:
            [
                .init("Amp Attack Time", "ATK", 0, 127, 0),
                .init("Amp Hold Time", "HLD", 0, 127, 0),
                .init("Amp Decay Time", "DEC", 0, 127, 127),
                .init("Amp Overdrive", "OVR", 0, 127, 0),
                .init("Amp Delay Send", "DEL", 0, 127, 0),
                .init("Amp Reverb Send", "REV", 0, 127, 0),
                .init("Amp Pan", "PAN", 0, 127, 64),
                .init("Amp Volume", "VOL", 0, 127, 110),
            ]
        case .lfo:
            [
                .init("LFO Speed", "SPD", -64, 63, 48),
                .init("LFO Multiplier", "MUL", 0, 23, 4),
                .init("LFO Fade", "FAD", -64, 63, 0),
                .init("LFO Destination", "DST", 0, 41, 41),
                .init("LFO Waveform", "WAV", 0, 6, 0),
                .init("LFO Start Phase", "SPH", 0, 127, 0),
                .init("LFO Trig Mode", "MOD", 0, 4, 0),
                .init("LFO Depth", "DEP", -128, 127, 0),
            ]
        case .delay:
            [
                .init("Delay Time", "TIM", 1, 128, 24),
                .init("Delay PingPong", "X", 0, 1, 0),
                .init("Delay Width", "WID", 0, 127, 64),
                .init("Delay Feedback", "FDB", 0, 127, 32),
                .init("Delay HighPass", "HPF", 0, 127, 32),
                .init("Delay LowPass", "LPF", 0, 127, 96),
                .init("Delay Reverb Send", "REV", 0, 127, 0),
                .init("Delay Volume", "VOL", 0, 127, 110),
            ]
        case .reverb:
            [
                .init("Reverb Predelay", "PRE", 0, 127, 8),
                .init("Reverb Decay Time", "DEC", 0, 127, 40),
                .init("Reverb Shelving Frequency", "FRQ", 0, 127, 64),
                .init("Reverb Shelving Gain", "GAI", 0, 127, 32),
                .init("Reverb HighPass Filter", "HPF", 0, 127, 32),
                .init("Reverb LowPass Filter", "LPF", 0, 127, 96),
                .init("Reverb Volume", "VOL", 0, 127, 110),
            ]
        case .distortion:
            [
                .init("Dist Amount", "AMT", 0, 127, 0),
                .init("Dist Symmetry", "SYM", -64, 63, 0),
                .init("Delay Overdrive", "DOV", 0, 127, 0),
                .init("Delay Routing", "DEL", 0, 1, 0),
                .init("Reverb Routing", "REV", 0, 1, 1),
            ]
        case .compressor:
            [
                .init("Compressor Threshold", "THR", 0, 127, 96),
                .init("Compressor Attack", "ATK", 0, 6, 2),
                .init("Compressor Release", "REL", 0, 7, 2),
                .init("Compressor Makeup", "MUP", 0, 127, 0),
                .init("Compressor Ratio", "RAT", 0, 3, 0),
                .init("Compressor SEQ", "SEQ", 0, 3, 1),
                .init("Compressor Mix", "MIX", 0, 127, 0),
                .init("Compressor Volume", "VOL", 0, 127, 64),
            ]
        case .fxLFO:
            [
                .init("FX LFO Speed", "SPD", -64, 63, 48),
                .init("FX LFO Multiplier", "MUL", 0, 23, 4),
                .init("FX LFO Fade", "FAD", -64, 63, 0),
                .init("FX LFO Destination", "DST", 0, 37, 37),
                .init("FX LFO Waveform", "WAV", 0, 6, 0),
                .init("FX LFO Start Phase", "SPH", 0, 127, 0),
                .init("FX LFO Trig Mode", "MOD", 0, 4, 0),
                .init("FX LFO Depth", "DEP", -128, 127, 0),
            ]
        case .track:
            [
                .init("Track Level", "LEVEL", 0, 127, 110),
                .init("Track Mute", "MUT", 0, 1, 0),
                .init("Track Solo", "SOL", 0, 1, 0),
                .init("Track Machine Type", "MAC", 0, 33, machine.rawValue),
            ]
        }
    }
}

/// Modulation, Scene, Performance and P-lock destinations, numbered as the device stores them.
/// `synthParam1...8` are the eight places in the sound data, not positions on screen.
public enum RytmDestination: Int, CaseIterable, Codable, Sendable, Identifiable {
    case synthParam1 = 0
    case synthParam2 = 1
    case synthParam3 = 2
    case synthParam4 = 3
    case synthParam5 = 4
    case synthParam6 = 5
    case synthParam7 = 6
    case synthParam8 = 7
    case sampleTune = 8
    case sampleFine = 9
    case sampleSlot = 10
    case sampleBitReduction = 11
    case sampleStart = 12
    case sampleEnd = 13
    case sampleLoop = 14
    case sampleLevel = 15
    case filterAttack = 16
    case filterSustain = 17
    case filterDecay = 18
    case filterRelease = 19
    case filterFrequency = 20
    case filterResonance = 21
    case filterMode = 22
    case filterEnvDepth = 23
    case ampAttack = 24
    case ampHold = 25
    case ampDecay = 26
    case ampOverdrive = 27
    case ampDelaySend = 28
    case ampReverbSend = 29
    case ampPan = 30
    case ampVolume = 31
    case ampAccent = 32
    case lfoSpeed = 33
    case lfoMultiplier = 34
    case lfoFade = 35
    case lfoTarget = 36
    case lfoWaveform = 37
    case lfoPhase = 38
    case lfoMode = 39
    case lfoDepth = 40
    case none = 41

    public var id: Int { rawValue }

    public var label: String {
        switch self {
        case .synthParam1: "Synth 1 (Level)"
        case .synthParam2: "Synth 2 (Tune)"
        case .synthParam3: "Synth 3 (Decay)"
        case .synthParam4: "Synth 4"
        case .synthParam5: "Synth 5"
        case .synthParam6: "Synth 6"
        case .synthParam7: "Synth 7"
        case .synthParam8: "Synth 8"
        case .sampleTune: "Sample Tune"
        case .sampleFine: "Sample Fine"
        case .sampleBitReduction: "Sample Bit Red."
        case .sampleSlot: "Sample Slot"
        case .sampleStart: "Sample Start"
        case .sampleEnd: "Sample End"
        case .sampleLoop: "Sample Loop"
        case .sampleLevel: "Sample Level"
        case .filterAttack: "Filter Attack"
        case .filterDecay: "Filter Decay"
        case .filterSustain: "Filter Sustain"
        case .filterRelease: "Filter Release"
        case .filterFrequency: "Filter Cutoff"
        case .filterResonance: "Filter Resonance"
        case .filterMode: "Filter Mode"
        case .filterEnvDepth: "Filter Env Depth"
        case .ampAttack: "Amp Attack"
        case .ampHold: "Amp Hold"
        case .ampDecay: "Amp Decay"
        case .ampOverdrive: "Amp Overdrive"
        case .ampDelaySend: "Delay Send"
        case .ampReverbSend: "Reverb Send"
        case .ampPan: "Amp Pan"
        case .ampVolume: "Amp Volume"
        case .lfoSpeed: "LFO Speed"
        case .lfoMultiplier: "LFO Multiplier"
        case .lfoFade: "LFO Fade"
        case .lfoDepth: "LFO Depth"
        case .ampAccent: "Accent Level"
        case .lfoTarget: "LFO Destination"
        case .lfoWaveform: "LFO Waveform"
        case .lfoPhase: "LFO Start Phase"
        case .lfoMode: "LFO Trig Mode"
        case .none: "None"
        }
    }

    /// The page and position of the parameter this points at on a track running `machine`.
    public func location(machine: RytmMachine) -> (RytmPageKind, Int)? {
        guard rawValue < 8 else { return pageAndIndex }
        return machine.synthParameters.firstIndex { $0.slot == rawValue }.map { (.synth, $0) }
    }

    private var pageAndIndex: (RytmPageKind, Int)? {
        switch self {
        case .synthParam1: (.synth, 0)
        case .synthParam2: (.synth, 1)
        case .synthParam3: (.synth, 2)
        case .synthParam4: (.synth, 3)
        case .synthParam5: (.synth, 4)
        case .synthParam6: (.synth, 5)
        case .synthParam7: (.synth, 6)
        case .synthParam8: (.synth, 7)
        case .sampleTune: (.sample, 0)
        case .sampleFine: (.sample, 1)
        case .sampleBitReduction: (.sample, 2)
        case .sampleSlot: (.sample, 3)
        case .sampleStart: (.sample, 4)
        case .sampleEnd: (.sample, 5)
        case .sampleLoop: (.sample, 6)
        case .sampleLevel: (.sample, 7)
        case .filterAttack: (.filter, 0)
        case .filterDecay: (.filter, 1)
        case .filterSustain: (.filter, 2)
        case .filterRelease: (.filter, 3)
        case .filterFrequency: (.filter, 4)
        case .filterResonance: (.filter, 5)
        case .filterMode: (.filter, 6)
        case .filterEnvDepth: (.filter, 7)
        case .ampAttack: (.amp, 0)
        case .ampHold: (.amp, 1)
        case .ampDecay: (.amp, 2)
        case .ampOverdrive: (.amp, 3)
        case .ampDelaySend: (.amp, 4)
        case .ampReverbSend: (.amp, 5)
        case .ampPan: (.amp, 6)
        case .ampVolume: (.amp, 7)
        case .lfoSpeed: (.lfo, 0)
        case .lfoMultiplier: (.lfo, 1)
        case .lfoFade: (.lfo, 2)
        case .lfoDepth: (.lfo, 7)
        case .lfoTarget: (.lfo, 3)
        case .lfoWaveform: (.lfo, 4)
        case .lfoPhase: (.lfo, 5)
        case .lfoMode: (.lfo, 6)
        case .ampAccent: nil
        case .none: nil
        }
    }
}

/// Elektron Trig Conditions (`TRC`). `deviceCode` is the number in pattern data.
public struct TrigCondition: RawRepresentable, Hashable, CaseIterable, Codable, Sendable, Identifiable {
    public let rawValue: String
    public var id: String { rawValue }
    public init?(rawValue: String) {
        guard Self.codes[rawValue] != nil else { return nil }
        self.rawValue = rawValue
    }
    private init(_ label: String) { rawValue = label }

    public static let always = TrigCondition("100%")
    public static let p25 = TrigCondition("25%")
    public static let p50 = TrigCondition("50%")
    public static let p75 = TrigCondition("75%")
    public static let ratio1_2 = TrigCondition("1:2")
    public static let ratio2_2 = TrigCondition("2:2")
    public static let ratio1_4 = TrigCondition("1:4")
    public static let ratio2_4 = TrigCondition("2:4")
    public static let ratio4_4 = TrigCondition("4:4")
    public static let fill = TrigCondition("FILL")
    public static let notFill = TrigCondition("!FILL")
    public static let pre = TrigCondition("PRE")
    public static let notPre = TrigCondition("!PRE")
    public static let nei = TrigCondition("NEI")

    /// Device order, 0...64. "100% fix" is the explicit condition; plain "100%" means none.
    private static let deviceLabels: [String] = {
        let percent = [1, 3, 4, 6, 9, 13, 19, 25, 33, 41, 50, 59, 67, 75, 81, 87, 91, 94, 96, 98, 99].map { "\($0)%" }
        let named = ["100% fix", "FILL", "!FILL", "PRE", "!PRE", "NEI", "!NEI", "1ST", "!1ST"]
        let ratios = (2...8).flatMap { of in (1...of).map { "\($0):\(of)" } }
        return percent + named + ratios
    }()
    private static let codes: [String: Int] = {
        var codes = Dictionary(uniqueKeysWithValues: deviceLabels.enumerated().map { ($0.element, $0.offset) })
        codes["100%"] = 127
        return codes
    }()

    public static var allCases: [TrigCondition] { [.always] + deviceLabels.map { TrigCondition($0) } }
    public var deviceCode: Int { Self.codes[rawValue] ?? 127 }
    public init(deviceCode: Int) {
        self = Self.deviceLabels.indices.contains(deviceCode) ? TrigCondition(Self.deviceLabels[deviceCode]) : .always
    }

    public init(from decoder: any Decoder) throws {
        let label = try decoder.singleValueContainer().decode(String.self)
        self = TrigCondition(rawValue: label) ?? .always
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}
