import SwiftUI
import ColliderKit

/// Corner radii on the 4-pt scale.
enum Radius {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
}

/// Hardware-proportioned layout constants (all multiples of 4 pt).
enum StudioLayout {
    static let encoderDialSize: CGFloat = 48
    static let encoderCellWidth: CGFloat = 80
    static let hardwarePadHeight: CGFloat = 76
    static let leftDeckWidth: CGFloat = 396
    static let oledHeight: CGFloat = 176
    static let stepKeyHeight: CGFloat = 52
    static let faderHeight: CGFloat = 140
    static let xyPadSize: CGFloat = 188
}

/// Adaptive Light / Dark / High-Contrast Elektron Analog Rytm MKII chassis & OLED tokens.
enum StudioSurface {
    static let chassis = Color(
        light: 0xE5E7EE,
        dark: 0x131519,
        highContrastLight: 0xDCDFE8,
        highContrastDark: 0x0D0E12
    )

    static let card = Color(
        light: 0xF2F3F7,
        dark: 0x1B1D23,
        highContrastLight: 0xEAECEF,
        highContrastDark: 0x15171C
    )

    static let cardHeader = Color(
        light: 0xE6E8F0,
        dark: 0x23262E,
        highContrastLight: 0xD8DBE6,
        highContrastDark: 0x2B2F3A
    )

    static let oledBezel = Color(
        light: 0x101318,
        dark: 0x080A0D,
        highContrastLight: 0x0A0C10,
        highContrastDark: 0x040507
    )

    static let oledInk = Color(
        light: 0xF1F5F9,
        dark: 0xF1F5F9,
        highContrastLight: 0xFFFFFF,
        highContrastDark: 0xFFFFFF
    )

    static let oledSecondary = Color(
        light: 0x94A3B8,
        dark: 0x94A3B8,
        highContrastLight: 0xCBD5E1,
        highContrastDark: 0xCBD5E1
    )

    static let encoderWell = Color(
        light: 0xDFE1E9,
        dark: 0x101216,
        highContrastLight: 0xCFD2DE,
        highContrastDark: 0x090A0D
    )

    static let encoderRingTrack = Color(
        light: 0xC4C7D4,
        dark: 0x323640,
        highContrastLight: 0xA8ACB8,
        highContrastDark: 0x464B59
    )

    static let padIdle = Color(
        light: 0xE8EAF0,
        dark: 0x242730,
        highContrastLight: 0xDADDE6,
        highContrastDark: 0x2C303B
    )

    static let keycap = Color(
        light: 0xECEEF4,
        dark: 0x262932,
        highContrastLight: 0xDFE2EC,
        highContrastDark: 0x2E323D
    )

    static let stepIdle = Color(
        light: 0xE3E5ED,
        dark: 0x1E2128,
        highContrastLight: 0xD3D6E2,
        highContrastDark: 0x272B34
    )

    static let hairline = Color(
        light: 0xCFD2DE,
        dark: 0x303440,
        highContrastLight: 0xAEB2C2,
        highContrastDark: 0x4C5162
    )

    static let lockGold = Color(
        light: 0xB86E00,
        dark: 0xFBBF24,
        highContrastLight: 0x925600,
        highContrastDark: 0xFDE047
    )

    static let muteRed = Color(
        light: 0xDC2626,
        dark: 0xF87171,
        highContrastLight: 0xB91C1C,
        highContrastDark: 0xFCA5A5
    )

    static let soloGreen = Color(
        light: 0x15803D,
        dark: 0x4ADE80,
        highContrastLight: 0x166534,
        highContrastDark: 0x86EFAC
    )

    static let sceneBlue = Color(
        light: 0x0284C7,
        dark: 0x38BDF8,
        highContrastLight: 0x0369A1,
        highContrastDark: 0x7DD3FC
    )

    static let pLockCyan = Color(
        light: 0x0E7490,
        dark: 0x38BDF8,
        highContrastLight: 0x155E75,
        highContrastDark: 0x7DD3FC
    )

    static func pageAccent(_ kind: RytmPageKind) -> Color {
        switch kind {
        case .synth:
            Palette.accent
        case .sample:
            Color(light: 0x0284C7, dark: 0x38BDF8)
        case .filter:
            Color(light: 0x0D9488, dark: 0x2DD4BF)
        case .amp:
            Color(light: 0xD97706, dark: 0xFBBF24)
        case .lfo, .fxLFO:
            Color(light: 0x7C3AED, dark: 0xA78BFA)
        case .trig:
            Color(light: 0x4F46E5, dark: 0x818CF8)
        case .delay, .reverb, .distortion, .compressor, .track:
            Palette.accent
        }
    }
}

/// Centralized motion tokens.
enum Motion {
    static let quick = Animation.easeOut(duration: 0.12)
    static let ui = Animation.snappy(duration: 0.18)
}
