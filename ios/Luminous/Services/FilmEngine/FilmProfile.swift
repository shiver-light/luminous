import CoreGraphics
import Foundation

struct FilmCurvePoint: Codable, Equatable, Sendable {
    let x: Double
    let y: Double
}

enum PaperTemplateKind: String, Codable, CaseIterable, Sendable {
    case classic
    case spectra
    case peelApart

    var displayName: String {
        switch self {
        case .classic: "Classic"
        case .spectra: "Spectra"
        case .peelApart: "Peel-Apart"
        }
    }
}

struct PaperTemplate: Codable, Equatable, Sendable {
    let id: String
    let templateKind: PaperTemplateKind
    let outputWidth: Int
    let outputHeight: Int
    let imageWidth: Int
    let imageHeight: Int
    let leftInset: Int
    let topInset: Int
    let bottomInset: Int
    let paperHex: String
    let embossOpacity: Double
    let emulsionTextureOpacity: Double
    let simulatedDevelopmentSeconds: Int

    var imageAspectRatio: CGFloat {
        CGFloat(imageWidth) / CGFloat(max(imageHeight, 1))
    }

    var outputSize: CGSize {
        CGSize(width: outputWidth, height: outputHeight)
    }

    var imageRectTopDown: CGRect {
        CGRect(x: leftInset, y: topInset, width: imageWidth, height: imageHeight)
    }

    var imageRectCoreGraphics: CGRect {
        CGRect(x: leftInset, y: bottomInset, width: imageWidth, height: imageHeight)
    }

    var paperRGB: (r: Double, g: Double, b: Double) {
        let hex = paperHex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        return (r, g, b)
    }
}

struct LensProfile: Equatable, Sendable {
    var softnessRadius: Double
    var referenceWidth: Double
    var vignetteAmount: Double
    var bloomAmount: Double
}

struct DevelopmentProfile: Equatable, Sendable {
    var grainAmount: Double
    var developmentVariation: Double
    var edgeIrregularity: Double
    var simulatedDurationSeconds: Int
    var halationEnabled: Bool
    var lightLeakEnabled: Bool
    var agingEnabled: Bool
}

struct FilmProfile: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let version: Int
    let name: String
    let eraLabel: String
    let subtitle: String
    let virtualISO: Int
    var saturation: Double
    var contrast: Double
    var warmthOffsetKelvin: Double
    var blackPoint: Double
    var whitePoint: Double
    var softnessRadius: Double
    var referenceWidth: Double
    var grainAmount: Double
    var vignetteAmount: Double
    var bloomAmount: Double
    var developmentVariation: Double
    var edgeIrregularity: Double
    var halationEnabled: Bool
    var lightLeakEnabled: Bool
    var agingEnabled: Bool
    var shadowTintRGB: [Double]
    var highlightTintRGB: [Double]
    var toneCurvePoints: [FilmCurvePoint]
    var lutFileName: String?
    var paperTemplate: PaperTemplate?

    var lensProfile: LensProfile {
        LensProfile(
            softnessRadius: softnessRadius,
            referenceWidth: referenceWidth,
            vignetteAmount: vignetteAmount,
            bloomAmount: bloomAmount
        )
    }

    var developmentProfile: DevelopmentProfile {
        DevelopmentProfile(
            grainAmount: grainAmount,
            developmentVariation: developmentVariation,
            edgeIrregularity: edgeIrregularity,
            simulatedDurationSeconds: paperTemplate?.simulatedDevelopmentSeconds ?? 45,
            halationEnabled: halationEnabled,
            lightLeakEnabled: lightLeakEnabled,
            agingEnabled: agingEnabled
        )
    }

    var stockBadgeText: String {
        "\(name) · ISO \(virtualISO)"
    }
}

struct FilmRenderOptions: Equatable, Sendable {
    var enableLensSoftness: Bool = true
    var enableBloom: Bool = true
    var enableColorResponse: Bool = true
    var enableToneCurve: Bool = true
    var enableGrain: Bool = true
    var enableDevelopmentVariation: Bool = true
    var enableVignette: Bool = true
}

