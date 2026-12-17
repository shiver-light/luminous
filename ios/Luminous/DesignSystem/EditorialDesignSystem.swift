import SwiftUI
import UIKit

enum LuminousTheme {
    private static func currentAppearance() -> LuminousAppearance {
        LuminousAppearance.from(rawValue: UserDefaults.standard.string(forKey: "appAppearance"))
    }

    private static func themed(
        editorialLight: UIColor,
        editorialDark: UIColor,
        botanical: UIColor,
        darkroom: UIColor
    ) -> Color {
        Color(uiColor: UIColor { traits in
            switch currentAppearance() {
            case .editorial:
                return traits.userInterfaceStyle == .dark ? editorialDark : editorialLight
            case .botanical:
                return botanical
            case .darkroom:
                return darkroom
            }
        })
    }

    static let paper = themed(
        editorialLight: UIColor(hex: 0xF8F7F4),
        editorialDark: UIColor(hex: 0x151A17),
        botanical: UIColor(hex: 0xE9EDE5),
        darkroom: UIColor(hex: 0x151716)
    )
    static let surface = themed(
        editorialLight: UIColor(hex: 0xF8F7F4),
        editorialDark: UIColor(hex: 0x151A17),
        botanical: UIColor(hex: 0xF5F6F0),
        darkroom: UIColor(hex: 0x1E211F)
    )
    static let forest = themed(
        editorialLight: UIColor(hex: 0x222C25),
        editorialDark: UIColor(hex: 0xDDE5D9),
        botanical: UIColor(hex: 0x344B41),
        darkroom: UIColor(hex: 0xB49A73)
    )
    static let onPrimary = themed(
        editorialLight: UIColor(hex: 0xF8F7F4),
        editorialDark: UIColor(hex: 0x151A17),
        botanical: UIColor(hex: 0xF5F6F0),
        darkroom: UIColor(hex: 0x151716)
    )
    static let ink = themed(
        editorialLight: UIColor(hex: 0x222822),
        editorialDark: UIColor(hex: 0xEEF0EB),
        botanical: UIColor(hex: 0x263B30),
        darkroom: UIColor(hex: 0xEEEDE5)
    )
    static let muted = themed(
        editorialLight: UIColor(hex: 0x858E80),
        editorialDark: UIColor(hex: 0xA9B5A7),
        botanical: UIColor(hex: 0x526653),
        darkroom: UIColor(hex: 0x9DA39A)
    )
    static let tertiary = themed(
        editorialLight: UIColor(hex: 0x858E80),
        editorialDark: UIColor(hex: 0xA9B5A7),
        botanical: UIColor(hex: 0x647567),
        darkroom: UIColor(hex: 0x777F76)
    )
    static let divider = themed(
        editorialLight: UIColor(hex: 0xDADDD4),
        editorialDark: UIColor(hex: 0x3A443B),
        botanical: UIColor(hex: 0xCBD3C8),
        darkroom: UIColor(hex: 0x343934)
    )
    static let subtleDivider = themed(
        editorialLight: UIColor(hex: 0xE5E4DE),
        editorialDark: UIColor(hex: 0x2C342D),
        botanical: UIColor(hex: 0xD5DDD2),
        darkroom: UIColor(hex: 0x272D28)
    )
    static let toggleOn = themed(
        editorialLight: UIColor(hex: 0x344B41),
        editorialDark: UIColor(hex: 0x4A6B5D),
        botanical: UIColor(hex: 0x344B41),
        darkroom: UIColor(hex: 0xB49A73)
    )
    static let danger = themed(
        editorialLight: UIColor(hex: 0xA35445),
        editorialDark: UIColor(hex: 0xD67665),
        botanical: UIColor(hex: 0xA35445),
        darkroom: UIColor(hex: 0xD67665)
    )
    static let moss = themed(
        editorialLight: UIColor(hex: 0xF0F1EC),
        editorialDark: UIColor(hex: 0x242D26),
        botanical: UIColor(hex: 0xCFD9CA),
        darkroom: UIColor(hex: 0x272D28)
    )
    static let filmBrown = themed(
        editorialLight: UIColor(hex: 0xB49A73),
        editorialDark: UIColor(hex: 0xB49A73),
        botanical: UIColor(hex: 0x718A70),
        darkroom: UIColor(hex: 0xB49A73)
    )
    static let filmSurface = Color(red: 34 / 255, green: 40 / 255, blue: 34 / 255)
    static let pickerTile = themed(
        editorialLight: UIColor(hex: 0xF0F1EC),
        editorialDark: UIColor(hex: 0x3E453F),
        botanical: UIColor(hex: 0xCFD9CA),
        darkroom: UIColor(hex: 0x272D28)
    )
}

