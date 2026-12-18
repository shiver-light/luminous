import CoreImage
import Foundation
import UIKit

enum DoubleExposureRenderer {
    static let defaultFirstEV: Double = -0.45
    static let defaultSecondEV: Double = -0.55

    static func render(
        firstData: Data,
        secondData: Data,
        profile: FilmProfile?,
        seed: UInt64,
        adjustments: ImageAdjustments? = nil,
        blendMode: DoubleExposureBlendMode = .screen,
        seasonalParams: ResolvedSeasonalRenderParameters? = nil,
        isFullResolution: Bool
    ) throws -> Data {
        guard let ciFirst = CIImage(data: firstData, options: [.applyOrientationProperty: true]),
              let ciSecond = CIImage(data: secondData, options: [.applyOrientationProperty: true]) else {
            throw FilmEngineError.invalidInput
        }

        let targetSize: CGSize
        if let template = profile?.paperTemplate {
            targetSize = CGSize(width: template.imageWidth, height: template.imageHeight)
        } else {
            targetSize = isFullResolution ? CGSize(width: 1500, height: 2000) : CGSize(width: 540, height: 720)
        }

        let alignedFirst = aspectFillCrop(ciFirst, to: targetSize)
        let alignedSecond = aspectFillCrop(ciSecond, to: targetSize)

        let exposedFirst = alignedFirst.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: defaultFirstEV])
        let exposedSecond = alignedSecond.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: defaultSecondEV])

        let blended: CIImage
        switch blendMode {
        case .screen:
            blended = exposedSecond.applyingFilter("CIScreenBlendMode", parameters: [
                kCIInputBackgroundImageKey: exposedFirst
            ]).cropped(to: CGRect(origin: .zero, size: targetSize))
        case .lighten:
            blended = exposedSecond.applyingFilter("CILightenBlendMode", parameters: [
                kCIInputBackgroundImageKey: exposedFirst
            ]).cropped(to: CGRect(origin: .zero, size: targetSize))
        case .exposureBlend:
            let weightedFirst = alignedFirst.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: -0.94])
            let weightedSecond = alignedSecond.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: -0.94])
            blended = weightedSecond.applyingFilter("CIAdditionCompositing", parameters: [
                kCIInputBackgroundImageKey: weightedFirst
            ]).cropped(to: CGRect(origin: .zero, size: targetSize))
        }

        // Smooth highlight shoulder protection (knee = 0.78)
        let protected = blended
            .applyingFilter("CIHighlightShadowAdjust", parameters: [
                "inputHighlightAmount": 0.78,
                "inputShadowAmount": 0.0
            ])
            .applyingFilter("CIColorClamp", parameters: [
                "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1)
            ])

        if let profile {
            let quality: FilmRenderQuality = isFullResolution
                ? .fullResolution(includePaper: true)
                : .preview(maxDimension: max(targetSize.width, targetSize.height), includePaper: true)
            if let cg = FilmEngine.shared.renderCGImage(
                protected,
                profile: profile,
                seed: seed,
                extraAdjustments: adjustments ?? ImageAdjustments(),
                quality: quality,
                seasonalParams: seasonalParams
            ),
            let jpeg = UIImage(cgImage: cg).jpegData(compressionQuality: 0.92) {
                return jpeg
            }
        }

        var outputImage = protected
        if let adj = adjustments, adj != ImageAdjustments() {
            if adj.film {
                outputImage = outputImage.applyingFilter("CIPhotoEffectTransfer")
            }
            outputImage = outputImage
                .applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: adj.exposure])
                .applyingFilter("CIColorControls", parameters: [
                    kCIInputContrastKey: adj.contrast,
                    kCIInputSaturationKey: adj.saturation
                ])
                .applyingFilter("CITemperatureAndTint", parameters: [
                    "inputNeutral": CIVector(x: 6500, y: 0),
                    "inputTargetNeutral": CIVector(x: 6500 + adj.warmth * 1000, y: 0)
                ])
                .applyingFilter("CISharpenLuminance", parameters: [kCIInputSharpnessKey: adj.sharpness])
                .applyingFilter("CIHighlightShadowAdjust", parameters: [
                    "inputHighlightAmount": adj.highlights,
                    "inputShadowAmount": adj.shadows
                ])
        }
        if adjustments?.autoPaperEnabled == true {
            let tpl = AutoPaperCatalog.template(id: adjustments?.autoPaperTemplateID)
            outputImage = PaperRenderer.compositeAutoPaper(image: outputImage, template: tpl, seed: seed)
        }

        let context = CIContext()
        guard let cg = context.createCGImage(outputImage, from: outputImage.extent),
              let jpeg = UIImage(cgImage: cg).jpegData(compressionQuality: 0.92) else {
            throw FilmEngineError.renderingFailed
        }
        return jpeg
    }

    private static func aspectFillCrop(_ image: CIImage, to targetSize: CGSize) -> CIImage {
        let normalized = image.transformed(by: CGAffineTransform(translationX: -image.extent.origin.x, y: -image.extent.origin.y))
        let srcW = max(normalized.extent.width, 1)
        let srcH = max(normalized.extent.height, 1)
        let scale = max(targetSize.width / srcW, targetSize.height / srcH)
        let scaled = normalized.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let cropX = (scaled.extent.width - targetSize.width) * 0.5
        let cropY = (scaled.extent.height - targetSize.height) * 0.5
        return scaled
            .cropped(to: CGRect(x: cropX, y: cropY, width: targetSize.width, height: targetSize.height))
            .transformed(by: CGAffineTransform(translationX: -cropX, y: -cropY))
    }
}
