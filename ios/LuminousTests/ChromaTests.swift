import SwiftUI
import UIKit
import XCTest
@testable import Luminous

@MainActor
final class ChromaTests: XCTestCase {
    func testPaletteHas256UniqueColorsIn16Families() throws {
        let palette = ChromaPalette.shared
        XCTAssertEqual(palette.colors.count, 256)
        XCTAssertEqual(Set(palette.colors.map(\.id)).count, 256)
        XCTAssertEqual(Set(palette.colors.map(\.hex)).count, 256)
        XCTAssertEqual(Set(palette.colors.map(\.nameZh)).count, 256)
        XCTAssertEqual(Set(palette.colors.map(\.nameEn)).count, 256)

        let byFamily = Dictionary(grouping: palette.colors, by: \.family)
        XCTAssertEqual(byFamily.count, 16)
        for (family, items) in byFamily {
            XCTAssertEqual(items.count, 16, "Family \(family) must have 16 colors")
        }

        for item in palette.colors {
            let match = try XCTUnwrap(palette.match(hex: item.hex, neutralChromaThreshold: 0.0))
            XCTAssertEqual(match.0.id, item.id, "Self-match failed for \(item.id)")
        }
    }

    func testOKLabConversionAndActualHexPreservation() throws {
        let palette = ChromaPalette.shared
        let (matched, dist) = try XCTUnwrap(palette.match(hex: "#B47A48"))
        XCTAssertEqual(matched.nameZh, "秋日琥珀")
        XCTAssertEqual(matched.nameEn, "Autumn Amber")
        XCTAssertEqual(matched.hex, "#B87945")
        XCTAssertLessThan(dist, 0.03)

        let whiteLab = ChromaOKLab.fromSRGB(r: 1, g: 1, b: 1)
        XCTAssertEqual(whiteLab.l, 1.0, accuracy: 0.01)
        XCTAssertEqual(whiteLab.chroma, 0.0, accuracy: 0.01)

        let blackLab = ChromaOKLab.fromSRGB(r: 0, g: 0, b: 0)
        XCTAssertEqual(blackLab.l, 0.0, accuracy: 0.01)
    }

    func testAnalyzerDeterminismEdgeCasesAndPerformance() throws {
        let palette = ChromaPalette.shared
        let config = ChromaAnalysisConfig.default

        let pureBlack = makeImage(size: CGSize(width: 256, height: 256)) { ctx in
            UIColor.black.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 256, height: 256))
        }
        let blackRes = try XCTUnwrap(ChromaAnalyzer.analyze(image: pureBlack, config: config, palette: palette))
        XCTAssertEqual(blackRes.signature.representativeHex, "#000000")
        XCTAssertEqual(blackRes.signature.colorNameZh, "纯黑")

        let pureWhite = makeImage(size: CGSize(width: 256, height: 256)) { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 256, height: 256))
        }
        let whiteRes = try XCTUnwrap(ChromaAnalyzer.analyze(image: pureWhite, config: config, palette: palette))
        XCTAssertEqual(whiteRes.signature.representativeHex, "#FFFFFF")
        XCTAssertTrue(whiteRes.signature.prefersDarkForeground)

        let greyWithSmallRed = makeImage(size: CGSize(width: 256, height: 256)) { ctx in
            UIColor(white: 0.55, alpha: 1).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 256, height: 256))
            UIColor(red: 0.86, green: 0.16, blue: 0.16, alpha: 1).setFill()
            ctx.fill(CGRect(x: 116, y: 116, width: 20, height: 20))
        }
        let greyRes1 = try XCTUnwrap(ChromaAnalyzer.analyze(image: greyWithSmallRed, config: config, palette: palette))
        let greyRes2 = try XCTUnwrap(ChromaAnalyzer.analyze(image: greyWithSmallRed, config: config, palette: palette))
        XCTAssertEqual(greyRes1.signature.representativeHex, greyRes2.signature.representativeHex)
        XCTAssertLessThan(abs(greyRes1.signature.red - greyRes1.signature.blue), 10)

        let autumn = makeImage(size: CGSize(width: 256, height: 256)) { ctx in
            UIColor(red: 0.71, green: 0.47, blue: 0.27, alpha: 1).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 256, height: 256))
        }
        let autumnRes = try XCTUnwrap(ChromaAnalyzer.analyze(image: autumn, config: config, palette: palette))
        XCTAssertLessThan(autumnRes.durationMs, 500.0)

        // Half Frame equal-weight pair & Monthly/Yearly aggregation
        let pairRes = try XCTUnwrap(ChromaAnalyzer.analyzePair(
            first: pureBlack.cgImage!,
            second: autumn.cgImage!,
            config: config,
            palette: palette
        ))
        XCTAssertEqual(pairRes.signature.analysisStatus, .completed)

        let agg = try XCTUnwrap(ChromaAnalyzer.aggregate(signatures: [autumnRes.signature, autumnRes.signature, blackRes.signature], config: config, palette: palette))
        XCTAssertEqual(agg.representativeHex, autumnRes.signature.representativeHex)

        // Generate UI preview artifacts if artifact dir is writable
        let artifactDir = URL(fileURLWithPath: "/Users/raymond/.gemini/antigravity-cli/brain/c711e955-1196-40ed-8b13-b0f518db494b")
        if FileManager.default.fileExists(atPath: artifactDir.path) {
            let cardView = VStack(alignment: .leading, spacing: 16) {
                Text("THE COLOR OF DECEMBER")
                    .font(.system(size: 10.5, weight: .medium))
                    .tracking(1.3)
                    .foregroundStyle(LuminousTheme.muted)
                ChromaArchiveCard(signature: autumnRes.signature)
                Text("23 DAYS IN COLOR")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(LuminousTheme.muted)
            }
            .padding(24)
            .frame(width: 390)
            .background(LuminousTheme.paper)

            let r1 = ImageRenderer(content: cardView)
            r1.scale = 2.0
            if let data = r1.uiImage?.pngData() {
                try? data.write(to: artifactDir.appendingPathComponent("chroma_archive_card_preview.png"))
            }

            let yearView = YearlyChromaView(
                year: 2026,
                entries: [
                    "2026-12-01": autumnRes.signature,
                    "2026-12-08": blackRes.signature,
                    "2026-12-15": whiteRes.signature,
                ],
                yearlyChroma: autumnRes.signature,
                daysCount: 3,
                todayKey: "2026-12-15",
                onSelectDayKey: { _ in }
            )
            .padding(24)
            .frame(width: 390)
            .background(LuminousTheme.paper)

            let r2 = ImageRenderer(content: yearView)
            r2.scale = 2.0
            if let data = r2.uiImage?.pngData() {
                try? data.write(to: artifactDir.appendingPathComponent("chroma_yearly_matrix_preview.png"))
            }
        }
    }

    private func makeImage(size: CGSize, draw: (CGContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            draw(ctx.cgContext)
        }
    }
}