enum LuminousCameraTheme {
    static let background = Color(uiColor: UIColor { _ in
        switch LuminousAppearance.from(rawValue: UserDefaults.standard.string(forKey: "appAppearance")) {
        case .editorial: UIColor(hex: 0x0C0D0C)
        case .botanical: UIColor(hex: 0x18231D)
        case .darkroom: UIColor(hex: 0x0E100F)
        }
    })
    static let primaryText = Color(red: 244 / 255, green: 243 / 255, blue: 237 / 255)
    static let shutter = Color(red: 244 / 255, green: 243 / 255, blue: 237 / 255)
    static let secondaryText = Color(red: 145 / 255, green: 154 / 255, blue: 146 / 255)
    static let accent = Color(red: 227 / 255, green: 194 / 255, blue: 140 / 255)
    static let divider = Color(red: 52 / 255, green: 58 / 255, blue: 52 / 255)
    static let unselected = Color(red: 120 / 255, green: 130 / 255, blue: 120 / 255)
}

enum LuminousArchiveTheme {
    static let champagneGold = Color(red: 167 / 255, green: 138 / 255, blue: 86 / 255)
    static let lunarDark = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 53 / 255, green: 61 / 255, blue: 54 / 255, alpha: 1)
            : UIColor(red: 213 / 255, green: 216 / 255, blue: 207 / 255, alpha: 1)
    })
    static let secondaryMuted = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 169 / 255, green: 181 / 255, blue: 167 / 255, alpha: 1)
            : UIColor(red: 114 / 255, green: 125 / 255, blue: 113 / 255, alpha: 1)
    })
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

enum ThemeDisplaySize: Equatable { case full, compact, detail }

struct ThemeScreenshotScreen: View {
    let themeType: ThemeType?
    var special = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: LuminousSpacing.large) {
                    Text("Luminous.")
                        .font(LuminousTypography.brand)
                        .foregroundStyle(LuminousTheme.ink)
                        .id("top")
                    if special {
                        InspirationThemeView(theme: ThemeCatalog.load().first(where: { $0.isSpecial == true }) ?? ThemeCatalog.fallback[0], size: .full)
                    } else if let themeType {
                        InspirationThemeView(theme: ThemeCatalog.load().first(where: { $0.themeType == themeType }) ?? ThemeCatalog.fallback[0], size: .full)
                    } else {
                        Text("选择今日灵光")
                            .font(LuminousTypography.section)
                        ForEach([ThemeType.color, .geometry, .character], id: \.self) { type in
                            if let theme = ThemeCatalog.load().first(where: { $0.themeType == type }) {
                                InspirationThemeView(theme: theme, size: .compact)
                                LuminousTheme.divider.frame(height: 1)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(LuminousSpacing.large)
            }
            .onAppear { proxy.scrollTo("top", anchor: .top) }
        }
        .background(LuminousTheme.paper)
    }
}

struct InspirationThemeView: View {
    let theme: PhotoPrompt
    let size: ThemeDisplaySize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var type: ThemeType { theme.themeType }
    private var category: String {
        if theme.isSpecial == true { return "SPECIAL INSPIRATION / 特别灵光" }
        if type == .walk { return "\(type.englishName) / \(type.chineseName)" }
        return "\(type.rawValue.uppercased()) / \(type.chineseName)"
    }
    private var compactCategory: String {
        if theme.isSpecial == true { return "SPECIAL INSPIRATION / 特别灵光" }
        if type == .walk { return "WALK / 偶然的散步" }
        return category
    }

