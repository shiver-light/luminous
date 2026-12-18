import CoreImage
import Foundation
import UIKit

enum HalfFrameRenderer {
    static func render(
        firstData: Data,
        secondData: Data?,
        profile: FilmProfile?,
        secondProfile: FilmProfile? = nil,
        firstSeed: UInt64,
        secondSeed: UInt64,
        firstAdjustments: ImageAdjustments? = nil,
        secondAdjustments: ImageAdjustments? = nil,
        firstSeasonalParams: ResolvedSeasonalRenderParameters? = nil,
        secondSeasonalParams: ResolvedSeasonalRenderParameters? = nil,
        firstDateLabel: String,
        secondDateLabel: String?,
        isFullResolution: Bool
    ) throws -> Data {
        let resolvedSecondProfile = secondProfile ?? profile
        let frameWidth: CGFloat = isFullResolution ? 1500 : 540
        let frameHeight: CGFloat = (frameWidth * 4.0 / 3.0).rounded()
        let gap: CGFloat = (frameWidth * 0.008).rounded()
        let sidePad: CGFloat = (frameWidth * 0.016).rounded()
        let topPad: CGFloat = (frameWidth * 0.036).rounded()
        let bottomPad: CGFloat = (frameWidth * 0.072).rounded()

        let totalW = sidePad * 2 + frameWidth * 2 + gap
        let totalH = topPad + frameHeight + bottomPad

        let firstImg = try renderSingleHalf(
            data: firstData,
            targetSize: CGSize(width: frameWidth, height: frameHeight),
            profile: profile,
            adjustments: firstAdjustments,
            seed: firstSeed,
            seasonalParams: firstSeasonalParams,
            isFullResolution: isFullResolution
        )
        let secondImg: UIImage? = try secondData.map {
            try renderSingleHalf(
                data: $0,
                targetSize: CGSize(width: frameWidth, height: frameHeight),
                profile: resolvedSecondProfile,
                adjustments: secondAdjustments,
                seed: secondSeed,
                seasonalParams: secondSeasonalParams,
                isFullResolution: isFullResolution
            )
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: totalW, height: totalH), format: format)
        let composed = renderer.image { ctx in
            let cg = ctx.cgContext
            // Classic Half Frame dark film frame (#171816)
            UIColor(red: 0x17 / 255.0, green: 0x18 / 255.0, blue: 0x16 / 255.0, alpha: 1.0).setFill()
            cg.fill(CGRect(x: 0, y: 0, width: totalW, height: totalH))

            let leftRect = CGRect(x: sidePad, y: topPad, width: frameWidth, height: frameHeight)
            let rightRect = CGRect(x: sidePad + frameWidth + gap, y: topPad, width: frameWidth, height: frameHeight)

            drawAspectFill(image: firstImg, in: leftRect, context: cg)

            if let secondImg {
                drawAspectFill(image: secondImg, in: rightRect, context: cg)
            } else {
                // Unexposed right half negative
                UIColor(red: 0x1E / 255.0, green: 0x20 / 255.0, blue: 0x1D / 255.0, alpha: 1.0).setFill()
                cg.fill(rightRect)
                let numAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.monospacedDigitSystemFont(ofSize: frameWidth * 0.055, weight: .light),
                    .foregroundColor: UIColor(red: 0xB8 / 255.0, green: 0xA8 / 255.0, blue: 0x90 / 255.0, alpha: 0.45),
                ]
                let subAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: frameWidth * 0.020, weight: .medium),
                    .kern: 1.5,
                    .foregroundColor: UIColor(red: 0xB8 / 255.0, green: 0xA8 / 255.0, blue: 0x90 / 255.0, alpha: 0.38),
                ]
                let numStr = NSAttributedString(string: "02", attributes: numAttrs)
                let subStr = NSAttributedString(string: "NEXT FRAME", attributes: subAttrs)
                let nSize = numStr.size()
                let sSize = subStr.size()
                numStr.draw(at: CGPoint(x: rightRect.midX - nSize.width * 0.5, y: rightRect.midY - nSize.height * 0.7))
                subStr.draw(at: CGPoint(x: rightRect.midX - sSize.width * 0.5, y: rightRect.midY + nSize.height * 0.35))
            }

            // Film edge markings & dates
            let labelColor = UIColor(red: 0xB8 / 255.0, green: 0xA8 / 255.0, blue: 0x90 / 255.0, alpha: 0.78)
            let markFont = UIFont.monospacedDigitSystemFont(ofSize: max(11, frameWidth * 0.022), weight: .regular)
            let markAttrs: [NSAttributedString.Key: Any] = [
                .font: markFont,
                .kern: 1.2,
                .foregroundColor: labelColor,
            ]
            let topY = max(4, (topPad - markFont.lineHeight) * 0.5)
            NSAttributedString(string: "01A", attributes: markAttrs).draw(at: CGPoint(x: leftRect.minX, y: topY))
            NSAttributedString(string: "01B", attributes: markAttrs).draw(at: CGPoint(x: rightRect.minX, y: topY))

            let bottomY = topPad + frameHeight + max(6, (bottomPad - markFont.lineHeight) * 0.45)
            NSAttributedString(string: firstDateLabel, attributes: markAttrs).draw(at: CGPoint(x: leftRect.minX, y: bottomY))
            if let secondDateLabel {
                let sAttr = NSAttributedString(string: secondDateLabel, attributes: markAttrs)
                sAttr.draw(at: CGPoint(x: rightRect.maxX - sAttr.size().width, y: bottomY))
            }
        }

        guard let outData = composed.jpegData(compressionQuality: 0.92) else {
            throw FilmEngineError.renderingFailed
        }
        return outData
    }

    private static func renderSingleHalf(
        data: Data,
        targetSize: CGSize,
        profile: FilmProfile?,
        adjustments: ImageAdjustments?,
        seed: UInt64,
        seasonalParams: ResolvedSeasonalRenderParameters?,
        isFullResolution: Bool
    ) throws -> UIImage {
        guard var oriented = CIImage(data: data, options: [.applyOrientationProperty: true]) else {
            throw FilmEngineError.invalidInput
        }
        if let profile {
            // Strip paperTemplate so we apply film color/grain/seasonal development WITHOUT Polaroid white frame
            var borderlessProfile = profile
            borderlessProfile.paperTemplate = nil
            let quality: FilmRenderQuality = isFullResolution
                ? .fullResolution(includePaper: false)
                : .preview(maxDimension: max(targetSize.width, targetSize.height), includePaper: false)
            if let cg = FilmEngine.shared.renderCGImage(
                oriented,
                profile: borderlessProfile,
                seed: seed,
                extraAdjustments: adjustments ?? ImageAdjustments(),
                quality: quality,
                seasonalParams: seasonalParams
            ) {
                return UIImage(cgImage: cg)
            }
        } else if let adj = adjustments, adj != ImageAdjustments() {
            if adj.film {
                oriented = oriented.applyingFilter("CIPhotoEffectTransfer")
            }
            oriented = oriented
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
            let ciContext = CIContext()
            if let cg = ciContext.createCGImage(oriented, from: oriented.extent) {
                return UIImage(cgImage: cg)
            }
        }
        guard let fallback = UIImage(data: data) else { throw FilmEngineError.invalidInput }
        return fallback
    }

    private static func drawAspectFill(image: UIImage, in rect: CGRect, context: CGContext) {
        let iw = image.size.width
        let ih = image.size.height
        guard iw > 0 && ih > 0 else { return }
        let scale = max(rect.width / iw, rect.height / ih)
        let dw = iw * scale
        let dh = ih * scale
        let drawRect = CGRect(
            x: rect.midX - dw * 0.5,
            y: rect.midY - dh * 0.5,
            width: dw,
            height: dh
        )
        context.saveGState()
        context.clip(to: rect)
        image.draw(in: drawRect)
        context.restoreGState()
    }
}
