import Foundation

enum CaptureTimeSource: String, Codable, Sendable {
    case shutterClaim
    case exif
    case artworkTimestamp
}

enum DirectionReferenceFrame: String, Codable, Sendable {
    case trueNorth
    case magneticNorth
    case unavailable
}

enum PerspectiveCategory: String, Codable, Sendable {
    case lookingDown
    case eyeLevel
    case lookingUp

    var chineseTitle: String {
        switch self {
        case .lookingDown: "俯视"
        case .eyeLevel: "平视"
        case .lookingUp: "仰望"
        }
    }

    var descriptionText: String {
        switch self {
        case .lookingDown: "今天，你低头寻找细节。"
        case .eyeLevel: "今天，你平视着眼前的生活。"
        case .lookingUp: "今天，你抬头看了世界。"
        }
    }

    static func classify(elevationDegrees: Double) -> PerspectiveCategory {
        if elevationDegrees < -10.0 { return .lookingDown }
        if elevationDegrees > 10.0 { return .lookingUp }
        return .eyeLevel
    }
}

struct CameraOrientationMetadata: Codable, Equatable, Sendable {
    var azimuthDegrees: Double?
    var elevationDegrees: Double
    var rollDegrees: Double
    var headingAccuracy: Double?
    var referenceFrame: DirectionReferenceFrame
    var sampledAt: Date
    var isValid: Bool

    var chineseDirection: String? {
        guard let azimuth = normalizedAzimuth else { return nil }
        let names = ["北", "东北", "东", "东南", "南", "西南", "西", "西北"]
        let index = Int(((azimuth + 22.5).truncatingRemainder(dividingBy: 360.0)) / 45.0)
        return names[index % 8]
    }

    var englishAbbreviation: String? {
        guard let azimuth = normalizedAzimuth else { return nil }
        let codes = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        let index = Int(((azimuth + 22.5).truncatingRemainder(dividingBy: 360.0)) / 45.0)
        return codes[index % 8]
    }

    var clockHour: Int? {
        guard let azimuth = normalizedAzimuth else { return nil }
        // Each clock hour = 30 degrees; half-hour (15°) rounds clockwise
        let shifted = (azimuth + 15.0).truncatingRemainder(dividingBy: 360.0)
        let hour = Int(shifted / 30.0)
        return hour == 0 ? 12 : hour
    }

    var clockLabel: String? {
        guard let hour = clockHour else { return nil }
        return "\(hour)点钟方向"
    }

    var perspectiveCategory: PerspectiveCategory {
        PerspectiveCategory.classify(elevationDegrees: elevationDegrees)
    }

    var normalizedAzimuth: Double? {
        guard let azimuthDegrees, isValid, referenceFrame != .unavailable else { return nil }
        let mod = azimuthDegrees.truncatingRemainder(dividingBy: 360.0)
        return mod < 0 ? mod + 360.0 : mod
    }
}

enum WeatherStatus: String, Codable, Sendable {
    case pending
    case available
    case unavailable
    case failed
}

struct WeatherMetadata: Codable, Equatable, Sendable {
    var status: WeatherStatus
    var condition: String?
    var symbolName: String?
    var temperatureCelsius: Double?
    var apparentTemperatureCelsius: Double?
    var humidityPercent: Double?
    var windSpeedMetersPerSecond: Double?
    var windDirection: String?
    var observationTime: Date?
    var fetchedAt: Date?
    var source: String?
}

enum LightPeriod: String, Codable, CaseIterable, Sendable {
    case night
    case dawn
    case blueHour
    case goldenHour
    case morning
    case daylight
    case noon
    case dusk

    var chineseName: String {
        switch self {
        case .night: "深夜"
        case .dawn: "黎明"
        case .blueHour: "蓝调时刻"
        case .goldenHour: "黄金时刻"
        case .morning: "清晨"
        case .daylight: "日间"
        case .noon: "正午"
        case .dusk: "黄昏"
        }
    }

    var englishName: String {
        switch self {
        case .night: "NIGHT"
        case .dawn: "DAWN"
        case .blueHour: "BLUE HOUR"
        case .goldenHour: "GOLDEN HOUR"
        case .morning: "MORNING"
        case .daylight: "DAYLIGHT"
        case .noon: "NOON"
        case .dusk: "DUSK"
        }
    }

    var symbolName: String {
        switch self {
        case .night: "moon.stars"
        case .dawn, .dusk: "sunrise"
        case .blueHour: "moon.haze"
        case .goldenHour: "sun.horizon"
        case .morning, .daylight, .noon: "sun.max"
        }
    }
}

struct SolarMetadata: Codable, Equatable, Sendable {
    var azimuthDegrees: Double
    var elevationDegrees: Double
    var sunrise: Date?
    var sunset: Date?
    var solarNoon: Date?
    var lightPeriod: LightPeriod
    var minutesToSunriseOrSunset: Int?
    var calculationVersion: Int
    var isCalculatedOnly: Bool
}

enum LunarPhaseType: String, Codable, CaseIterable, Sendable {
    case newMoon
    case waxingCrescent
    case firstQuarter
    case waxingGibbous
    case fullMoon
    case waningGibbous
    case lastQuarter
    case waningCrescent