enum FilmProfileCatalog {
    static let classicPaperSX70 = PaperTemplate(
        id: "classic",
        templateKind: .classic,
        outputWidth: 1769,
        outputHeight: 2150,
        imageWidth: 1536,
        imageHeight: 1579,
        leftInset: 116,
        topInset: 116,
        bottomInset: 455,
        paperHex: "#F6F3EB",
        embossOpacity: 0.035,
        emulsionTextureOpacity: 0.025,
        simulatedDevelopmentSeconds: 60
    )

    static let classicPaper600 = PaperTemplate(
        id: "classic",
        templateKind: .classic,
        outputWidth: 1769,
        outputHeight: 2150,
        imageWidth: 1536,
        imageHeight: 1579,
        leftInset: 116,
        topInset: 116,
        bottomInset: 455,
        paperHex: "#F7F4ED",
        embossOpacity: 0.040,
        emulsionTextureOpacity: 0.030,
        simulatedDevelopmentSeconds: 45
    )

    static let spectraPaper = PaperTemplate(
        id: "spectra",
        templateKind: .spectra,
        outputWidth: 2060,
        outputHeight: 2040,
        imageWidth: 1820,
        imageHeight: 1460,
        leftInset: 120,
        topInset: 120,
        bottomInset: 460,
        paperHex: "#F5F4EF",
        embossOpacity: 0.030,
        emulsionTextureOpacity: 0.020,
        simulatedDevelopmentSeconds: 45
    )

    static let peelApartPaper = PaperTemplate(
        id: "peel_apart",
        templateKind: .peelApart,
        outputWidth: 2160,
        outputHeight: 1660,
        imageWidth: 1900,
        imageHeight: 1460,
        leftInset: 130,
        topInset: 100,
        bottomInset: 100,
        paperHex: "#F3EFE4",
        embossOpacity: 0.050,
        emulsionTextureOpacity: 0.045,
        simulatedDevelopmentSeconds: 15
    )

    static let sx70: FilmProfile = loadProfile(named: "sx70") ?? FilmProfile(
        id: "polaroid_sx70",
        version: 1,
        name: "SX-70",
        eraLabel: "1972",
        subtitle: "Soft & Timeless",
        virtualISO: 160,
        saturation: 0.78,
        contrast: 0.94,
        warmthOffsetKelvin: 450,
        blackPoint: 0.08,
        whitePoint: 0.94,
        softnessRadius: 0.45,
        referenceWidth: 1536,
        grainAmount: 0.020,
        vignetteAmount: 0.12,
        bloomAmount: 0.10,
        developmentVariation: 0.04,
        edgeIrregularity: 0.0,
        halationEnabled: false,
        lightLeakEnabled: false,
        agingEnabled: false,
        shadowTintRGB: [0.0, 0.0, 0.0],
        highlightTintRGB: [0.012, 0.008, -0.005],
        toneCurvePoints: [
            FilmCurvePoint(x: 0.00, y: 0.08),
            FilmCurvePoint(x: 0.25, y: 0.27),
            FilmCurvePoint(x: 0.50, y: 0.52),
            FilmCurvePoint(x: 0.75, y: 0.77),
            FilmCurvePoint(x: 1.00, y: 0.94)
        ],
        lutFileName: nil,
        paperTemplate: classicPaperSX70
    )

    static let polaroid600: FilmProfile = loadProfile(named: "polaroid600") ?? FilmProfile(
        id: "polaroid_600",
        version: 1,
        name: "600",
        eraLabel: "1981",
        subtitle: "Warm & Classic",
        virtualISO: 640,
        saturation: 0.84,
        contrast: 1.06,
        warmthOffsetKelvin: 350,
        blackPoint: 0.06,
        whitePoint: 0.94,
        softnessRadius: 0.65,
        referenceWidth: 1536,
        grainAmount: 0.035,
        vignetteAmount: 0.18,
        bloomAmount: 0.08,
        developmentVariation: 0.06,
        edgeIrregularity: 0.0,
        halationEnabled: false,
        lightLeakEnabled: false,
        agingEnabled: false,
        shadowTintRGB: [0.0, 0.0, 0.0],
        highlightTintRGB: [0.008, 0.004, -0.004],
        toneCurvePoints: [
            FilmCurvePoint(x: 0.00, y: 0.06),
            FilmCurvePoint(x: 0.25, y: 0.22),
            FilmCurvePoint(x: 0.50, y: 0.52),
            FilmCurvePoint(x: 0.75, y: 0.79),
            FilmCurvePoint(x: 1.00, y: 0.94)
        ],
        lutFileName: nil,
        paperTemplate: classicPaper600
    )

