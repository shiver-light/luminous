import CoreImage
import Foundation
import ImageIO
import UIKit

struct ImageAdjustments: Codable, Equatable, Sendable {
    var film = false
    var exposure = 0.0
    var contrast = 1.0
    var saturation = 1.0
    var warmth = 0.0
    var sharpness = 0.0
    var highlights = 1.0
    var shadows = 0.0
    var filmProfileID: String? = nil
    var filmProfileVersion: Int? = nil
    var paperProfileID: String? = nil
    var paperProfileVersion: Int? = nil
    var filmSeed: UInt64? = nil
    var developmentDurationSeconds: Int? = nil
    var renderedParametersSnapshot: FilmProfile? = nil
}

enum ImageProcessingError: Error { case invalidImage, renderingFailed }

actor ImageProcessingService {
    private let context = CIContext()

    func previewSource(from original: Data) throws -> Data {
        guard let source = CGImageSourceCreateWithData(original as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 1600,
                kCGImageSourceCreateThumbnailWithTransform: true
              ] as CFDictionary),
              let data = UIImage(cgImage: image).jpegData(compressionQuality: 0.9) else {
            throw ImageProcessingError.invalidImage
        }
        return data
    }

    func render(original: Data, adjustments: ImageAdjustments) throws -> Data {
        try Task.checkCancellation()
        if let profile = adjustments.renderedParametersSnapshot
            ?? adjustments.filmProfileID.flatMap({ FilmProfileCatalog.profile(id: $0) }) {
            let rendered = try FilmEngine.shared.render(
                data: original,
                profile: profile,
                seed: adjustments.filmSeed ?? 1,
                extraAdjustments: adjustments,
                quality: .fullResolution(includePaper: true)
            )
            try Task.checkCancellation()
            return rendered
        }
        guard var image = CIImage(data: original) else { throw ImageProcessingError.invalidImage }
        if adjustments.film {
            image = image.applyingFilter("CIPhotoEffectTransfer")
        }
        image = image.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: adjustments.exposure])
        image = image.applyingFilter("CIColorControls", parameters: [
            kCIInputContrastKey: adjustments.contrast,
            kCIInputSaturationKey: adjustments.saturation
        ])
        image = image.applyingFilter("CITemperatureAndTint", parameters: [
            "inputNeutral": CIVector(x: 6500, y: 0),
            "inputTargetNeutral": CIVector(x: 6500 + adjustments.warmth * 1000, y: 0)
        ])
        image = image.applyingFilter("CISharpenLuminance", parameters: [kCIInputSharpnessKey: adjustments.sharpness])
        image = image.applyingFilter("CIHighlightShadowAdjust", parameters: [
            "inputHighlightAmount": adjustments.highlights,
            "inputShadowAmount": adjustments.shadows
        ])
        try Task.checkCancellation()
        guard let rendered = context.createCGImage(image, from: image.extent),
              let data = UIImage(cgImage: rendered).jpegData(compressionQuality: 0.9) else {
            throw ImageProcessingError.renderingFailed
        }
        return data
    }
}
