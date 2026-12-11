import AVFoundation
import CoreGraphics
import Foundation

enum CameraFlashMode: String, CaseIterable, Sendable {
    case auto, on, off

    var avMode: AVCaptureDevice.FlashMode {
        switch self {
        case .auto: .auto
        case .on: .on
        case .off: .off
        }
    }

    var title: String {
        switch self {
        case .auto: "自动"
        case .on: "开启"
        case .off: "关闭"
        }
    }

    var symbol: String {
        switch self {
        case .auto: "bolt.badge.automatic"
        case .on: "bolt"
        case .off: "bolt.slash"
        }
    }

    init(avMode: AVCaptureDevice.FlashMode) {
        switch avMode {
        case .auto: self = .auto
        case .on: self = .on
        case .off: self = .off
        @unknown default: self = .off
        }
    }
}

enum CameraTimerOption: Int, CaseIterable, Sendable {
    case off = 0
    case three = 3
    case ten = 10

    var title: String {
        switch self {
        case .off: "OFF"
        case .three: "3s"
        case .ten: "10s"
        }
    }

    var accessibilityName: String {
        switch self {
        case .off: "关闭定时"
        case .three: "3 秒定时"
        case .ten: "10 秒定时"
        }
    }
}

enum CameraFilmPreset: String, CaseIterable, Identifiable, Sendable {
    case original
    case polaroidSX70
    case polaroid600
    case polaroidSpectra
    case polaroidType669
    case warmFilm
    case coolFilm
    case monochrome
    case muted
    case vintage
    case highContrast

    private static let defaultsKey = "selectedFilmStockPreset"

    static func loadSaved(defaults: UserDefaults = .standard) -> CameraFilmPreset {
        guard let raw = defaults.string(forKey: defaultsKey) else { return .polaroid600 }
        if raw == "classic600" { return .polaroid600 }
        return CameraFilmPreset(rawValue: raw) ?? .polaroid600
    }

    static func save(_ preset: CameraFilmPreset, defaults: UserDefaults = .standard) {
        defaults.set(preset.rawValue, forKey: defaultsKey)
    }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .polaroidSX70: "SX-70"
        case .polaroid600: "600"
        case .polaroidSpectra: "Spectra"
        case .polaroidType669: "Type 669"
        case .original: "原色"
        case .warmFilm: "暖调胶片"
        case .coolFilm: "冷调胶片"
        case .monochrome: "黑白"
        case .muted: "低饱和"
        case .vintage: "复古"
        case .highContrast: "高反差"
        }
    }

    var subtitle: String {
        switch self {
        case .polaroidSX70: "Soft & Timeless"
        case .polaroid600: "Warm & Classic"
        case .polaroidSpectra: "Wide & Cinematic"
        case .polaroidType669: "Soft & Organic"
        case .original: "Natural"
        case .warmFilm: "Warm"
        case .coolFilm: "Cool"
        case .monochrome: "B&W"
        case .muted: "Muted"
        case .vintage: "Vintage"
        case .highContrast: "Contrast"
        }
    }

    var stockBadgeText: String {
        if let profile = filmProfile {
            return profile.stockBadgeText
        }
        return title
    }

    var filmProfile: FilmProfile? {
        switch self {
        case .polaroidSX70: FilmProfileCatalog.sx70
        case .polaroid600: FilmProfileCatalog.polaroid600
        case .polaroidSpectra: FilmProfileCatalog.spectra
        case .polaroidType669: FilmProfileCatalog.type669
        default: nil
        }
    }

    var adjustments: ImageAdjustments {
        switch self {
        case .polaroidSX70, .polaroid600, .polaroidSpectra, .polaroidType669:
            let profile = filmProfile!
            return ImageAdjustments(
                filmProfileID: profile.id,
                filmProfileVersion: profile.version,
                paperProfileID: profile.paperTemplate?.id,
                paperProfileVersion: profile.version,
                filmSeed: nil,
                developmentDurationSeconds: profile.paperTemplate?.simulatedDevelopmentSeconds,
                renderedParametersSnapshot: profile
            )
        case .original:
            return ImageAdjustments()
        case .warmFilm:
            return ImageAdjustments(film: true, exposure: 0.05, contrast: 1.05, saturation: 1.08, warmth: 0.35, highlights: 0.92, shadows: 0.06)
        case .coolFilm:
            return ImageAdjustments(film: true, exposure: 0.0, contrast: 1.06, saturation: 0.92, warmth: -0.35, highlights: 0.95, shadows: 0.04)
        case .monochrome:
            return ImageAdjustments(film: false, exposure: 0.0, contrast: 1.18, saturation: 0.0, warmth: 0.0, sharpness: 0.15, highlights: 0.95, shadows: 0.05)
        case .muted:
            return ImageAdjustments(film: false, exposure: 0.04, contrast: 0.94, saturation: 0.72, warmth: 0.05, highlights: 0.9, shadows: 0.1)
        case .vintage:
            return ImageAdjustments(film: true, exposure: -0.05, contrast: 0.96, saturation: 0.85, warmth: 0.25, highlights: 0.85, shadows: 0.12)
        case .highContrast:
            return ImageAdjustments(film: false, exposure: 0.0, contrast: 1.28, saturation: 1.05, warmth: 0.0, sharpness: 0.2, highlights: 1.0, shadows: -0.1)
        }
    }
}

struct CameraZoomPreset: Equatable, Hashable, Sendable {
    let displayFactor: CGFloat
    let isOptical: Bool

