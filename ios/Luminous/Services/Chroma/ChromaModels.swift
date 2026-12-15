import Foundation
import SwiftUI

enum ChromaAnalysisStatus: String, Codable, Sendable {
    case pending
    case processing
    case completed
    case failed
}

struct ChromaSignature: Codable, Equatable, Hashable, Sendable {
    var schemaVersion: Int = 1
    var algorithmVersion: Int = 1
    var paletteVersion: Int = 1
    var sourceImageID: String? = nil
    var sourceFingerprint: String? = nil
    var sourceRenderVersion: Int = 1
    var representativeHex: String
    var red: Int
    var green: Int
    var blue: Int
    var colorNameID: String
    var colorNameZh: String
    var colorNameEn: String
    var referenceHex: String
    var matchDistance: Double
    var analyzedAt: Date
    var analysisStatus: ChromaAnalysisStatus = .completed

    var swiftUIColor: Color {
        Color(
            red: Double(red) / 255.0,
            green: Double(green) / 255.0,
            blue: Double(blue) / 255.0
        )
    }

    /// Returns true if dark text (#181A1B) has better contrast than light text (#FAF9F6).
    var prefersDarkForeground: Bool {
        let r = ChromaOKLab.srgbToLinear(Double(red) / 255.0)
        let g = ChromaOKLab.srgbToLinear(Double(green) / 255.0)
        let b = ChromaOKLab.srgbToLinear(Double(blue) / 255.0)
        let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
        let contrastWithDark = (luminance + 0.05) / 0.055
        let contrastWithLight = 1.05 / (luminance + 0.05)
        return contrastWithDark >= contrastWithLight
    }
}

struct ChromaPaletteColor: Codable, Equatable, Hashable, Identifiable, Sendable {
    let id: String
    let hex: String
    let nameZh: String
    let nameEn: String
    let family: String
    let paletteVersion: Int
}

struct ChromaScoringWeights: Codable, Equatable, Sendable {
    let area: Double
    let chroma: Double
    let saliency: Double
    let lightness: Double
}

struct ChromaAnalysisConfig: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let algorithmVersion: Int
    let paletteVersion: Int
    let maxAnalysisDimension: Int
    let initialClusterCount: Int
    let maximumIterations: Int
    let convergenceThreshold: Double
    let mergeDistance: Double
    let minimumClusterRatio: Double
    let scoringWeights: ChromaScoringWeights
    let chromaReference: Double
    let lowChromaImageThreshold: Double
    let neutralMatchChromaThreshold: Double
    let aggregationClusterCount: Int
    let dissolveAnimationMs: Int

    static let `default` = ChromaAnalysisConfig(
        schemaVersion: 1,
        algorithmVersion: 1,
        paletteVersion: 1,
        maxAnalysisDimension: 256,
        initialClusterCount: 8,
        maximumIterations: 16,
        convergenceThreshold: 0.001,
        mergeDistance: 0.035,
        minimumClusterRatio: 0.008,
        scoringWeights: ChromaScoringWeights(area: 0.45, chroma: 0.25, saliency: 0.20, lightness: 0.10),
        chromaReference: 0.18,
        lowChromaImageThreshold: 0.028,
        neutralMatchChromaThreshold: 0.018,
        aggregationClusterCount: 4,
        dissolveAnimationMs: 350
    )

    static func load(bundle: Bundle = .main) -> ChromaAnalysisConfig {
        guard let url = bundle.url(forResource: "chroma_analysis", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(ChromaAnalysisConfig.self, from: data) else {
            return .default
        }
        return decoded
    }
}

struct ChromaOKLab: Equatable, Sendable {
    let l: Double
    let a: Double
    let b: Double

    var chroma: Double {
        sqrt(a * a + b * b)
    }

    func distance(to other: ChromaOKLab) -> Double {
        let dl = l - other.l
        let da = a - other.a
        let db = b - other.b
        return sqrt(dl * dl + da * da + db * db)
    }

    static func srgbToLinear(_ c: Double) -> Double {
        let clamped = min(max(c, 0.0), 1.0)
        return clamped <= 0.04045 ? (clamped / 12.92) : pow((clamped + 0.055) / 1.055, 2.4)
    }

    static func fromSRGB(r: Double, g: Double, b: Double) -> ChromaOKLab {
        let rl = srgbToLinear(r)
        let gl = srgbToLinear(g)
        let bl = srgbToLinear(b)

        let l = 0.4122214708 * rl + 0.5363325363 * gl + 0.0514459929 * bl
        let m = 0.2119034982 * rl + 0.6806995451 * gl + 0.1073969566 * bl
        let s = 0.0883024619 * rl + 0.2817188376 * gl + 0.6299787005 * bl

        let l_ = cbrt(max(l, 0.0))
        let m_ = cbrt(max(m, 0.0))
        let s_ = cbrt(max(s, 0.0))

        return ChromaOKLab(
            l: 0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_,
            a: 1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_,
            b: 0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_
        )
    }

    static func fromHex(_ hex: String) -> ChromaOKLab? {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let val = UInt32(cleaned, radix: 16) else { return nil }
        let r = Double((val >> 16) & 0xFF) / 255.0
        let g = Double((val >> 8) & 0xFF) / 255.0
        let b = Double(val & 0xFF) / 255.0
        return fromSRGB(r: r, g: g, b: b)
    }
}

struct ChromaCandidateDebug: Identifiable, Sendable {
    let id = UUID()
    let hex: String
    let red: Int
    let green: Int
    let blue: Int
    let pixelRatio: Double
    let areaScore: Double
    let chromaScore: Double
    let saliencyScore: Double
    let lightnessScore: Double
    let totalScore: Double
}

struct ChromaAnalysisDebugResult: Sendable {
    let signature: ChromaSignature
    let initialClusterCount: Int
    let mergedCandidates: [ChromaCandidateDebug]
    let sampleCount: Int
    let durationMs: Double
}
