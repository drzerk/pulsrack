import SwiftUI
import PulsrackKit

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

/// Type sizes of the studio pages. Nothing is smaller than 11 pt.
extension Font {
    static let studio = Font.system(size: 12)
    static let studioSmall = Font.system(size: 11)
}

/// Graphite in dark mode, warm paper in light mode, with muted signal colors.
enum StudioSurface {
    static let chassis = Color(light: 0xE8E6E1, dark: 0x131519, highContrastLight: 0xDEDBD4, highContrastDark: 0x0A0B0D)
    static let card = Color(light: 0xF8F7F4, dark: 0x1B1E24, highContrastLight: 0xFFFFFF, highContrastDark: 0x141619)
    static let cardHeader = Color(light: 0xEFEDE8, dark: 0x22262E, highContrastLight: 0xE2DFD8, highContrastDark: 0x2A2F38)
    static let tileDark = Color(light: 0xE6E3DC, dark: 0x292E37, highContrastLight: 0xD8D4CA, highContrastDark: 0x333945)
    static let encoderWell = Color(light: 0xE0DDD5, dark: 0x15171C, highContrastLight: 0xD0CCC2, highContrastDark: 0x0B0C0F)
    static let encoderRingTrack = Color(light: 0xCBC7BD, dark: 0x3A404C, highContrastLight: 0x9E998D, highContrastDark: 0x555D6D)
    static let hairline = Color(light: 0xD2CEC4, dark: 0x353B47, highContrastLight: 0xA29D91, highContrastDark: 0x59616F)

    static let green = Color(light: 0x2C7D5B, dark: 0x55C592)
    static let amber = Color(light: 0x9A5F00, dark: 0xE9A845)
    static let cyan = Color(light: 0x10707F, dark: 0x4FBCCB)
    static let red = Color(light: 0xAE3B30, dark: 0xE8766A)
    static let violet = Color(light: 0x6247B8, dark: 0xA28DF0)
    static let blue = Color(light: 0x2A62A8, dark: 0x6BA4EA)
    static let slate = Color(light: 0x5C6270, dark: 0x8B93A4)
    static let clay = Color(light: 0x875036, dark: 0xCB8964)
    static let lockGold = Color(light: 0x9A5F00, dark: 0xF6C453)
    static let muteGreen = Color(light: 0x2C7D5B, dark: 0x55C592)

    static func pageAccent(_ kind: RytmPageKind) -> Color {
        switch kind {
        case .synth: green
        case .sample: cyan
        case .filter: amber
        case .amp: violet
        case .lfo, .fxLFO: blue
        case .trig: amber
        case .delay, .reverb, .distortion, .compressor, .track: cyan
        }
    }
}

enum Motion {
    static let quick = Animation.easeOut(duration: 0.12)
    static let ui = Animation.snappy(duration: 0.18)
}