    var unselectedLabel: String {
        if displayFactor < 1 {
            return String(format: ".%d", Int((displayFactor * 10).rounded()))
        }
        if abs(displayFactor.rounded() - displayFactor) < 0.05 {
            return "\(Int(displayFactor.rounded()))"
        }
        return String(format: "%.1f", Double(displayFactor))
    }

    var selectedLabel: String {
        if displayFactor < 1 {
            return String(format: "%.1f×", Double(displayFactor))
        }
        if abs(displayFactor.rounded() - displayFactor) < 0.05 {
            return "\(Int(displayFactor.rounded()))×"
        }
        return String(format: "%.1f×", Double(displayFactor))
    }
}

struct CameraCapabilities: Equatable, Sendable {
    let position: AVCaptureDevice.Position
    let minDisplayZoom: CGFloat
    let maxDisplayZoom: CGFloat
    let displayScaleDivisor: CGFloat
    let zoomPresets: [CameraZoomPreset]
    let supportedFlashModes: [CameraFlashMode]
    let minEV: Float
    let maxEV: Float
    let minISO: Float
    let maxISO: Float
    let minExposureSeconds: Double
    let maxExposureSeconds: Double
    let supportsManualFocus: Bool
    let supportsManualWhiteBalance: Bool
    let supportsManualExposure: Bool
    let supportsFrontCamera: Bool

    static func fallback(position: AVCaptureDevice.Position = .back, supportsFrontCamera: Bool = true) -> CameraCapabilities {
        CameraCapabilities(
            position: position,
            minDisplayZoom: 1.0,
            maxDisplayZoom: 1.0,
            displayScaleDivisor: 1.0,
            zoomPresets: [CameraZoomPreset(displayFactor: 1.0, isOptical: true)],
            supportedFlashModes: [.off],
            minEV: -2.0,
            maxEV: 2.0,
            minISO: 50,
            maxISO: 800,
            minExposureSeconds: 1.0 / 1000.0,
            maxExposureSeconds: 1.0 / 4.0,
            supportsManualFocus: false,
            supportsManualWhiteBalance: true,
            supportsManualExposure: true,
            supportsFrontCamera: supportsFrontCamera
        )
    }

    func clampedDisplayZoom(_ display: CGFloat) -> CGFloat {
        min(max(display, minDisplayZoom), maxDisplayZoom)
    }

    func videoZoomFactor(forDisplay display: CGFloat) -> CGFloat {
        let clamped = clampedDisplayZoom(display)
        return max(1.0, clamped * displayScaleDivisor)
    }

    func displayZoomFactor(forVideo videoZoom: CGFloat) -> CGFloat {
        clampedDisplayZoom(videoZoom / max(displayScaleDivisor, 0.1))
    }

    var supportedAdvancedTools: [CameraAdvancedTool] {
        CameraAdvancedTool.allCases.filter { tool in
            switch tool {
            case .manualFocus: return supportsManualFocus
            case .whiteBalance: return supportsManualWhiteBalance
            case .iso, .shutterSpeed: return supportsManualExposure
            case .level, .timer: return true
            }
        }
    }
}

enum CameraParameterPanel: Equatable, Sendable {
    case zoom
    case ev
    case film
    case advanced
}

enum CameraAdvancedTool: String, CaseIterable, Identifiable, Sendable {
    case whiteBalance
    case iso
    case shutterSpeed
    case manualFocus
    case level
    case timer

    var id: String { rawValue }

    var englishLabel: String {
        switch self {
        case .whiteBalance: "WB"
        case .iso: "ISO"
        case .shutterSpeed: "SHUTTER"
        case .manualFocus: "MF"
        case .level: "LEVEL"
        case .timer: "TIMER"
        }
    }
}

struct CameraControlState: Equatable, Sendable {
    var flashMode: CameraFlashMode = .auto
    var gridEnabled = false
    var levelEnabled = false
    var zoomDisplayFactor: CGFloat = 1.0
    var evBias: Float = 0.0
    var aeAfLocked = false
    var filmPreset: CameraFilmPreset = CameraFilmPreset.loadSaved()

    var isAutoWhiteBalance = true
    var whiteBalanceKelvin: Float = 5500

    var isAutoExposure = true
    var iso: Float = 100
    var exposureDurationSeconds: Double = 1.0 / 125.0

    var isAutoFocus = true
    var lensPosition: Float = 0.5

    var timerOption: CameraTimerOption = .off
    var cameraPosition: AVCaptureDevice.Position = .back

    var activePanel: CameraParameterPanel?
    var activeAdvancedTool: CameraAdvancedTool = .whiteBalance

    mutating func resetForCameraSwitch(capabilities: CameraCapabilities) {
        cameraPosition = capabilities.position
        zoomDisplayFactor = capabilities.clampedDisplayZoom(1.0)
        evBias = min(max(0.0, capabilities.minEV), capabilities.maxEV)
        aeAfLocked = false
        isAutoWhiteBalance = true
        isAutoExposure = true
        isAutoFocus = true
        if !capabilities.supportedFlashModes.contains(flashMode) {
            flashMode = capabilities.supportedFlashModes.first ?? .off
        }
        if activePanel == .zoom, capabilities.maxDisplayZoom <= capabilities.minDisplayZoom {
            activePanel = nil
        }
        if !capabilities.supportedAdvancedTools.contains(activeAdvancedTool) {
            activeAdvancedTool = capabilities.supportedAdvancedTools.first ?? .level
        }
    }
}