    var body: some View {
        Group {
            switch size {
            case .full: full
            case .compact: compact
            case .detail: detail
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(type.chineseName)主题，\(theme.title)。\(theme.hint)")
        .accessibilityIdentifier("inspirationTheme")
    }

    private var full: some View {
        VStack(alignment: .leading, spacing: LuminousSpacing.small) {
            Text(category)
                .font(LuminousTypography.eyebrow)
                .tracking(1.4)
                .foregroundStyle(theme.isSpecial == true ? LuminousTheme.filmBrown : LuminousTheme.muted)
            if theme.isSpecial == true {
                Rectangle()
                    .fill(LuminousTheme.filmBrown)
                    .frame(width: 36, height: 1)
                    .padding(.vertical, LuminousSpacing.small)
            }
            if type != .poetry && type != .narrative {
                ThemeArtwork(theme: theme, size: .full, animated: true)
                    .aspectRatio(4 / 3, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .padding(.vertical, LuminousSpacing.small)
            }
            if type == .color || type == .colorPair {
                HStack(spacing: LuminousSpacing.small) {
                    ForEach(Array((theme.visual?.colors ?? []).enumerated()), id: \.offset) { index, hex in
                        HStack(spacing: LuminousSpacing.unit) {
                            Text((theme.visual?.colorNames ?? []).indices.contains(index) ? (theme.visual?.colorNames?[index] ?? "色彩 \(index + 1)") : "色彩 \(index + 1)")
                                .foregroundStyle(LuminousTheme.ink)
                            Text(hex)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(LuminousTheme.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .font(LuminousTypography.eyebrow)
            }
            Text(theme.title)
                .font(.system(size: theme.isSpecial == true ? 36 : (type == .poetry || type == .narrative ? 34 : 30),
                              weight: .regular, design: .serif))
                .foregroundStyle(LuminousTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(theme.hint)
                .font(LuminousTypography.supporting)
                .foregroundStyle(LuminousTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: theme.id)
    }

    private var compact: some View {
        HStack(spacing: LuminousSpacing.medium) {
            ThemeArtwork(theme: theme, size: .compact, animated: false)
                .frame(width: type == .walk ? 84 : 80, height: type == .walk ? 63 : 80)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: LuminousSpacing.unit) {
                Text(compactCategory)
                    .font(LuminousTypography.eyebrow)
                    .tracking(0.8)
                    .foregroundStyle(theme.isSpecial == true ? LuminousTheme.filmBrown : LuminousTheme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(theme.title)
                    .font(.system(.title3, design: .serif))
                    .foregroundStyle(LuminousTheme.ink)
                    .lineLimit(2)
                Text(theme.hint)
                    .font(LuminousTypography.eyebrow)
                    .foregroundStyle(LuminousTheme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: LuminousSpacing.unit)
            Image(systemName: "arrow.up.right")
                .foregroundStyle(LuminousTheme.muted)
        }
        .frame(minHeight: 88)
    }

    private var detail: some View {
        HStack(spacing: LuminousSpacing.medium) {
            ThemeArtwork(theme: theme, size: .detail, animated: false)
                .frame(width: 64, height: type == .walk ? 48 : 64)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: LuminousSpacing.unit) {
                Text(category)
                    .font(LuminousTypography.eyebrow)
                    .foregroundStyle(LuminousTheme.muted)
                Text(theme.title)
                    .font(LuminousTypography.detailPrompt)
                    .foregroundStyle(LuminousTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(theme.hint)
                    .font(LuminousTypography.eyebrow)
                    .foregroundStyle(LuminousTheme.muted)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
    }
}

private struct ThemeArtwork: View {
    let theme: PhotoPrompt
    var size: ThemeDisplaySize = .full
    var animated: Bool = false
    private var type: ThemeType { theme.themeType }
    private var colors: [Color] { (theme.visual?.colors ?? []).compactMap(Color.themeHex) }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                switch type {
                case .color:
                    colorArtwork(width: geometry.size.width)
                case .colorPair:
                    HStack(spacing: 0) {
                        (colors.first ?? LuminousTheme.moss)
                        (colors.dropFirst().first ?? LuminousTheme.paper)
                    }
                case .character, .symbol:
                    LuminousTheme.paper
                    Text(theme.visual?.glyph ?? theme.title)
                        .font(.system(size: min(geometry.size.width * 0.58, 112), weight: .light, design: .serif))
                        .minimumScaleFactor(0.55)
                        .foregroundStyle(LuminousTheme.ink)
                case .geometry:
                    LuminousTheme.paper
                    GeometryArtwork(name: theme.visual?.geometry ?? "circle")
                        .stroke(LuminousTheme.forest, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                        .padding(geometry.size.width * 0.18)
                case .light:
                    lightArtwork(style: theme.visual?.style ?? "glimmer")
                case .emotion:
                    emotionArtwork(style: theme.visual?.style ?? "open")
                case .texture:
                    TextureArtwork(style: theme.visual?.style ?? "lines")
                case .perspective:
                    LuminousTheme.paper
                    Image(systemName: "viewfinder")
                        .font(.system(size: min(geometry.size.width * 0.35, 88), weight: .ultraLight))
                        .foregroundStyle(LuminousTheme.forest)
                    Image(systemName: directionSymbol)
                        .font(.system(size: min(geometry.size.width * 0.17, 40), weight: .ultraLight))
                        .offset(x: geometry.size.width * 0.28, y: -geometry.size.height * 0.24)
                        .foregroundStyle(LuminousTheme.muted)
                case .constraint:
                    LuminousTheme.paper
                    Image(systemName: "viewfinder")
                        .font(.system(size: min(geometry.size.width * 0.4, 90), weight: .ultraLight))
                        .foregroundStyle(LuminousTheme.forest)
                    Rectangle().fill(Color.themeHex("#B85C38") ?? .red)
                        .frame(width: geometry.size.width * 0.5, height: 2)
                        .rotationEffect(.degrees(-35))
                case .contrast:
                    contrastArtwork
                case .object:
                    LuminousTheme.paper
                    if ObjectArtworkCatalog.customNames.contains(theme.visual?.object ?? "") {
                        CustomObjectArtwork(name: theme.visual?.object ?? "")
                            .stroke(LuminousTheme.forest, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                            .padding(geometry.size.width * 0.25)
                    } else {
                        Image(systemName: objectSymbol)
                            .font(.system(size: min(geometry.size.width * 0.42, 95), weight: .ultraLight))
                            .foregroundStyle(LuminousTheme.forest)
                    }
                case .poetry, .narrative:
                    LuminousTheme.paper
                    Text(type == .narrative ? "？" : String(theme.title.prefix(1)))
                        .font(.system(size: min(geometry.size.width * 0.55, 90), weight: .ultraLight, design: .serif))
                        .foregroundStyle(LuminousTheme.ink)
                case .walk:
                    WalkingRouteArtwork(visual: theme.visual, size: size, animated: animated)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(LuminousTheme.divider, lineWidth: type == .color || type == .colorPair ? 0.7 : 0))
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private func colorArtwork(width: CGFloat) -> some View {
        colors.first ?? LuminousTheme.moss
        if width >= 160, let hex = theme.visual?.colors?.first {
            Text(hex)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle((colors.first ?? .white).isLightThemeColor ? LuminousTheme.ink : .white)
        }
    }

    @ViewBuilder private func lightArtwork(style: String) -> some View {
        switch style {
        case "blueHour":
            LinearGradient(colors: [Color.themeHex("#465D73")!, Color.themeHex("#A7B8C2")!], startPoint: .top, endPoint: .bottom)
        case "reflection":
            LuminousTheme.filmSurface
            VStack(spacing: 14) {
                Capsule().fill(Color.white.opacity(0.8)).frame(width: 88, height: 2)
                Capsule().fill(Color.white.opacity(0.35)).frame(width: 125, height: 2)
                Capsule().fill(Color.white.opacity(0.15)).frame(width: 65, height: 2)
            }
        case "dappled":
            LuminousTheme.filmSurface
            Circle().fill(Color.themeHex("#D6C68F")!.opacity(0.7)).frame(width: 54).offset(x: -40, y: -35)
            Circle().fill(Color.themeHex("#D6C68F")!.opacity(0.35)).frame(width: 75).offset(x: 50, y: 40)
        default:
            RadialGradient(colors: [Color.themeHex("#EAD6A4")!, Color.themeHex("#586A61")!, LuminousTheme.filmSurface],
                           center: style == "backlight" ? .center : .topTrailing, startRadius: 3, endRadius: 145)
            if style == "backlight" || style == "silhouette" {
                Circle().fill(LuminousTheme.filmSurface).frame(width: 82, height: 82)
            } else if style == "glimmer" {
                Circle().fill(.white).frame(width: 9, height: 9)
            }
        }
    }

    private func emotionArtwork(style: String) -> some View {
        ZStack {
            LinearGradient(colors: colors.isEmpty ? [LuminousTheme.moss, LuminousTheme.paper] : colors,
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle()
                .fill(LuminousTheme.forest.opacity(style == "alone" ? 0.75 : 0.25))
                .frame(width: style == "alone" ? 24 : 70, height: style == "alone" ? 24 : 70)
                .offset(x: style == "alone" ? 45 : -25, y: style == "waiting" ? 35 : 0)
        }
    }

    private var contrastArtwork: some View {
        let parts = theme.title.components(separatedBy: "与")
        return HStack(spacing: 0) {
            Text(parts.first ?? theme.title)
                .frame(maxWidth: .infinity)
            Rectangle().fill(LuminousTheme.divider).frame(width: 1)
            Text(parts.dropFirst().joined(separator: "与"))
                .frame(maxWidth: .infinity)
        }
        .font(.system(.title, design: .serif))
        .minimumScaleFactor(0.5)
        .foregroundStyle(LuminousTheme.ink)
        .padding(12)
        .background(LuminousTheme.paper)
    }

    private var directionSymbol: String {
        switch theme.visual?.style {
        case "up": "arrow.up"
        case "down": "arrow.down"
        case "left": "arrow.left"
        case "right": "arrow.right"
        default: "arrow.up.right"
        }
    }

    private var objectSymbol: String {
        let proposed = theme.visual?.object ?? "square.on.square"
        return UIImage(systemName: proposed) == nil ? "square.on.square" : proposed
    }
}

enum ObjectArtworkCatalog {
    static let customNames: Set<String> = ["scarf", "shell", "feather", "bridge", "broom"]
}

private struct CustomObjectArtwork: Shape {
    let name: String

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var path = Path()
        switch name {
        case "shell":
            path.move(to: CGPoint(x: w * 0.5, y: h * 0.86))
            path.addQuadCurve(to: CGPoint(x: w * 0.12, y: h * 0.54), control: CGPoint(x: 0, y: h * 0.1))
            path.addQuadCurve(to: CGPoint(x: w * 0.88, y: h * 0.54), control: CGPoint(x: w * 0.5, y: -h * 0.04))
            path.addQuadCurve(to: CGPoint(x: w * 0.5, y: h * 0.86), control: CGPoint(x: w, y: h * 0.1))
            for x in [CGFloat(0.3), 0.5, 0.7] {
                path.move(to: CGPoint(x: w * 0.5, y: h * 0.82))
                path.addLine(to: CGPoint(x: w * x, y: h * 0.28))
            }
        case "feather":
            path.move(to: CGPoint(x: w * 0.22, y: h * 0.9))
            path.addQuadCurve(to: CGPoint(x: w * 0.78, y: h * 0.12), control: CGPoint(x: w * 0.36, y: h * 0.38))
            path.addQuadCurve(to: CGPoint(x: w * 0.22, y: h * 0.9), control: CGPoint(x: w * 0.96, y: h * 0.55))
            path.move(to: CGPoint(x: w * 0.12, y: h))
            path.addLine(to: CGPoint(x: w * 0.72, y: h * 0.24))
        case "bridge":
            path.move(to: CGPoint(x: 0, y: h * 0.42))
            path.addLine(to: CGPoint(x: w, y: h * 0.42))
            path.move(to: CGPoint(x: w * 0.08, y: h * 0.84))
            path.addLine(to: CGPoint(x: w * 0.08, y: h * 0.42))
            path.move(to: CGPoint(x: w * 0.92, y: h * 0.84))
            path.addLine(to: CGPoint(x: w * 0.92, y: h * 0.42))
            path.move(to: CGPoint(x: w * 0.08, y: h * 0.84))
            path.addQuadCurve(to: CGPoint(x: w * 0.92, y: h * 0.84), control: CGPoint(x: w * 0.5, y: h * 0.1))
        case "broom":
            path.move(to: CGPoint(x: w * 0.68, y: h * 0.08))
            path.addLine(to: CGPoint(x: w * 0.38, y: h * 0.72))
            path.addLine(to: CGPoint(x: w * 0.16, y: h * 0.87))
            path.addQuadCurve(to: CGPoint(x: w * 0.58, y: h * 0.95), control: CGPoint(x: w * 0.35, y: h * 1.05))
            path.addLine(to: CGPoint(x: w * 0.38, y: h * 0.72))
            for offset in [CGFloat(0.0), 0.1, 0.2] {
                path.move(to: CGPoint(x: w * (0.22 + offset), y: h * 0.82))
                path.addLine(to: CGPoint(x: w * (0.18 + offset), y: h * 0.96))
            }
        default:
            path.move(to: CGPoint(x: w * 0.18, y: h * 0.7))
            path.addQuadCurve(to: CGPoint(x: w * 0.75, y: h * 0.38), control: CGPoint(x: w * 0.26, y: h * 0.1))
            path.addLine(to: CGPoint(x: w * 0.85, y: h * 0.83))
            path.move(to: CGPoint(x: w * 0.38, y: h * 0.62))
            path.addLine(to: CGPoint(x: w * 0.54, y: h * 0.88))
        }
        return path
    }
}

private struct TextureArtwork: View {
    let style: String

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color.themeHex("#E8EDE4")!))
            for index in 0..<18 {
                let x = CGFloat(index) * size.width / 17
                let y = CGFloat((index * 7) % 17) * size.height / 17
                var path = Path()
                switch style {
                case "dots", "grain":
                    path.addEllipse(in: CGRect(x: x, y: y, width: style == "grain" ? 2 : 5, height: style == "grain" ? 2 : 5))
                case "waves":
                    path.move(to: CGPoint(x: x - 10, y: y))
                    path.addQuadCurve(to: CGPoint(x: x + 20, y: y), control: CGPoint(x: x + 5, y: y - 14))
                case "folds":
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x + CGFloat((index % 3) - 1) * 9, y: size.height))
                default:
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                }
                context.stroke(path, with: .color(LuminousTheme.forest.opacity(0.24)), lineWidth: 1)
            }
        }
    }
}

private struct GeometryArtwork: Shape {
    let name: String

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var path = Path()
        func line(_ a: CGPoint, _ b: CGPoint) { path.move(to: a); path.addLine(to: b) }
        switch name {
        case "circle":
            let diameter = min(w, h) * 0.76
            path.addEllipse(in: CGRect(x: (w - diameter) / 2, y: (h - diameter) / 2,
                                       width: diameter, height: diameter))
        case "openCircle":
            path.addArc(center: CGPoint(x: w / 2, y: h / 2), radius: min(w, h) * 0.38,
                        startAngle: .degrees(30), endAngle: .degrees(315), clockwise: false)
        case "golden":
            path.addRect(rect.insetBy(dx: w * 0.12, dy: h * 0.12))
            line(CGPoint(x: w * 0.618, y: h * 0.12), CGPoint(x: w * 0.618, y: h * 0.88))
            line(CGPoint(x: w * 0.12, y: h * 0.59), CGPoint(x: w * 0.618, y: h * 0.59))
        case "triangle":
            path.move(to: CGPoint(x: w / 2, y: h * 0.08))
            path.addLine(to: CGPoint(x: w * 0.92, y: h * 0.88))
            path.addLine(to: CGPoint(x: w * 0.08, y: h * 0.88))
            path.closeSubpath()
        case "square", "rectangle", "frame", "border", "empty":
            path.addRect(rect.insetBy(dx: w * 0.15, dy: h * 0.15))
            if name == "frame" { path.addRect(rect.insetBy(dx: w * 0.29, dy: h * 0.29)) }
        case "parallel", "diagonal", "horizontal":
            let horizontal = name == "horizontal"
            for i in 0..<3 {
                let p = CGFloat(i + 1) / 4
                line(CGPoint(x: horizontal ? 0 : w * p, y: horizontal ? h * p : 0),
                     CGPoint(x: horizontal ? w : w * (p + 0.25), y: horizontal ? h * p : h))
            }
        case "cross":
            line(CGPoint(x: w * 0.15, y: h * 0.2), CGPoint(x: w * 0.85, y: h * 0.8))
            line(CGPoint(x: w * 0.8, y: h * 0.15), CGPoint(x: w * 0.2, y: h * 0.85))
        case "mirror":
            line(CGPoint(x: w / 2, y: 0), CGPoint(x: w / 2, y: h))
            path.addEllipse(in: CGRect(x: w * 0.1, y: h * 0.28, width: w * 0.23, height: h * 0.44))
            path.addEllipse(in: CGRect(x: w * 0.67, y: h * 0.28, width: w * 0.23, height: h * 0.44))
        case "rings", "repeat", "overlap":
            for i in 0..<3 {
                let diameter = min(w, h) * (0.82 - CGFloat(i) * 0.23)
                path.addEllipse(in: CGRect(x: (w - diameter) / 2, y: (h - diameter) / 2,
                                           width: diameter, height: diameter))
            }
        case "grid", "thirds":
            for i in 1...2 {
                let p = CGFloat(i) / 3
                line(CGPoint(x: w * p, y: 0), CGPoint(x: w * p, y: h))
                line(CGPoint(x: 0, y: h * p), CGPoint(x: w, y: h * p))
            }
        case "radial":
            for i in 0..<8 {
                let a = CGFloat(i) * .pi / 4
                line(CGPoint(x: w / 2, y: h / 2),
                     CGPoint(x: w / 2 + cos(a) * w * 0.43, y: h / 2 + sin(a) * h * 0.43))
            }
        case "spiral":
            for step in 0...80 {
                let angle = CGFloat(step) * .pi / 12
                let radius = CGFloat(step) / 80 * min(w, h) * 0.43
                let point = CGPoint(x: w / 2 + cos(angle) * radius, y: h / 2 + sin(angle) * radius)
                if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
        case "wave", "curve", "arc":
            path.move(to: CGPoint(x: w * 0.08, y: h * 0.72))
            path.addCurve(to: CGPoint(x: w * 0.92, y: h * 0.3),
                          control1: CGPoint(x: w * 0.38, y: -h * 0.1),
                          control2: CGPoint(x: w * 0.6, y: h * 1.1))
        case "zigzag", "steps", "path":
            let points: [CGPoint]
            if name == "steps" {
                points = [CGPoint(x: 0, y: h * 0.8), CGPoint(x: w * 0.3, y: h * 0.8),
                          CGPoint(x: w * 0.3, y: h * 0.55), CGPoint(x: w * 0.6, y: h * 0.55),
                          CGPoint(x: w * 0.6, y: h * 0.3), CGPoint(x: w, y: h * 0.3)]
            } else if name == "path" {
                points = [CGPoint(x: w * 0.35, y: h), CGPoint(x: w * 0.44, y: 0),
                          CGPoint(x: w * 0.56, y: 0), CGPoint(x: w * 0.65, y: h)]
            } else {
                points = [CGPoint(x: 0, y: h * 0.7), CGPoint(x: w * 0.25, y: h * 0.25),
                          CGPoint(x: w * 0.5, y: h * 0.7), CGPoint(x: w * 0.75, y: h * 0.25),
                          CGPoint(x: w, y: h * 0.7)]
            }
            path.addLines(points)
        case "points":
            for i in 0..<3 { path.addEllipse(in: CGRect(x: w * CGFloat(i + 1) / 4, y: h / 2, width: 4, height: 4)) }
        default:
            path.move(to: CGPoint(x: w * 0.1, y: h * 0.15))
            path.addLine(to: CGPoint(x: w * 0.36, y: h * 0.75))
            path.addLine(to: CGPoint(x: w * 0.66, y: h * 0.38))
            path.addLine(to: CGPoint(x: w * 0.9, y: h * 0.85))
        }
        return path
    }
}

extension Color {
    static func themeHex(_ hex: String) -> Color? {
        guard hex.range(of: "^#[0-9A-Fa-f]{6}$", options: .regularExpression) != nil,
              let value = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        return Color(red: Double((value >> 16) & 255) / 255,
                     green: Double((value >> 8) & 255) / 255,
                     blue: Double(value & 255) / 255)
    }

    var isLightThemeColor: Bool {
        let ui = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return r * 0.299 + g * 0.587 + b * 0.114 > 0.58
    }
}

#Preview("十四类主题预览") {
    ScrollView {
        VStack(spacing: 20) {
            ForEach(ThemeType.allCases, id: \.self) { type in
                if let theme = ThemeCatalog.load().first(where: { $0.themeType == type }) {
                    InspirationThemeView(theme: theme, size: .compact)
                    Rectangle().fill(LuminousTheme.divider).frame(height: 1)
                }
            }
        }
        .padding(24)
    }
    .background(LuminousTheme.paper)
}

#Preview("完整主题") {
    InspirationThemeView(theme: ThemeCatalog.load().first(where: { $0.themeType == .color }) ?? ThemeCatalog.fallback[0], size: .full)
        .padding(24)
        .background(LuminousTheme.paper)
}

#Preview("作品详情主题") {
    InspirationThemeView(theme: ThemeCatalog.load().first(where: { $0.themeType == .geometry }) ?? ThemeCatalog.fallback[0], size: .detail)
        .padding(24)
        .background(LuminousTheme.paper)
}
