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
/// Raw values 0...28 match Collider's NSKeyedArchiver `MAC` parameter IDs 1:1; 29...33 are OS 1.70 additions.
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
    case syRaw = 29
    case syChip = 30
    case bdAcoustic = 31
    case sdAcoustic = 32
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

    public var synthParameters: [ParameterSpec] {
        switch self {
        case .disable:
            []
        case .bdHard:
            [
                .init("BDHD Tune", "TUN", -64, 63, 0),
                .init("BDHD Sweep Time", "SWT", 0, 127, 42),
                .init("BDHD Snap", "SNP", 0, 127, 32),
                .init("BDHD Decay", "DEC", 0, 127, 64),
                .init("BDHD Wav", "WAV", 0, 2, 0),
                .init("BDHD Hold", "HLD", 0, 127, 16),
                .init("BDHD Tick", "TIC", 0, 127, 28),
                .init("BDHD Level", "LEV", 0, 127, 100),
            ]
        case .bdClassic:
            [
                .init("BDCL Tune", "TUN", -64, 63, 0),
                .init("BDCL Sweep Time", "SWT", 0, 127, 40),
                .init("BDCL Sweep Depth", "SWD", 0, 127, 48),
                .init("BDCL Decay", "DEC", 0, 127, 68),
                .init("BDCL Wav", "WAV", 0, 1, 0),
                .init("BDCL Hold", "HLD", 0, 127, 12),
                .init("BDCL Transient", "TRA", 0, 5, 2),
                .init("BDCL Level", "LEV", 0, 127, 100),
            ]
        case .bdFM:
            [
                .init("BDFM Tune", "TUN", -64, 63, 0),
                .init("BDFM Sweep Time", "SWT", 0, 127, 36),
                .init("BDFM FM Amount", "FMA", 0, 127, 44),
                .init("BDFM Decay", "DEC", 0, 127, 64),
                .init("BDFM FM Tune", "FMT", -64, 63, 0),
                .init("BDFM FM Sweep", "FMS", 0, 127, 32),
                .init("BDFM FM Decay", "FMD", 0, 127, 40),
                .init("BDFM Level", "LEV", 0, 127, 100),
            ]
        case .bdPlastic:
            [
                .init("BDPL Tune", "TUN", -64, 63, 0),
                .init("BDPL Sweep Time", "SWT", 0, 127, 40),
                .init("BDPL Sweep Depth", "SWD", 0, 127, 52),
                .init("BDPL Decay", "DEC", 0, 127, 60),
                .init("BDPL Type", "TYP", 0, 1, 0),
                .init("BDPL Mod", "MOD", 0, 127, 24),
                .init("BDPL Tick", "TIC", 0, 127, 32),
                .init("BDPL Level", "LEV", 0, 127, 100),
            ]
        case .bdSilky:
            [
                .init("BDSI Tune", "TUN", -64, 63, 0),
                .init("BDSI Sweep Time", "SWT", 0, 127, 44),
                .init("BDSI Sweep Depth", "SWD", 0, 127, 50),
                .init("BDSI Decay", "DEC", 0, 127, 72),
                .init("BDSI Hold", "HLD", 0, 127, 20),
                .init("BDSI Dust", "DUS", 0, 127, 12),
                .init("BDSI Click", "CLK", 0, 127, 24),
                .init("BDSI Level", "LEV", 0, 127, 100),
            ]
        case .bdSharp:
            [
                .init("BDSH Tune", "TUN", -64, 63, 0),
                .init("BDSH Sweep Time", "SWT", 0, 127, 38),
                .init("BDSH Sweep Depth", "SWD", 0, 127, 64),
                .init("BDSH Decay", "DEC", 0, 127, 58),
                .init("BDSH Wav", "WAV", 0, 3, 1),
                .init("BDSH Hold", "HLD", 0, 127, 16),
                .init("BDSH Tick", "TIC", 0, 127, 36),
                .init("BDSH Level", "LEV", 0, 127, 100),
            ]
        case .bdAcoustic:
            [
                .init("BDAC Tune", "TUN", -64, 63, 0),
                .init("BDAC Sweep", "SWP", 0, 127, 40),
                .init("BDAC Hold", "HLD", 0, 127, 18),
                .init("BDAC Decay", "DEC", 0, 127, 62),
                .init("BDAC Wave", "WAV", 0, 127, 32),
                .init("BDAC Impact", "IMP", 0, 127, 54),
                .init("BDAC Punch", "PNC", 0, 127, 48),
                .init("BDAC Level", "LEV", 0, 127, 100),
            ]
        case .sdHard:
            [
                .init("SDHD Tune", "TUN", -64, 63, 0),
                .init("SDHD Sweep Time", "SWT", 0, 127, 32),
                .init("SDHD Sweep Depth", "SWD", 0, 127, 44),
                .init("SDHD Decay", "DEC", 0, 127, 52),
                .init("SDHD Tick Level", "TIC", 0, 127, 40),
                .init("SDHD Noise Decay", "NOD", 0, 127, 58),
                .init("SDHD Noise Level", "NOL", 0, 127, 76),
                .init("SDHD Level", "LEV", 0, 127, 100),
            ]
        case .sdClassic:
            [
                .init("SDCL Tune", "TUN", -64, 63, 0),
                .init("SDCL Detune", "DET", 0, 127, 28),
                .init("SDCL Osc Balance", "BAL", -64, 63, 0),
                .init("SDCL Decay", "DEC", 0, 127, 48),
                .init("SDCL Snap", "SNP", 0, 127, 64),
                .init("SDCL Noise Decay", "NOD", 0, 127, 56),
                .init("SDCL Noise Level", "NOL", 0, 127, 80),
                .init("SDCL Level", "LEV", 0, 127, 100),
            ]
        case .sdFM:
            [
                .init("SDFM Tune", "TUN", -64, 63, 0),
                .init("SDFM FM Tune", "FMT", -64, 63, 12),
                .init("SDFM FM Amount", "FMA", 0, 127, 54),
                .init("SDFM Decay", "DEC", 0, 127, 48),
                .init("SDFM FM Decay", "FMD", 0, 127, 36),
                .init("SDFM Noise Decay", "NOD", 0, 127, 52),
                .init("SDFM Noise Level", "NOL", 0, 127, 64),
                .init("SDFM Level", "LEV", 0, 127, 100),
            ]
        case .sdNatural:
            [
                .init("SDNA Tune", "TUN", -64, 63, 0),
                .init("SDNA Noise Decay", "NOD", 0, 127, 56),
                .init("SDNA Noise Balance", "BAL", 0, 127, 64),
                .init("SDNA Body Decay", "BDY", 0, 127, 44),
                .init("SDNA HPF", "HPF", 0, 127, 24),
                .init("SDNA LPF", "LPF", 0, 127, 96),
                .init("SDNA Noise Resonance", "RES", 0, 127, 18),
                .init("SDNA Level", "LEV", 0, 127, 100),
            ]
        case .sdAcoustic:
            [
                .init("SDAC Tune", "TUN", -64, 63, 0),
                .init("SDAC Sweep", "SWP", 0, 127, 34),
                .init("SDAC Body Decay", "BDY", 0, 127, 48),
                .init("SDAC Noise Decay", "NOD", 0, 127, 58),
                .init("SDAC Noise Color", "COL", -64, 63, 8),
                .init("SDAC Buzz", "BUZ", 0, 127, 42),
                .init("SDAC Impact", "IMP", 0, 127, 60),
                .init("SDAC Level", "LEV", 0, 127, 100),
            ]
        case .rsHard:
            [
                .init("RSHD Tune", "TUN", -64, 63, 0),
                .init("RSHD Sweep Time", "SWT", 0, 127, 24),
                .init("RSHD Sweep Depth", "SWD", 0, 127, 36),
                .init("RSHD Decay Time", "DEC", 0, 127, 32),
                .init("RSHD Symmetry", "SYM", 0, 127, 64),
                .init("RSHD Tick Level", "TIC", 0, 127, 50),
                .init("RSHD Noise Level", "NOL", 0, 127, 24),
                .init("RSHD Level", "LEV", 0, 127, 100),
            ]
        case .rsClassic:
            [
                .init("RSCL Tune Osc 1", "T1", -64, 63, 0),
                .init("RSCL Tune Osc 2", "T2", -64, 63, 7),
                .init("RSCL Osc Balance", "BAL", -64, 63, 0),
                .init("RSCL Decay Time", "DEC", 0, 127, 28),
                .init("RSCL Symmetry", "SYM", -64, 63, 0),
                .init("RSCL Tick Level", "TIC", 0, 127, 48),
                .init("RSCL Noise Level", "NOL", 0, 127, 20),
                .init("RSCL Level", "LEV", 0, 127, 100),
            ]
        case .cpClassic:
            [
                .init("CPCL Clap Rate", "RAT", 0, 127, 48),
                .init("CPCL Clap Number", "NUM", 0, 127, 40),
                .init("CPCL Random Claps", "RND", 0, 127, 24),
                .init("CPCL Clap Decay", "CPD", 0, 127, 44),
                .init("CPCL Noise Tone", "TON", 0, 127, 64),
                .init("CPCL Noise Decay", "NOD", 0, 127, 56),
                .init("CPCL Noise Level", "NOL", 0, 127, 84),
                .init("CPCL Level", "LEV", 0, 127, 100),
            ]
        case .btClassic:
            [
                .init("BTCL Tune", "TUN", -64, 63, 0),
                .init("BTCL Decay Time", "DEC", 0, 127, 68),
                .init("BTCL Snap", "SNP", 0, 3, 1),
                .init("BTCL Noise Level", "NOL", 0, 127, 18),
                .init("BTCL Level", "LEV", 0, 127, 100),
            ]
        case .xtClassic:
            [
                .init("XTCL Tune", "TUN", -64, 63, 0),
                .init("XTCL Sweep Time", "SWT", 0, 127, 36),
                .init("XTCL Sweep Depth", "SWD", 0, 127, 42),
                .init("XTCL Decay Time", "DEC", 0, 127, 54),
                .init("XTCL Noise Tone", "TON", -64, 63, 0),
                .init("XTCL Noise Decay", "NOD", 0, 127, 24),
                .init("XTCL Noise Level", "NOL", 0, 127, 20),
                .init("XTCL Level", "LEV", 0, 127, 100),
            ]
        case .chClassic:
            [
                .init("CHCL Tune", "TUN", -64, 63, 0),
                .init("CHCL Decay Time", "DEC", 0, 127, 28),
                .init("CHCL Noise Color", "COL", -64, 63, 8),
                .init("CHCL Level", "LEV", 0, 127, 100),
            ]
        case .ohClassic:
            [
                .init("OHCL Tune", "TUN", -64, 63, 0),
                .init("OHCL Decay Time", "DEC", 0, 127, 72),
                .init("OHCL Noise Color", "COL", -64, 63, 8),
                .init("OHCL Level", "LEV", 0, 127, 100),
            ]
        case .chMetallic:
            [
                .init("CHMT Tune", "TUN", -64, 63, 0),
                .init("CHMT Decay Time", "DEC", 0, 127, 26),
                .init("CHMT Level", "LEV", 0, 127, 100),
            ]
        case .ohMetallic:
            [
                .init("OHMT Tune", "TUN", -64, 63, 0),
                .init("OHMT Decay Time", "DEC", 0, 127, 74),
                .init("OHMT Level", "LEV", 0, 127, 100),
            ]
        case .hhBasic:
            [
                .init("HHBA Tune", "TUN", -64, 63, 0),
                .init("HHBA Decay Time", "DEC", 0, 127, 36),
                .init("HHBA Tone", "TON", -64, 63, 0),
                .init("HHBA Transient", "TRA", 0, 127, 48),
                .init("HHBA Reset", "RST", 0, 1, 0),
                .init("HHBA Level", "LEV", 0, 127, 100),
            ]
        case .hhLab:
            [
                .init("HHLB Osc 1", "OS1", 0, 127, 32),
                .init("HHLB Osc 2", "OS2", 0, 127, 47),
                .init("HHLB Osc 3", "OS3", 0, 127, 63),
                .init("HHLB Osc 4", "OS4", 0, 127, 78),
                .init("HHLB Osc 5", "OS5", 0, 127, 94),
                .init("HHLB Osc 6", "OS6", 0, 127, 111),
                .init("HHLB Decay", "DEC", 0, 127, 42),
                .init("HHLB Level", "LEV", 0, 127, 100),
            ]
        case .cyClassic:
            [
                .init("CYCL Tune", "TUN", -64, 63, 0),
                .init("CYCL Tone", "TON", -64, 63, 0),
                .init("CYCL Decay Time", "DEC", 0, 127, 84),
                .init("CYCL Noise Color", "COL", -64, 63, 0),
                .init("CYCL Level", "LEV", 0, 127, 100),
            ]
        case .cyMetallic:
            [
                .init("CYMT Tune", "TUN", -64, 63, 0),
                .init("CYMT Tone", "TON", -64, 63, 0),
                .init("CYMT Decay Time", "DEC", 0, 127, 88),
                .init("CYMT Transient", "TRA", 0, 127, 48),
                .init("CYMT Level", "LEV", 0, 127, 100),
            ]
        case .cyRide:
            [
                .init("CYRD Tune", "TUN", -64, 63, 0),
                .init("CYRD Typ", "TYP", 0, 3, 0),
                .init("CYRD Decay", "DEC", 0, 127, 86),
                .init("CYRD Hit", "HIT", 0, 127, 56),
                .init("CYRD Bell", "BEL", 0, 127, 42),
                .init("CYRD Inharmonics", "INH", -64, 63, 0),
                .init("CYRD Level", "LEV", 0, 127, 100),
            ]
        case .cbClassic:
            [
                .init("CBCL Tune", "TUN", -64, 63, 0),
                .init("CBCL Decay Time", "DEC", 0, 127, 44),
                .init("CBCL Detune", "DET", 0, 127, 28),
                .init("CBCL Width", "WID", -64, 63, 0),
                .init("CBCL Level", "LEV", 0, 127, 100),
            ]
        case .cbMetallic:
            [
                .init("CBMT Tune", "TUN", -64, 63, 0),
                .init("CBMT Decay Time", "DEC", 0, 127, 46),
                .init("CBMT Detune", "DET", -64, 63, 12),
                .init("CBMT Width", "WID", -64, 63, 0),
                .init("CBMT Level", "LEV", 0, 127, 100),
            ]
        case .utNoise:
            [
                .init("NOIS LPF", "LPF", 0, 127, 96),
                .init("NOIS LPQ", "LPQ", 0, 127, 16),
                .init("NOIS Attack", "ATK", 0, 127, 0),
                .init("NOIS Decay", "DEC", 0, 127, 48),
                .init("NOIS HPF", "HPF", 0, 127, 24),
                .init("NOIS Sweep Depth", "SWD", -64, 63, 0),
                .init("NOIS Sweep Time", "SWT", 0, 127, 32),
                .init("NOIS Level", "LEV", 0, 127, 100),
            ]
        case .utImpulse:
            [
                .init("PULS Attack", "ATK", 0, 127, 0),
                .init("PULS Decay", "DEC", 0, 127, 20),
                .init("PULS Polarity", "POL", 0, 1, 0),
                .init("PULS Level", "LEV", 0, 127, 100),
            ]
        case .syDualVCO:
            [
                .init("DVCO TUN", "O1 TUN", -64, 63, 0),
                .init("DVCO DET", "O2 DET", -64, 63, 0),
                .init("DVCO OSC 1 DEC", "O1 DEC", 0, 127, 64),
                .init("DVCO OSC 2 DEC", "O2 DEC", 0, 127, 64),
                .init("DVCO OSC CONFIG", "CFG", 0, 79, 0),
                .init("DVCO BEND", "BND", -64, 63, 0),
                .init("DVCO BALANCE", "BAL", -64, 63, 0),
                .init("DVCO LEVEL", "LEV", 0, 127, 100),
            ]
        case .syRaw:
            [
                .init("SRAW Tune", "TUN", -64, 63, 0),
                .init("SRAW Sweep", "SWP", -64, 63, 16),
                .init("SRAW Wave 1", "WV1", 0, 2, 0),
                .init("SRAW Decay", "DEC", 0, 127, 68),
                .init("SRAW Sub/Detune", "DET", -64, 63, 0),
                .init("SRAW Wave 2", "WV2", 0, 127, 48),
                .init("SRAW Balance", "BAL", -64, 63, 0),
                .init("SRAW Level", "LEV", 0, 127, 100),
            ]
        case .syChip:
            [
                .init("CHIP Tune", "TUN", -64, 63, 0),
                .init("CHIP Sweep", "SWP", -64, 63, 0),
                .init("CHIP Decay", "DEC", 0, 127, 60),
                .init("CHIP Wave", "WAV", 0, 19, 2),
                .init("CHIP Arp Speed", "SPD", -64, 63, 24),
                .init("CHIP Offset 2", "OF2", -24, 24, 7),
                .init("CHIP Offset 3", "OF3", -24, 24, 12),
                .init("CHIP Level", "LEV", 0, 127, 100),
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

    public init(_ name: String, _ shortName: String, _ minValue: Int, _ maxValue: Int, _ defaultValue: Int) {
        self.name = name
        self.shortName = shortName
        self.minValue = minValue
        self.maxValue = maxValue
        self.defaultValue = defaultValue
    }
}

/// Parameter page categories matching Collider's `RYTMPage.type` (`0...11`).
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
                .init("LFO Destination", "DST", 0, 28, 0),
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
                .init("FX LFO Destination", "DST", 0, 26, 0),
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

/// Modulation / Scene / Performance parameter destination codes matching Collider's `type` byte.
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
    case sampleBitReduction = 10
    case sampleSlot = 11
    case sampleStart = 12
    case sampleEnd = 13
    case sampleLoop = 14
    case sampleLevel = 15
    case filterAttack = 16
    case filterDecay = 17
    case filterSustain = 18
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
    case lfoSpeed = 32
    case lfoMultiplier = 33
    case lfoFade = 34
    case lfoDepth = 39
    case none = 41

    public var id: Int { rawValue }

    public var label: String {
        switch self {
        case .synthParam1: "Synth 1 (Tune)"
        case .synthParam2: "Synth 2"
        case .synthParam3: "Synth 3"
        case .synthParam4: "Synth 4 (Decay)"
        case .synthParam5: "Synth 5"
        case .synthParam6: "Synth 6"
        case .synthParam7: "Synth 7"
        case .synthParam8: "Synth 8 (Level)"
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
        case .none: "None"
        }
    }

    public var pageAndIndex: (RytmPageKind, Int)? {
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
        case .none: nil
        }
    }
}

/// Elektron Trig Conditions (`TRC`).
public enum TrigCondition: String, CaseIterable, Codable, Sendable, Identifiable {
    case always = "100%"
    case p25 = "25%"
    case p50 = "50%"
    case p75 = "75%"
    case ratio1_2 = "1:2"
    case ratio2_2 = "2:2"
    case ratio1_4 = "1:4"
    case ratio2_4 = "2:4"
    case ratio4_4 = "4:4"
    case fill = "FILL"
    case notFill = "!FILL"
    case pre = "PRE"
    case notPre = "!PRE"
    case nei = "NEI"

    public var id: String { rawValue }
}
