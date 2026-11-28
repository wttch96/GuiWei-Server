import SwiftUI
import UIKit

enum GuiWeiAppearance: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: Self { self }

    var title: String {
        switch self {
        case .system: "跟随系统"
        case .light: "浅色"
        case .dark: "深色"
        }
    }

    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

enum GuiWeiPalette: String, CaseIterable, Identifiable {
    case jade, mist, apricot, wisteria, graphite

    var id: Self { self }

    var title: String {
        switch self {
        case .jade: "青玉"
        case .mist: "雾蓝"
        case .apricot: "暖杏"
        case .wisteria: "藤紫"
        case .graphite: "石墨"
        }
    }

    private var shades: (light: UInt32, dark: UInt32) {
        switch self {
        case .jade: (0x236A59, 0x75D8BC)
        case .mist: (0x245DA8, 0x84BCFF)
        case .apricot: (0x994A14, 0xFFB77E)
        case .wisteria: (0x6842A5, 0xC9ACFF)
        case .graphite: (0x435267, 0xBAC5D5)
        }
    }

    var accent: Color {
        let shades = shades
        return Color(uiColor: UIColor { traits in
            Self.rgb(traits.userInterfaceStyle == .dark ? shades.dark : shades.light)
        })
    }

    var onAccent: Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? .black : .white })
    }

    private static func rgb(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 255) / 255,
                green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

private struct GuiWeiPaletteKey: EnvironmentKey {
    static let defaultValue = GuiWeiPalette.jade
}

extension EnvironmentValues {
    var guiWeiPalette: GuiWeiPalette {
        get { self[GuiWeiPaletteKey.self] }
        set { self[GuiWeiPaletteKey.self] = newValue }
    }
}
