import SwiftUI
import ColliderKit

enum Radius {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
}

enum StudioLayout {
    static let encoderDialSize: CGFloat = 44
    static let encoderCellWidth: CGFloat = 68
    static let aiDrawerWidth: CGFloat = 340
    static let xyPadMinSize: CGFloat = 180
}

/// Authentic Marcos Kohler Collider palette (deep black studio canvas + radial glow emerald, gold, crimson, cyan, magenta, and blue; adaptive for Light & Dark checks).
enum StudioSurface {
    static let chassis = Color(
        light: 0xECEEF2,
        dark: 0x060709,
        highContrastLight: 0xE2E5EC,
        highContrastDark: 0x020304
    )

    static let card = Color(
        light: 0xF6F7FA,
        dark: 0x0D0F13,
        highContrastLight: 0xFFFFFF,
        highContrastDark: 0x08090C
    )

    static let cardHeader = Color(
        light: 0xE4E7EE,
        dark: 0x15181F,
        highContrastLight: 0xD8DCE6,
        highContrastDark: 0x1C2029
    )

    static let tileDark = Color(
        light: 0xE2E5ED,
        dark: 0x181B22,
        highContrastLight: 0xD4D8E3,
        highContrastDark: 0x20242E
    )

    static let encoderWell = Color(
        light: 0xDDE0E9,
        dark: 0x0A0C10,
        highContrastLight: 0xCFD3DF,
        highContrastDark: 0x050608
    )

    static let encoderRingTrack = Color(
        light: 0xBFC4D2,
        dark: 0x252932,
        highContrastLight: 0x9FA5B8,
        highContrastDark: 0x3A404E
    )

    static let hairline = Color(
        light: 0xC8CDD9,
        dark: 0x242832,
        highContrastLight: 0xA4ABB9,
        highContrastDark: 0x3D4354
    )

    // Signature Collider Glow Colors (measured from reference sheets)
    static let colliderEmerald = Color(light: 0x0D8A6A, dark: 0x12A87D)
    static let colliderSandGold = Color(light: 0x8F734C, dark: 0xC7AB82)
    static let colliderCyan = Color(light: 0x0E849E, dark: 0x22C3DC)
    static let colliderCrimson = Color(light: 0xB02330, dark: 0xD93848)
    static let colliderMagenta = Color(light: 0x8A259E, dark: 0xB83AD1)
    static let colliderBlue = Color(light: 0x1864AB, dark: 0x2486E2)
    static let colliderSlate = Color(light: 0x525866, dark: 0x7A8294)
    static let colliderUmber = Color(light: 0x6E3B26, dark: 0x9E5234)
    static let lockGold = Color(light: 0xB86E00, dark: 0xFBBF24)
    static let muteGreen = Color(light: 0x0F8A5F, dark: 0x34D399)

    static let watermarkInk = Color(
        light: 0x94A3B8,
        dark: 0x2B4257,
        highContrastLight: 0x64748B,
        highContrastDark: 0x36536E
    )

    static func pageAccent(_ kind: RytmPageKind) -> Color {
        switch kind {
        case .synth: colliderEmerald
        case .sample: colliderCyan
        case .filter: colliderSandGold
        case .amp: colliderMagenta
        case .lfo, .fxLFO: colliderBlue
        case .trig: colliderSandGold
        case .delay, .reverb, .distortion, .compressor, .track: colliderCyan
        }
    }
}

enum Motion {
    static let quick = Animation.easeOut(duration: 0.12)
    static let ui = Animation.snappy(duration: 0.18)
}
