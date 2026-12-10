import CoreGraphics
import Foundation

struct FilmCurvePoint: Codable, Equatable, Sendable {
    let x: Double
    let y: Double
}

struct PaperTemplate: Codable, Equatable, Sendable {
    let id: String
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
}

struct FilmProfile: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let name: String
    let subtitle: String
    var saturation: Double
    var contrast: Double
    var warmthOffsetKelvin: Double
    var softnessRadius: Double
    var referenceWidth: Double
    var grainAmount: Double
    var vignetteAmount: Double
    var halationEnabled: Bool
    var bloomAmount: Double
    var lightLeakEnabled: Bool
    var agingEnabled: Bool
    var toneCurvePoints: [FilmCurvePoint]
    var lutFileName: String?
    var paperTemplate: PaperTemplate?
}

enum FilmProfileCatalog {
    static let classic600Paper = PaperTemplate(
        id: "classic-600-paper",
        outputWidth: 1760,
        outputHeight: 2140,
        imageWidth: 1540,
        imageHeight: 1580,
        leftInset: 110,
        topInset: 110,
        bottomInset: 450,
        paperHex: "#F6F3EB",
        embossOpacity: 0.14,
        emulsionTextureOpacity: 0.025
    )

    static let classic600 = FilmProfile(
        id: "classic-600",
        name: "Classic 600",
        subtitle: "即时成像彩色相纸",
        saturation: 0.84,
        contrast: 1.06,
        warmthOffsetKelvin: 350,
        softnessRadius: 0.65,
        referenceWidth: 1540,
        grainAmount: 0.035,
        vignetteAmount: 0.18,
        halationEnabled: false,
        bloomAmount: 0.12,
        lightLeakEnabled: false,
        agingEnabled: false,
        toneCurvePoints: [
            FilmCurvePoint(x: 0.00, y: 0.06),
            FilmCurvePoint(x: 0.25, y: 0.22),
            FilmCurvePoint(x: 0.50, y: 0.52),
            FilmCurvePoint(x: 0.75, y: 0.79),
            FilmCurvePoint(x: 1.00, y: 0.94)
        ],
        lutFileName: nil,
        paperTemplate: classic600Paper
    )

    static let allProfiles: [FilmProfile] = [classic600]

    static func profile(id: String) -> FilmProfile? {
        allProfiles.first { $0.id == id }
    }
}
