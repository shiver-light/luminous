import CoreGraphics
import CoreImage
import Foundation
import UIKit

enum PaperRenderer {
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

    static func composite(image: CIImage, template: PaperTemplate, seed: UInt64) -> CIImage {
        let outputSize = template.outputSize
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true

        let rgb = template.paperRGB
        let paperUIImage = UIGraphicsImageRenderer(size: outputSize, format: format).image { ctx in
            let cg = ctx.cgContext
            let rect = CGRect(origin: .zero, size: outputSize)

            // Warm off-white instant paper base
            let baseColor = UIColor(red: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1.0)
            baseColor.setFill()
            cg.fill(rect)

            // Fine, low-contrast emulsion & paper fiber micro-texture
            var rng = SplitMix64(seed: seed ^ 0x13572468)
            let grainCount = Int(outputSize.width * outputSize.height * 0.0008)
            let texAlpha = min(max(template.emulsionTextureOpacity, 0.01), 0.08)
            for _ in 0..<grainCount {
                let x = CGFloat(rng.next() % UInt64(max(template.outputWidth, 1)))
                let y = CGFloat(rng.next() % UInt64(max(template.outputHeight, 1)))
                let isDark = (rng.next() % 2 == 0)
                let shade = isDark
                    ? UIColor.black.withAlphaComponent(texAlpha * 0.85)
                    : UIColor.white.withAlphaComponent(texAlpha * 1.1)
                shade.setFill()
                cg.fill(CGRect(x: x, y: y, width: 2, height: 2))
            }

            // Subtle encapsulation / border emboss without heavy drop shadow or text
            let windowRect = template.imageRectTopDown
            let borderAlpha = min(max(template.embossOpacity, 0.02), 0.12)
            UIColor.black.withAlphaComponent(borderAlpha).setStroke()
            cg.setLineWidth(2.0)
            cg.stroke(windowRect.insetBy(dx: -1, dy: -1))

            if template.templateKind == .classic || template.templateKind == .spectra {
                // Delicate inner bevel highlight at bottom edge of imaging window
                UIColor.white.withAlphaComponent(borderAlpha * 1.4).setStroke()
                cg.setLineWidth(1.5)
                cg.move(to: CGPoint(x: windowRect.minX, y: windowRect.maxY + 1.5))
                cg.addLine(to: CGPoint(x: windowRect.maxX, y: windowRect.maxY + 1.5))
                cg.strokePath()
            } else if template.templateKind == .peelApart {
                // Restrained outer peel-apart frame line
                UIColor.black.withAlphaComponent(borderAlpha * 0.45).setStroke()
                cg.setLineWidth(1.0)
                cg.stroke(rect.insetBy(dx: 12, dy: 12))
            }
        }

        guard let paperCI = CIImage(image: paperUIImage) else { return image }
        let windowCG = template.imageRectCoreGraphics
        let positionedImage = image.transformed(
            by: CGAffineTransform(translationX: windowCG.origin.x, y: windowCG.origin.y)
        )
        return positionedImage
            .composited(over: paperCI)
            .cropped(to: CGRect(origin: .zero, size: outputSize))
    }
}