    static let spectra: FilmProfile = loadProfile(named: "spectra") ?? FilmProfile(
        id: "polaroid_spectra",
        version: 1,
        name: "Spectra",
        eraLabel: "1986",
        subtitle: "Wide & Cinematic",
        virtualISO: 640,
        saturation: 0.92,
        contrast: 1.02,
        warmthOffsetKelvin: 100,
        blackPoint: 0.04,
        whitePoint: 0.97,
        softnessRadius: 0.40,
        referenceWidth: 1820,
        grainAmount: 0.025,
        vignetteAmount: 0.08,
        bloomAmount: 0.05,
        developmentVariation: 0.03,
        edgeIrregularity: 0.0,
        halationEnabled: false,
        lightLeakEnabled: false,
        agingEnabled: false,
        shadowTintRGB: [0.0, 0.0, 0.0],
        highlightTintRGB: [0.0, 0.0, 0.0],
        toneCurvePoints: [
            FilmCurvePoint(x: 0.00, y: 0.04),
            FilmCurvePoint(x: 0.25, y: 0.24),
            FilmCurvePoint(x: 0.50, y: 0.51),
            FilmCurvePoint(x: 0.75, y: 0.77),
            FilmCurvePoint(x: 1.00, y: 0.97)
        ],
        lutFileName: nil,
        paperTemplate: spectraPaper
    )

    static let type669: FilmProfile = loadProfile(named: "type669") ?? FilmProfile(
        id: "polaroid_type669",
        version: 1,
        name: "Type 669",
        eraLabel: "Peel-Apart",
        subtitle: "Soft & Organic",
        virtualISO: 80,
        saturation: 0.75,
        contrast: 0.92,
        warmthOffsetKelvin: 500,
        blackPoint: 0.09,
        whitePoint: 0.93,
        softnessRadius: 0.60,
        referenceWidth: 1900,
        grainAmount: 0.030,
        vignetteAmount: 0.05,
        bloomAmount: 0.08,
        developmentVariation: 0.10,
        edgeIrregularity: 0.08,
        halationEnabled: false,
        lightLeakEnabled: false,
        agingEnabled: false,
        shadowTintRGB: [-0.015, 0.014, 0.010],
        highlightTintRGB: [0.016, 0.012, -0.010],
        toneCurvePoints: [
            FilmCurvePoint(x: 0.00, y: 0.09),
            FilmCurvePoint(x: 0.25, y: 0.28),
            FilmCurvePoint(x: 0.50, y: 0.52),
            FilmCurvePoint(x: 0.75, y: 0.75),
            FilmCurvePoint(x: 1.00, y: 0.93)
        ],
        lutFileName: nil,
        paperTemplate: peelApartPaper
    )

    /// Backward-compatible alias for existing Classic 600 references.
    static var classic600: FilmProfile { polaroid600 }

    static let allProfiles: [FilmProfile] = [sx70, polaroid600, spectra, type669]

    static func canonicalFilmId(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        switch trimmed {
        case "polaroidSX70": return "polaroid_sx70"
        case "polaroid600", "classic600", "classic-600": return "polaroid_600"
        case "polaroidSpectra": return "polaroid_spectra"
        case "polaroidType669": return "polaroid_type669"
        default: return trimmed
        }
    }

    static func profile(id: String) -> FilmProfile? {
        let canonical = canonicalFilmId(id) ?? id
        return allProfiles.first { $0.id == canonical }
    }

    static func paperTemplate(for kind: PaperTemplateKind) -> PaperTemplate {
        switch kind {
        case .classic: classicPaper600
        case .spectra: spectraPaper
        case .peelApart: peelApartPaper
        }
    }

    static func loadProfile(named name: String) -> FilmProfile? {
        let bundles = [Bundle.main, Bundle(for: FilmEngine.self)]
        for bundle in bundles {
            if let url = bundle.url(forResource: name, withExtension: "json", subdirectory: "Profiles") ??
                         bundle.url(forResource: name, withExtension: "json"),
               let data = try? Data(contentsOf: url),
               let profile = try? JSONDecoder().decode(FilmProfile.self, from: data) {
                return profile
            }
        }
        return nil
    }
}

