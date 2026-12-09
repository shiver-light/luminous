import SwiftUI

enum LuminousTheme {
    private static func semantic(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? dark : light
        })
    }

    static let paper = semantic(
        light: UIColor(red: 248 / 255, green: 247 / 255, blue: 244 / 255, alpha: 1),
        dark: UIColor(red: 21 / 255, green: 26 / 255, blue: 23 / 255, alpha: 1)
    )
    static let forest = semantic(
        light: UIColor(red: 34 / 255, green: 44 / 255, blue: 37 / 255, alpha: 1),
        dark: UIColor(red: 221 / 255, green: 229 / 255, blue: 217 / 255, alpha: 1)
    )
    static let ink = semantic(
        light: UIColor(red: 34 / 255, green: 40 / 255, blue: 34 / 255, alpha: 1),
        dark: UIColor(red: 238 / 255, green: 240 / 255, blue: 235 / 255, alpha: 1)
    )
    static let muted = semantic(
        light: UIColor(red: 133 / 255, green: 142 / 255, blue: 128 / 255, alpha: 1),
        dark: UIColor(red: 169 / 255, green: 181 / 255, blue: 167 / 255, alpha: 1)
    )
    static let divider = semantic(
        light: UIColor(red: 218 / 255, green: 221 / 255, blue: 212 / 255, alpha: 1),
        dark: UIColor(red: 58 / 255, green: 68 / 255, blue: 59 / 255, alpha: 1)
    )
    static let moss = semantic(
        light: UIColor(red: 240 / 255, green: 241 / 255, blue: 236 / 255, alpha: 1),
        dark: UIColor(red: 36 / 255, green: 45 / 255, blue: 38 / 255, alpha: 1)
    )
    static let filmBrown = Color(red: 180 / 255, green: 154 / 255, blue: 115 / 255)
    static let filmSurface = Color(red: 34 / 255, green: 40 / 255, blue: 34 / 255)
    static let pickerTile = semantic(
        light: UIColor(red: 240 / 255, green: 241 / 255, blue: 236 / 255, alpha: 1),
        dark: UIColor(red: 62 / 255, green: 69 / 255, blue: 63 / 255, alpha: 1)
    )
}

enum LuminousSpacing {
    static let unit: CGFloat = 4
    static let small: CGFloat = 8
    static let medium: CGFloat = 16
    static let large: CGFloat = 24
    static let extraLarge: CGFloat = 32
    static let floatingBarClearance: CGFloat = 120
}

enum LuminousTypography {
    static let brand = Font.system(size: 25, weight: .semibold, design: .serif)
    static let section = Font.system(.title2, design: .serif, weight: .medium)
    static let prompt = Font.system(.title, design: .serif, weight: .regular)
    static let detailPrompt = Font.system(.title2, design: .serif, weight: .regular)
    static let supporting = Font.system(.subheadline, weight: .regular)
    static let control = Font.system(.body, weight: .medium)
    static let eyebrow = Font.system(.caption, weight: .medium)
}
