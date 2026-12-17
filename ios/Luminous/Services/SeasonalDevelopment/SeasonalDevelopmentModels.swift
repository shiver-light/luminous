import Foundation

enum SeasonalDevelopmentMode: String, Codable, CaseIterable, Sendable {
    case natural
    case seasonal
    case standard

    var titleZh: String {
        switch self {
        case .natural: return "自然显影"
        case .seasonal: return "季节显影"
        case .standard: return "标准显影"
        }
    }

    var subtitleZh: String {
        switch self {
        case .natural: return "根据拍摄时的气温显影。"
        case .seasonal: return "让四季改变照片的颜色。"
        case .standard: return "保留相纸原本的色彩。"
        }
    }

    static func from(raw: String?) -> SeasonalDevelopmentMode {
        guard let raw, let mode = SeasonalDevelopmentMode(rawValue: raw) else {
            return .natural
        }
        return mode
    }
}

enum TemperatureSource: String, Codable, Sendable {
    case actual
    case simulated
    case standard
}

enum DevelopmentState: String, Codable, CaseIterable, Sendable {
    case extremeCold
    case cold
    case cool
    case mild
    case normal
    case warm
    case hot
    case veryHot
    case extremeHot

    var titleZh: String {
        switch self {
        case .extremeCold: return "极寒"
        case .cold: return "寒冷"
        case .cool: return "微冷"
        case .mild: return "清凉"
        case .normal: return "正常"
        case .warm: return "温暖"
        case .hot: return "炎热"
        case .veryHot: return "高温"
        case .extremeHot: return "极热"
        }
    }

    var titleEn: String {
        switch self {
        case .extremeCold: return "Extreme Cold"
        case .cold: return "Cold"
        case .cool: return "Cool"
        case .mild: return "Mild"
        case .normal: return "Normal"
        case .warm: return "Warm"
        case .hot: return "Hot"
        case .veryHot: return "Very Hot"
        case .extremeHot: return "Extreme Heat"
        }
    }

    var archiveTagEn: String {
        switch self {
        case .extremeCold, .cold: return "COLD DEVELOPED"
        case .cool, .mild: return "COOL DEVELOPED"
        case .normal: return "STANDARD DEVELOPMENT"
        case .warm: return "WARM DEVELOPED"
        case .hot, .veryHot, .extremeHot: return "HEAT DEVELOPED"
        }
    }
}

struct TemperatureResponseProfile: Codable, Equatable, Sendable {
    var enabled: Bool
    var coldSensitivity: Double
    var heatSensitivity: Double
    var grainSensitivity: Double
    var contrastSensitivity: Double
    var unevennessSensitivity: Double
    var defectSensitivity: Double
    var supportsColorShift: Bool

    static let builtin: [String: TemperatureResponseProfile] = [
        "polaroid_600": TemperatureResponseProfile(
            enabled: true,
            coldSensitivity: 1.00,
            heatSensitivity: 1.00,
            grainSensitivity: 1.00,
            contrastSensitivity: 1.00,
            unevennessSensitivity: 1.00,
            defectSensitivity: 1.00,
            supportsColorShift: true
        ),
        "polaroid_sx70": TemperatureResponseProfile(
            enabled: true,
            coldSensitivity: 1.20,
            heatSensitivity: 0.90,
            grainSensitivity: 1.10,
            contrastSensitivity: 1.05,
            unevennessSensitivity: 1.15,
            defectSensitivity: 1.10,
            supportsColorShift: true
        ),
        "polaroid_spectra": TemperatureResponseProfile(
            enabled: true,
            coldSensitivity: 1.10,
            heatSensitivity: 1.15,
            grainSensitivity: 1.05,
            contrastSensitivity: 1.05,
            unevennessSensitivity: 1.10,
            defectSensitivity: 1.05,
            supportsColorShift: true
        ),
        "polaroid_type669": TemperatureResponseProfile(
            enabled: true,
            coldSensitivity: 1.15,
            heatSensitivity: 1.05,
            grainSensitivity: 1.05,
            contrastSensitivity: 1.05,
            unevennessSensitivity: 1.20,
            defectSensitivity: 1.15,
            supportsColorShift: true
        ),
    ]

    static func forFilmStock(_ filmStockID: String?) -> TemperatureResponseProfile? {
        guard let filmStockID else { return nil }
        return builtin[filmStockID]
    }

    static func isSupportedPolaroid(_ filmStockID: String?) -> Bool {
        forFilmStock(filmStockID)?.enabled == true
    }
}

enum ChemicalDefectType: String, Codable, CaseIterable, Sendable {
    case none
    case edgeUnderdevelopment
    case milkyPatch
    case greenChemicalStain
    case unevenDevelopment
    case magentaChemicalBleed
    case warmEdgeFog
    case colorFading
    case purpleChemicalStain

    static let coldTypes: [ChemicalDefectType] = [
        .edgeUnderdevelopment,
        .milkyPatch,
        .greenChemicalStain,
        .unevenDevelopment,
    ]

    static let heatTypes: [ChemicalDefectType] = [
        .magentaChemicalBleed,
        .warmEdgeFog,
        .colorFading,
        .purpleChemicalStain,
    ]
}

struct DefectParameters: Codable, Equatable, Sendable {
    var type: String
    var centerX: Double
    var centerY: Double
    var radius: Double
    var angleRadians: Double
    var strength: Double
    var softness: Double
    var seed: Int64
}

struct ResolvedSeasonalRenderParameters: Codable, Equatable, Sendable {
    var isApplied: Bool = false
    var coldIntensity: Double = 0.0
    var heatIntensity: Double = 0.0
    var redGain: Double = 1.0
    var greenGain: Double = 1.0
    var blueGain: Double = 1.0
    var saturationDelta: Double = 0.0
    var contrastDelta: Double = 0.0
    var blackPointLift: Double = 0.0
    var highlightCompression: Double = 0.0
    var highlightBloomDelta: Double = 0.0
    var grainDelta: Double = 0.0
    var softnessDelta: Double = 0.0
    var unevennessDelta: Double = 0.0
    var exposureVariationEV: Double = 0.0
    var edgeDevelopmentFactor: Double = 1.0
    var colorTendencyZh: String = "自然"
    var colorTendencyEn: String = "Neutral"
    var defect: DefectParameters? = nil
}

struct DevelopmentSnapshot: Codable, Equatable, Sendable {
    var schemaVersion: Int = 1
    var algorithmVersion: Int = 1
    var filmStockID: String
    var mode: String
    var temperatureCelsius: Double?
    var temperatureSource: String
    var developmentState: String
    var capturedAt: Date
    var timezoneIdentifier: String
    var coldFactor: Double = 0.0
    var heatFactor: Double = 0.0
    var coldSensitivity: Double = 1.0
    var heatSensitivity: Double = 1.0
    var developmentSeed: Int64
    var tintVariation: Double = 1.0
    var grainVariation: Double = 1.0
    var exposureVariation: Double = 0.0
    var chemicalSpreadVariation: Double = 1.0
    var edgeDevelopmentVariation: Double = 1.0
    var defectType: String = ChemicalDefectType.none.rawValue
    var defectParameters: DefectParameters? = nil
    var resolvedRenderParameters: ResolvedSeasonalRenderParameters = ResolvedSeasonalRenderParameters()
}
