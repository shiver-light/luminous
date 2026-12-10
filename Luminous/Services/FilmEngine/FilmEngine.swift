import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import Metal
import UIKit

enum FilmRenderQuality: Sendable {
    case preview(maxDimension: CGFloat, includePaper: Bool)
    case fullResolution(includePaper: Bool)
}

enum FilmEngineError: Error {
    case invalidInput
    case renderingFailed
}

private struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) {
        self.state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

final class FilmEngine: @unchecked Sendable {
    static let shared = FilmEngine()

    private let context: CIContext
    private let srgbColorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    init() {
        let workingSpace = CGColorSpace(name: CGColorSpace.extendedSRGB) ?? CGColorSpaceCreateDeviceRGB()
        let options: [CIContextOption: Any] = [
            .workingColorSpace: workingSpace,
            .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB) ?? workingSpace,
            .useSoftwareRenderer: false
        ]
        if let device = MTLCreateSystemDefaultDevice() {
            context = CIContext(mtlDevice: device, options: options)
        } else {
            context = CIContext(options: options)
        }
    }

    func render(
        data: Data,
        profile: FilmProfile,
        seed: UInt64,
        extraAdjustments: ImageAdjustments = ImageAdjustments(),
        quality: FilmRenderQuality = .fullResolution(includePaper: true)
    ) throws -> Data {
        guard let oriented = CIImage(data: data, options: [.applyOrientationProperty: true]) else {
            throw FilmEngineError.invalidInput
        }
        let output = try renderCIImage(
            oriented,
            profile: profile,
            seed: seed,
            extraAdjustments: extraAdjustments,
            quality: quality
        )
        guard let cgImage = context.createCGImage(output, from: output.extent, format: .RGBA8, colorSpace: srgbColorSpace),
              let jpeg = UIImage(cgImage: cgImage).jpegData(compressionQuality: 0.92) else {
            throw FilmEngineError.renderingFailed
        }
        return jpeg
    }

    func renderCGImage(
        _ input: CIImage,
        profile: FilmProfile,
        seed: UInt64,
        extraAdjustments: ImageAdjustments = ImageAdjustments(),
        quality: FilmRenderQuality
    ) -> CGImage? {
        guard let output = try? renderCIImage(
            input,
            profile: profile,
            seed: seed,
            extraAdjustments: extraAdjustments,
            quality: quality
        ) else {
            return nil
        }
        return context.createCGImage(output, from: output.extent, format: .RGBA8, colorSpace: srgbColorSpace)
    }

    func renderCIImage(
        _ input: CIImage,
        profile: FilmProfile,
        seed: UInt64,
        extraAdjustments: ImageAdjustments = ImageAdjustments(),
        quality: FilmRenderQuality
    ) throws -> CIImage {
        // Stage 1: Normalize origin & clamp HDR highlights safely into [0, 1]
        var image = input.transformed(by: CGAffineTransform(translationX: -input.extent.origin.x, y: -input.extent.origin.y))
        image = image.applyingFilter("CIColorClamp", parameters: [
            "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1)
        ])

        let includePaper: Bool
        let targetImageSize: CGSize

        switch quality {
        case .preview(let maxDimension, let paper):
            includePaper = paper
            if let template = profile.paperTemplate {
                let aspect = template.imageAspectRatio
                if aspect >= 1 {
                    targetImageSize = CGSize(width: maxDimension, height: (maxDimension / aspect).rounded())
                } else {
                    targetImageSize = CGSize(width: (maxDimension * aspect).rounded(), height: maxDimension)
                }
            } else {
                let scale = min(1.0, maxDimension / max(image.extent.width, image.extent.height, 1))
                targetImageSize = CGSize(width: (image.extent.width * scale).rounded(), height: (image.extent.height * scale).rounded())
            }
        case .fullResolution(let paper):
            includePaper = paper
            if let template = profile.paperTemplate {
                targetImageSize = CGSize(width: template.imageWidth, height: template.imageHeight)
            } else {
                targetImageSize = image.extent.size
            }
        }

        // Stage 2: Aspect-fill crop to imaging area
        image = aspectFillCrop(image, to: targetImageSize)

        // Stage 3: Lens soft focus & subtle vignette
        let softness = profile.softnessRadius * (targetImageSize.width / max(profile.referenceWidth, 1))
        if softness > 0.05 {
            let blurred = image.clampedToExtent()
                .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: softness])
                .cropped(to: image.extent)
            image = blurred.applyingFilter("CIBlendWithAlphaMask", parameters: [
                kCIInputBackgroundImageKey: image,
                kCIInputMaskImageKey: CIImage(color: CIColor(red: 0.45, green: 0.45, blue: 0.45, alpha: 0.45)).cropped(to: image.extent)
            ])
        }

        if profile.vignetteAmount > 0 {
            image = image.applyingFilter("CIVignette", parameters: [
                kCIInputIntensityKey: profile.vignetteAmount,
                kCIInputRadiusKey: 1.6
            ])
        }

        // Stage 4: Subtle highlight diffusion (bloom)
        if profile.bloomAmount > 0 {
            let bloomRadius = max(2.0, 10.0 * (targetImageSize.width / max(profile.referenceWidth, 1)))
            image = image.applyingFilter("CIBloom", parameters: [
                kCIInputRadiusKey: bloomRadius,
                kCIInputIntensityKey: profile.bloomAmount
            ]).cropped(to: image.extent)
        }

        // Stage 5: RGB tone curve + optional .cube 3D LUT
        if profile.toneCurvePoints.count == 5 {
            let p = profile.toneCurvePoints
            image = image.applyingFilter("CIToneCurve", parameters: [
                "inputPoint0": CIVector(x: p[0].x, y: p[0].y),
                "inputPoint1": CIVector(x: p[1].x, y: p[1].y),
                "inputPoint2": CIVector(x: p[2].x, y: p[2].y),
                "inputPoint3": CIVector(x: p[3].x, y: p[3].y),
                "inputPoint4": CIVector(x: p[4].x, y: p[4].y)
            ])
        }

        if let lutName = profile.lutFileName, let lutFilter = CubeLUTLoader.makeFilter(named: lutName) {
            lutFilter.setValue(image, forKey: kCIInputImageKey)
            if let lutOut = lutFilter.outputImage {
                image = lutOut
            }
        }

        // Stage 6: Saturation, Contrast & Warmth Offset (+350K) + optional user fine-tuning
        let combinedContrast = profile.contrast * extraAdjustments.contrast
        let combinedSaturation = profile.saturation * extraAdjustments.saturation
        image = image.applyingFilter("CIColorControls", parameters: [
            kCIInputContrastKey: combinedContrast,
            kCIInputSaturationKey: combinedSaturation
        ])

        let targetKelvin = 6500.0 + profile.warmthOffsetKelvin + extraAdjustments.warmth * 1000.0
        image = image.applyingFilter("CITemperatureAndTint", parameters: [
            "inputNeutral": CIVector(x: 6500, y: 0),
            "inputTargetNeutral": CIVector(x: targetKelvin, y: 0)
        ])

        if abs(extraAdjustments.exposure) > 0.001 {
            image = image.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: extraAdjustments.exposure])
        }
        if extraAdjustments.sharpness > 0.001 {
            image = image.applyingFilter("CISharpenLuminance", parameters: [kCIInputSharpnessKey: extraAdjustments.sharpness])
        }
        if abs(extraAdjustments.highlights - 1.0) > 0.001 || abs(extraAdjustments.shadows) > 0.001 {
            image = image.applyingFilter("CIHighlightShadowAdjust", parameters: [
                "inputHighlightAmount": extraAdjustments.highlights,
                "inputShadowAmount": extraAdjustments.shadows
            ])
        }

        // Stage 7: Deterministic luminance-dependent fine random grain
        if profile.grainAmount > 0, case .fullResolution = quality {
            image = applyDeterministicGrain(to: image, amount: profile.grainAmount, seed: seed)
        }

        // Stage 8: Deterministic low-frequency uneven development simulation
        if case .fullResolution = quality {
            image = applyLowFrequencyDevelopment(to: image, seed: seed)
        }

        image = image.cropped(to: CGRect(origin: .zero, size: targetImageSize))

        // Stage 9 & 10: Paper texture & border compositing
        if includePaper, let template = profile.paperTemplate {
            image = compositePaper(image: image, template: template, seed: seed)
        }

        return image
    }

    private func aspectFillCrop(_ image: CIImage, to targetSize: CGSize) -> CIImage {
        let extent = image.extent
        guard extent.width > 0, extent.height > 0, targetSize.width > 0, targetSize.height > 0 else { return image }
        let scale = max(targetSize.width / extent.width, targetSize.height / extent.height)
        let scaled = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let dx = (scaled.extent.width - targetSize.width) / 2.0
        let dy = (scaled.extent.height - targetSize.height) / 2.0
        let cropRect = CGRect(x: scaled.extent.origin.x + dx, y: scaled.extent.origin.y + dy, width: targetSize.width, height: targetSize.height)
        return scaled
            .cropped(to: cropRect)
            .transformed(by: CGAffineTransform(translationX: -cropRect.origin.x, y: -cropRect.origin.y))
    }

    private func applyDeterministicGrain(to image: CIImage, amount: Double, seed: UInt64) -> CIImage {
        var rng = SplitMix64(seed: seed ^ 0xA5A5A5A5A5A5A5A5)
        let offsetX = CGFloat(rng.next() % 1024)
        let offsetY = CGFloat(rng.next() % 1024)

        guard let noise = CIFilter(name: "CIRandomGenerator")?.outputImage else { return image }
        let monochromeNoise = noise
            .transformed(by: CGAffineTransform(translationX: offsetX, y: offsetY))
            .cropped(to: image.extent)
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0.3, y: 0.59, z: 0.11, w: 0),
                "inputGVector": CIVector(x: 0.3, y: 0.59, z: 0.11, w: 0),
                "inputBVector": CIVector(x: 0.3, y: 0.59, z: 0.11, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: CGFloat(amount)),
                "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0)
            ])

        return monochromeNoise.applyingFilter("CISoftLightBlendMode", parameters: [
            kCIInputBackgroundImageKey: image
        ]).cropped(to: image.extent)
    }

    private func applyLowFrequencyDevelopment(to image: CIImage, seed: UInt64) -> CIImage {
        var rng = SplitMix64(seed: seed ^ 0x5A5A5A5A5A5A5A5A)
        let offsetX = CGFloat(rng.next() % 512)
        let offsetY = CGFloat(rng.next() % 512)

        guard let noise = CIFilter(name: "CIRandomGenerator")?.outputImage else { return image }
        let lowFreq = noise
            .transformed(by: CGAffineTransform(translationX: offsetX, y: offsetY))
            .cropped(to: image.extent.insetBy(dx: -40, dy: -40))
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: max(image.extent.width * 0.08, 24)])
            .cropped(to: image.extent)
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0.04, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: 0.04, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 0.04, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0.04),
                "inputBiasVector": CIVector(x: 0.48, y: 0.48, z: 0.48, w: 0)
            ])

        return lowFreq.applyingFilter("CISoftLightBlendMode", parameters: [
            kCIInputBackgroundImageKey: image
        ]).cropped(to: image.extent)
    }

    private func compositePaper(image: CIImage, template: PaperTemplate, seed: UInt64) -> CIImage {
        let outputSize = template.outputSize
        let rendererFormat = UIGraphicsImageRendererFormat()
        rendererFormat.scale = 1.0
        rendererFormat.opaque = true

        let paperUIImage = UIGraphicsImageRenderer(size: outputSize, format: rendererFormat).image { ctx in
            let cg = ctx.cgContext
            let rect = CGRect(origin: .zero, size: outputSize)

            // Paper base color #F6F3EB
            let paperColor = UIColor(red: 246 / 255, green: 243 / 255, blue: 235 / 255, alpha: 1)
            paperColor.setFill()
            cg.fill(rect)

            // Subtle deterministic emulsion paper texture
            var rng = SplitMix64(seed: seed ^ 0x13572468)
            for _ in 0..<2400 {
                let x = CGFloat(rng.next() % UInt64(template.outputWidth))
                let y = CGFloat(rng.next() % UInt64(template.outputHeight))
                let shade = (rng.next() % 2 == 0) ? UIColor.black.withAlphaComponent(template.emulsionTextureOpacity) : UIColor.white.withAlphaComponent(template.emulsionTextureOpacity)
                shade.setFill()
                cg.fill(CGRect(x: x, y: y, width: 2, height: 2))
            }

            // Subtle inner window emboss (no heavy shadow, no text/logo)
            let windowRect = template.imageRectTopDown
            UIColor.black.withAlphaComponent(template.embossOpacity).setStroke()
            cg.setLineWidth(2.0)
            cg.stroke(windowRect.insetBy(dx: -1, dy: -1))
        }

        guard let paperCI = CIImage(image: paperUIImage) else { return image }
        let windowCG = template.imageRectCoreGraphics
        let positionedImage = image.transformed(by: CGAffineTransform(translationX: windowCG.origin.x, y: windowCG.origin.y))
        return positionedImage.composited(over: paperCI).cropped(to: CGRect(origin: .zero, size: outputSize))
    }
}