enum PaperMode: String, Codable, Sendable, Equatable {
    case builtIn
    case auto
    case none
}

enum AutoPaperTemplateID: String, Codable, CaseIterable, Identifiable, Sendable {
    case classic
    case minimal
    case gallery

    var id: String { rawValue }

    var title: String {
        switch self {
        case .classic: "Classic"
        case .minimal: "Minimal"
        case .gallery: "Gallery"
        }
    }

    var subtitle: String {
        switch self {
        case .classic: "经典留白"
        case .minimal: "极简细边"
        case .gallery: "画廊宽幅"
        }
    }
}

struct AutoPaperTemplate: Codable, Equatable, Sendable {
    let id: String
    let title: String
    let subtitle: String
    let topRatio: CGFloat
    let sideRatio: CGFloat
    let bottomRatio: CGFloat
    let paperHex: String
    let embossOpacity: Double
    let textureOpacity: Double
}

struct PaperRenderSnapshot: Codable, Equatable, Sendable {
    let paperMode: PaperMode
    let paperTemplateId: String?
    let autoPaperEnabled: Bool
}

enum AutoPaperCatalog {
    static let classic = AutoPaperTemplate(
        id: "classic",
        title: "Classic",
        subtitle: "经典留白",
        topRatio: 0.04,
        sideRatio: 0.04,
        bottomRatio: 0.14,
        paperHex: "#F7F4ED",
        embossOpacity: 0.030,
        textureOpacity: 0.020
    )

    static let minimal = AutoPaperTemplate(
        id: "minimal",
        title: "Minimal",
        subtitle: "极简细边",
        topRatio: 0.025,
        sideRatio: 0.025,
        bottomRatio: 0.025,
        paperHex: "#F9F8F3",
        embossOpacity: 0.020,
        textureOpacity: 0.015
    )

    static let gallery = AutoPaperTemplate(
        id: "gallery",
        title: "Gallery",
        subtitle: "画廊宽幅",
        topRatio: 0.08,
        sideRatio: 0.08,
        bottomRatio: 0.10,
        paperHex: "#FAF9F5",
        embossOpacity: 0.025,
        textureOpacity: 0.018
    )

    static let allTemplates: [AutoPaperTemplate] = [classic, minimal, gallery]

    static func template(for id: AutoPaperTemplateID) -> AutoPaperTemplate {
        switch id {
        case .classic: classic
        case .minimal: minimal
        case .gallery: gallery
        }
    }

    static func template(id: String?) -> AutoPaperTemplate {
        guard let id, let parsed = AutoPaperTemplateID(rawValue: id) else {
            return classic
        }
        return template(for: parsed)
    }
}

enum AutoPaperPreferences {
    static let enabledKey = "autoPaperEnabled"
    static let templateKey = "autoPaperTemplateId"

    static func isEnabled(defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: enabledKey)
    }

    static func setEnabled(_ enabled: Bool, defaults: UserDefaults = .standard) {
        defaults.set(enabled, forKey: enabledKey)
    }

    static func templateID(defaults: UserDefaults = .standard) -> AutoPaperTemplateID {
        guard let raw = defaults.string(forKey: templateKey),
              let parsed = AutoPaperTemplateID(rawValue: raw) else {
            return .classic
        }
        return parsed
    }

    static func setTemplateID(_ id: AutoPaperTemplateID, defaults: UserDefaults = .standard) {
        defaults.set(id.rawValue, forKey: templateKey)
    }

    static func snapshot(filmHasNativePaper: Bool, defaults: UserDefaults = .standard) -> PaperRenderSnapshot {
        if filmHasNativePaper {
            return PaperRenderSnapshot(paperMode: .builtIn, paperTemplateId: nil, autoPaperEnabled: false)
        }
        if isEnabled(defaults: defaults) {
            return PaperRenderSnapshot(
                paperMode: .auto,
                paperTemplateId: templateID(defaults: defaults).rawValue,
                autoPaperEnabled: true
            )
        }
        return PaperRenderSnapshot(paperMode: .none, paperTemplateId: nil, autoPaperEnabled: false)
    }
}
