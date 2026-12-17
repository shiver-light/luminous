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
        if let device = MetalFilmKernelCache.shared.device {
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
        options: FilmRenderOptions = FilmRenderOptions(),
        quality: FilmRenderQuality = .fullResolution(includePaper: true),
        seasonalParams: ResolvedSeasonalRenderParameters? = nil
    ) throws -> Data {
        guard let oriented = CIImage(data: data, options: [.applyOrientationProperty: true]) else {
            throw FilmEngineError.invalidInput
        }
        let output = try renderCIImage(
            oriented,
            profile: profile,
            seed: seed,
            extraAdjustments: extraAdjustments,
            options: options,
            quality: quality,
            seasonalParams: seasonalParams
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
        options: FilmRenderOptions = FilmRenderOptions(),
        quality: FilmRenderQuality,
        seasonalParams: ResolvedSeasonalRenderParameters? = nil
    ) -> CGImage? {
        guard let output = try? renderCIImage(
            input,
            profile: profile,
            seed: seed,
            extraAdjustments: extraAdjustments,
            options: options,
            quality: quality,
            seasonalParams: seasonalParams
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
        options: FilmRenderOptions = FilmRenderOptions(),
        quality: FilmRenderQuality,
        seasonalParams: ResolvedSeasonalRenderParameters? = nil
    ) throws -> CIImage {
        let activeSeasonal = (seasonalParams?.isApplied == true) ? seasonalParams : nil
        // Stage 1: Orientation & Color Space Normalization (clamp HDR safely to [0, 1])
        var image = input.transformed(by: CGAffineTransform(translationX: -input.extent.origin.x, y: -input.extent.origin.y))
        image = image.applyingFilter("CIColorClamp", parameters: [
            "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1)
        ])

        let includePaper: Bool
        let targetImageSize: CGSize
        let isFullResolution: Bool

        switch quality {
        case .preview(let maxDimension, let paper):
            includePaper = paper
            isFullResolution = false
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
            isFullResolution = true
            if let template = profile.paperTemplate {
                targetImageSize = CGSize(width: template.imageWidth, height: template.imageHeight)
            } else {
                targetImageSize = image.extent.size
            }
        }

        // Stage 2: Exposure normalization (user fine-tuning + seasonal batch EV) & Film Aspect Ratio Crop
        let combinedExposure = extraAdjustments.exposure + (activeSeasonal?.exposureVariationEV ?? 0.0)
        if abs(combinedExposure) > 0.001 {
            image = image.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: combinedExposure])
        }
        image = aspectFillCrop(image, to: targetImageSize)
        let resolutionScale = max(targetImageSize.width / max(profile.referenceWidth, 1), 0.2)

        // Stage 3: Lens Softness (scaled relative to 1536-1900px reference width)
        if options.enableLensSoftness {
            let softness = (profile.softnessRadius + (activeSeasonal?.softnessDelta ?? 0.0) * 1.4) * resolutionScale
            if softness > 0.05 {
                let blurred = image.clampedToExtent()
                    .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: softness])
                    .cropped(to: image.extent)
                image = blurred.applyingFilter("CIBlendWithAlphaMask", parameters: [
                    kCIInputBackgroundImageKey: image,
                    kCIInputMaskImageKey: CIImage(color: CIColor(red: 0.42, green: 0.42, blue: 0.42, alpha: 0.42)).cropped(to: image.extent)
                ])
            }
        }

        // Stage 4: Highlight-only Bloom (no full-frame fog)
        let totalBloom = profile.bloomAmount + (activeSeasonal?.highlightBloomDelta ?? 0.0) * 0.45
        if options.enableBloom, totalBloom > 0.001 {
            image = applyHighlightBloom(to: image, amount: totalBloom, resolutionScale: resolutionScale)
        }

        // Stage 5: Film Color Response / 3D LUT
        if options.enableColorResponse {
            if let lutName = profile.lutFileName, let lutFilter = CubeLUTLoader.makeFilter(named: lutName) {
                lutFilter.setValue(image, forKey: kCIInputImageKey)
                if let lutOut = lutFilter.outputImage {
                    image = lutOut
                }
            }

            let combinedContrast = max(0.5, (profile.contrast + (activeSeasonal?.contrastDelta ?? 0.0)) * extraAdjustments.contrast)
            let combinedSaturation = max(0.0, (profile.saturation + (activeSeasonal?.saturationDelta ?? 0.0)) * extraAdjustments.saturation)
            image = image.applyingFilter("CIColorControls", parameters: [
                kCIInputContrastKey: combinedContrast,
                kCIInputSaturationKey: combinedSaturation
            ])

            // Positive warmthOffsetKelvin warms the image (compensating from a cooler 6500+offset source toward 6500K).
            let sourceKelvin = max(2500.0, 6500.0 + profile.warmthOffsetKelvin + extraAdjustments.warmth * 1000.0)
            image = image.applyingFilter("CITemperatureAndTint", parameters: [
                "inputNeutral": CIVector(x: sourceKelvin, y: 0),
                "inputTargetNeutral": CIVector(x: 6500, y: 0)
            ])

            image = applyShadowHighlightTint(to: image, profile: profile)
        }

        // Stage 6: Tone Curve (already encodes blackPoint & whitePoint; no duplicate black/white remap)
        if options.enableToneCurve, profile.toneCurvePoints.count == 5 {
            let p = profile.toneCurvePoints
            image = image.applyingFilter("CIToneCurve", parameters: [
                "inputPoint0": CIVector(x: p[0].x, y: p[0].y),
                "inputPoint1": CIVector(x: p[1].x, y: p[1].y),
                "inputPoint2": CIVector(x: p[2].x, y: p[2].y),
                "inputPoint3": CIVector(x: p[3].x, y: p[3].y),
                "inputPoint4": CIVector(x: p[4].x, y: p[4].y)
            ])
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

        // Stage 6.5: Seasonal Development (luminance-zoned color response + optional organic edge defect)
        if let activeSeasonal {
            image = applySeasonalDevelopment(to: image, params: activeSeasonal, seed: seed, isFullResolution: isFullResolution)
        }

        // Stage 7: Luminance-dependent Multi-scale Film Grain (Metal GPU)
        let totalGrain = profile.grainAmount + (activeSeasonal?.grainDelta ?? 0.0) * 0.28
        if options.enableGrain, totalGrain > 0.001, isFullResolution {
            image = applyMetalGrain(to: image, amount: totalGrain, scale: max(1.0, resolutionScale * 1.15), seed: seed)
        }

        // Stage 8: Low-frequency Development Variation & Peel-Apart Edge Irregularity (Metal GPU)
        let totalUnevenness = profile.developmentVariation + (activeSeasonal?.unevennessDelta ?? 0.0) * 0.35
        let totalEdgeIrregularity = profile.edgeIrregularity * (activeSeasonal?.edgeDevelopmentFactor ?? 1.0)
        if options.enableDevelopmentVariation, (totalUnevenness > 0.001 || totalEdgeIrregularity > 0.001), isFullResolution {
            image = applyMetalDevelopment(
                to: image,
                variation: totalUnevenness,
                edgeIrregularity: totalEdgeIrregularity,
                seed: seed
            )
        }

        // Stage 9: Vignette
        if options.enableVignette, profile.vignetteAmount > 0.001 {
            image = image.applyingFilter("CIVignette", parameters: [
                kCIInputIntensityKey: profile.vignetteAmount,
                kCIInputRadiusKey: 1.65
            ])
        }

        image = image.cropped(to: CGRect(origin: .zero, size: targetImageSize))

        // Stage 10: Decoupled Paper Composition
        if includePaper, let template = profile.paperTemplate {
            image = PaperRenderer.composite(image: image, template: template, seed: seed)
        }

        return image
    }

    private func applyHighlightBloom(to image: CIImage, amount: Double, resolutionScale: Double) -> CIImage {
        // Isolate only highlights above ~0.72 luminance before blurring
        let highlights = image
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 1.0, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: 1.0, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 1.0, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputBiasVector": CIVector(x: -0.72, y: -0.72, z: -0.72, w: 0)
            ])
            .applyingFilter("CIColorClamp", parameters: [
                "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1)
            ])
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: max(3.0, 12.0 * resolutionScale)])
            .cropped(to: image.extent)
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: CGFloat(amount * 1.4), y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: CGFloat(amount * 1.4), z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: CGFloat(amount * 1.4), w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1)
            ])

        return highlights.applyingFilter("CIScreenBlendMode", parameters: [
            kCIInputBackgroundImageKey: image
        ]).cropped(to: image.extent)
    }

    private func applyShadowHighlightTint(to image: CIImage, profile: FilmProfile) -> CIImage {
        let s = profile.shadowTintRGB
        let h = profile.highlightTintRGB
        let hasShadow = s.count == 3 && (abs(s[0]) > 0.0005 || abs(s[1]) > 0.0005 || abs(s[2]) > 0.0005)
        let hasHighlight = h.count == 3 && (abs(h[0]) > 0.0005 || abs(h[1]) > 0.0005 || abs(h[2]) > 0.0005)
        guard hasShadow || hasHighlight else { return image }

        var result = image
        if hasShadow {
            let shadowLayer = CIImage(color: CIColor(
                red: max(0, 0.5 + s[0] * 3.0),
                green: max(0, 0.5 + s[1] * 3.0),
                blue: max(0, 0.5 + s[2] * 3.0),
                alpha: 0.16
            )).cropped(to: image.extent)
            result = shadowLayer.applyingFilter("CISoftLightBlendMode", parameters: [
                kCIInputBackgroundImageKey: result
            ]).cropped(to: image.extent)
        }
        if hasHighlight {
            let highlightLayer = CIImage(color: CIColor(
                red: min(1, 0.5 + h[0] * 2.5),
                green: min(1, 0.5 + h[1] * 2.5),
                blue: min(1, 0.5 + h[2] * 2.5),
                alpha: 0.14
            )).cropped(to: image.extent)
            result = highlightLayer.applyingFilter("CISoftLightBlendMode", parameters: [
                kCIInputBackgroundImageKey: result
            ]).cropped(to: image.extent)
        }
        return result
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

    private func applyMetalGrain(to image: CIImage, amount: Double, scale: Double, seed: UInt64) -> CIImage {
        if MetalFilmKernelCache.shared.grainPipeline != nil,
           let out = try? FilmGrainProcessor.apply(
               withExtent: image.extent,
               inputs: [image],
               arguments: ["amount": amount, "scale": scale, "seed": seed]
           ) {
            return out
        }
        return applyFallbackGrain(to: image, amount: amount, seed: seed)
    }

    private func applyMetalDevelopment(
        to image: CIImage,
        variation: Double,
        edgeIrregularity: Double,
        seed: UInt64
    ) -> CIImage {
        if MetalFilmKernelCache.shared.developmentPipeline != nil,
           let out = try? FilmDevelopmentProcessor.apply(
               withExtent: image.extent,
               inputs: [image],
               arguments: [
                   "variation": variation,
                   "edgeIrregularity": edgeIrregularity,
                   "seed": seed
               ]
           ) {
            return out
        }
        return applyFallbackDevelopment(to: image, variation: variation, seed: seed)
    }

    private func applyFallbackGrain(to image: CIImage, amount: Double, seed: UInt64) -> CIImage {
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

    private func applyFallbackDevelopment(to image: CIImage, variation: Double, seed: UInt64) -> CIImage {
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
                "inputRVector": CIVector(x: CGFloat(variation * 0.6), y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: CGFloat(variation * 0.6), z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: CGFloat(variation * 0.6), w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: CGFloat(variation * 0.6)),
                "inputBiasVector": CIVector(x: 0.48, y: 0.48, z: 0.48, w: 0)
            ])
        return lowFreq.applyingFilter("CISoftLightBlendMode", parameters: [
            kCIInputBackgroundImageKey: image
        ]).cropped(to: image.extent)
    }

    private func applySeasonalDevelopment(
        to image: CIImage,
        params: ResolvedSeasonalRenderParameters,
        seed: UInt64,
        isFullResolution: Bool
    ) -> CIImage {
        let defect = isFullResolution ? params.defect : nil
        let defectCode: Int
        switch ChemicalDefectType(rawValue: defect?.type ?? "") {
        case .edgeUnderdevelopment: defectCode = 1
        case .milkyPatch: defectCode = 2
        case .greenChemicalStain: defectCode = 3
        case .unevenDevelopment: defectCode = 4
        case .magentaChemicalBleed: defectCode = 5
        case .warmEdgeFog: defectCode = 6
        case .colorFading: defectCode = 7
        case .purpleChemicalStain: defectCode = 8
        default: defectCode = 0
        }

        if MetalFilmKernelCache.shared.seasonalPipeline != nil,
           let out = try? SeasonalDevelopmentProcessor.apply(
               withExtent: image.extent,
               inputs: [image],
               arguments: [
                   "coldIntensity": params.coldIntensity,
                   "heatIntensity": params.heatIntensity,
                   "redGain": params.redGain,
                   "greenGain": params.greenGain,
                   "blueGain": params.blueGain,
                   "blackPointLift": params.blackPointLift,
                   "highlightCompression": params.highlightCompression,
                   "defectType": defectCode,
                   "defectCenterX": defect?.centerX ?? 0.5,
                   "defectCenterY": defect?.centerY ?? 0.5,
                   "defectRadius": defect?.radius ?? 0.0,
                   "defectStrength": defect?.strength ?? 0.0,
                   "seed": seed
               ]
           ) {
            return out
        }

        // Fallback Core Image color matrix if Metal pipeline unavailable
        let lift = CGFloat(params.blackPointLift * 0.5)
        return image.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: CGFloat(params.redGain), y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: CGFloat(params.greenGain), z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: CGFloat(params.blueGain), w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: lift, y: lift, z: lift, w: 0)
        ]).applyingFilter("CIColorClamp", parameters: [
            "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1)
        ])
    }
}