    var chineseName: String {
        switch self {
        case .newMoon: "新月"
        case .waxingCrescent: "娥眉月"
        case .firstQuarter: "上弦月"
        case .waxingGibbous: "盈凸月"
        case .fullMoon: "满月"
        case .waningGibbous: "亏凸月"
        case .lastQuarter: "下弦月"
        case .waningCrescent: "残月"
        }
    }
}

struct LunarMetadata: Codable, Equatable, Sendable {
    var phase: LunarPhaseType
    var illuminationPercent: Double
    var lunarAgeDays: Double
    var calculationVersion: Int
}

struct CameraEXIFMetadata: Codable, Equatable, Sendable {
    var focalLengthMM: Double?
    var focalLength35mm: Int?
    var aperture: Double?
    var exposureTimeSeconds: Double?
    var iso: Int?
    var exposureBias: Double?
    var flashFired: Bool?
    var lensModel: String?
    var cameraType: String?

    var formattedShutter: String? {
        guard let t = exposureTimeSeconds, t > 0 else { return nil }
        if t >= 0.4 {
            return String(format: "%.1fs", t)
        }
        let denom = max(1, Int((1.0 / t).rounded()))
        return "1/\(denom)"
    }

    var formattedAperture: String? {
        guard let aperture, aperture > 0 else { return nil }
        return String(format: "ƒ/%.1f", aperture)
    }

    var formattedLens: String? {
        if let eq = focalLength35mm, eq > 0 {
            return "\(eq)mm"
        }
        if let fl = focalLengthMM, fl > 0 {
            return String(format: "%.0fmm", fl)
        }
        return nil
    }
}

struct FilmArchiveMetadata: Codable, Equatable, Sendable {
    var capturedFilmName: String?
    var currentFilmName: String?
    var paperTemplateName: String? = nil
}

struct LocationMetadata: Codable, Equatable, Sendable {
    var city: String?
    var latitude: Double?
    var longitude: Double?
    var altitudeMeters: Double?
    var horizontalAccuracy: Double?
    var verticalAccuracy: Double?
    var sampledAt: Date?
    var isCalculatedOnly: Bool = false
}

struct MomentMetadata: Codable, Equatable, Sendable {
    var schemaVersion: Int = 1
    var archiveNumber: Int?
    var capturedAt: Date
    var captureTimeSource: CaptureTimeSource
    var timeZoneIdentifier: String
    var location: LocationMetadata?
    var cameraOrientation: CameraOrientationMetadata?
    var weather: WeatherMetadata?
    var solarPosition: SolarMetadata?
    var lunarPhase: LunarMetadata?
    var cameraEXIF: CameraEXIFMetadata?
    var filmMetadata: FilmArchiveMetadata?

    var hasAnyArchiveContent: Bool {
        cameraOrientation != nil ||
        weather?.status == .available ||
        solarPosition != nil ||
        lunarPhase != nil ||
        cameraEXIF != nil ||
        location?.city != nil ||
        (location?.latitude != nil && location?.longitude != nil)
    }
}

enum MomentArchiveSettings {
    static let recordDirectionKey = "archiveRecordDirection"
    static let recordPerspectiveKey = "archiveRecordPerspective"
    static let recordLunarKey = "archiveRecordLunar"
    static let recordLightKey = "archiveRecordLight"
    static let recordWeatherKey = "archiveRecordWeather"
    static let recordCityKey = "archiveRecordCity"
    static let saveExactLocationKey = "archiveSaveExactLocation"

    static func boolValue(forKey key: String, defaultValue: Bool, defaults: UserDefaults = .standard) -> Bool {
        if defaults.object(forKey: key) == nil { return defaultValue }
        return defaults.bool(forKey: key)
    }

    static func recordDirection(_ defaults: UserDefaults = .standard) -> Bool {
        boolValue(forKey: recordDirectionKey, defaultValue: true, defaults: defaults)
    }

    static func recordPerspective(_ defaults: UserDefaults = .standard) -> Bool {
        boolValue(forKey: recordPerspectiveKey, defaultValue: true, defaults: defaults)
    }

    static func recordLunar(_ defaults: UserDefaults = .standard) -> Bool {
        boolValue(forKey: recordLunarKey, defaultValue: true, defaults: defaults)
    }

    static func recordLight(_ defaults: UserDefaults = .standard) -> Bool {
        boolValue(forKey: recordLightKey, defaultValue: false, defaults: defaults)
    }

    static func recordWeather(_ defaults: UserDefaults = .standard) -> Bool {
        boolValue(forKey: recordWeatherKey, defaultValue: false, defaults: defaults)
    }

    static func recordCity(_ defaults: UserDefaults = .standard) -> Bool {
        boolValue(forKey: recordCityKey, defaultValue: false, defaults: defaults)
    }

    static func saveExactLocation(_ defaults: UserDefaults = .standard) -> Bool {
        boolValue(forKey: saveExactLocationKey, defaultValue: false, defaults: defaults)
    }
}
