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
    var developmentSnapshot: DevelopmentSnapshot? = nil
    var paperMode: String? = nil
    var autoPaperEnabled: Bool? = nil
    var autoPaperTemplateID: String? = nil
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

    /// Renders a borderless, orientation-normalized calendar thumbnail preserving film color & grain without paper margins.
    func renderCalendarThumbnail(
        original: Data,
        adjustments: ImageAdjustments,
        maxPixelSize: CGFloat = 240
    ) throws -> Data {
        try Task.checkCancellation()
        if let profile = adjustments.renderedParametersSnapshot
            ?? adjustments.filmProfileID.flatMap({ FilmProfileCatalog.profile(id: $0) }) {
            let rendered = try FilmEngine.shared.render(
                data: original,
                profile: profile,
                seed: adjustments.filmSeed ?? 1,
                extraAdjustments: adjustments,
                quality: .preview(maxDimension: maxPixelSize, includePaper: false),
                seasonalParams: adjustments.developmentSnapshot?.resolvedRenderParameters
            )
            try Task.checkCancellation()
            return rendered
        }
        guard let oriented = CIImage(data: original, options: [.applyOrientationProperty: true]) else {
            throw ImageProcessingError.invalidImage
        }
        let maxSide = max(oriented.extent.width, oriented.extent.height, 1)
        let scale = min(1.0, maxPixelSize / maxSide)
        var image = scale < 0.99
            ? oriented.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            : oriented
        if adjustments != ImageAdjustments() {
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
        }
        try Task.checkCancellation()
        guard let rendered = context.createCGImage(image, from: image.extent),
              let data = UIImage(cgImage: rendered).jpegData(compressionQuality: 0.88) else {
            throw ImageProcessingError.renderingFailed
        }
        return data
    }

    /// Extracts the active imaging area from a pre-composited paper image using the template's exact geometry.
    static func extractImagingArea(from renderedPaperData: Data, template: PaperTemplate) -> Data? {
        guard let image = UIImage(data: renderedPaperData), let cg = image.cgImage else { return nil }
        let scaleX = CGFloat(cg.width) / CGFloat(max(template.outputWidth, 1))
        let scaleY = CGFloat(cg.height) / CGFloat(max(template.outputHeight, 1))
        let rect = CGRect(
            x: (CGFloat(template.leftInset) * scaleX).rounded(),
            y: (CGFloat(template.topInset) * scaleY).rounded(),
            width: (CGFloat(template.imageWidth) * scaleX).rounded(),
            height: (CGFloat(template.imageHeight) * scaleY).rounded()
        ).intersection(CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        guard !rect.isNull, rect.width > 4, rect.height > 4,
              let cropped = cg.cropping(to: rect) else {
            return nil
        }
        return UIImage(cgImage: cropped).jpegData(compressionQuality: 0.88)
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
                quality: .fullResolution(includePaper: true),
                seasonalParams: adjustments.developmentSnapshot?.resolvedRenderParameters
            )
            try Task.checkCancellation()
            return rendered
        }
        guard var image = CIImage(data: original, options: [.applyOrientationProperty: true]) else { throw ImageProcessingError.invalidImage }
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
        if adjustments.autoPaperEnabled == true {
            let tpl = AutoPaperCatalog.template(id: adjustments.autoPaperTemplateID)
            image = PaperRenderer.compositeAutoPaper(image: image, template: tpl, seed: adjustments.filmSeed ?? 1)
        }
        try Task.checkCancellation()
        guard let rendered = context.createCGImage(image, from: image.extent),
              let data = UIImage(cgImage: rendered).jpegData(compressionQuality: 0.9) else {
            throw ImageProcessingError.renderingFailed
        }
        return data
    }
}
