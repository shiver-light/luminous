import UIKit
import XCTest
@testable import Luminous

final class SeasonalDevelopmentTests: XCTestCase {
    func testSplitMix64MatchesCrossPlatformReference() {
        var prng = SeasonalSplitMix64(seed: 12345678901234567)
        XCTAssertEqual(prng.nextDouble(), 0.7298339782042161, accuracy: 1e-12)
        XCTAssertEqual(prng.nextDouble(), 0.39798211001947403, accuracy: 1e-12)
    }

    func testTemperatureCurveAndSafetyBounds() {
        let temps: [Double] = [-20, -10, -5, 0, 5, 13, 18, 22, 25, 30, 35, 40, 45]
        for t in temps {
            let (cold, heat) = TemperatureDevelopmentEngine.computeFactors(temperatureCelsius: t)
            XCTAssertTrue(cold.isFinite && cold >= 0 && cold <= 1)
            XCTAssertTrue(heat.isFinite && heat >= 0 && heat <= 1)
        }

        for t in [18.0, 22.0, 25.0] {
            let (cold, heat) = TemperatureDevelopmentEngine.computeFactors(temperatureCelsius: t)
            XCTAssertEqual(cold, 0.0)
            XCTAssertEqual(heat, 0.0)
        }

        let nanFactors = TemperatureDevelopmentEngine.computeFactors(temperatureCelsius: .nan)
        XCTAssertEqual(nanFactors.coldFactor, 0.0)
        XCTAssertEqual(nanFactors.heatFactor, 0.0)
        XCTAssertEqual(TemperatureDevelopmentEngine.classifyState(temperatureCelsius: .infinity), .normal)
    }

    func testStandardModeBypassesSeasonalEffects() {
        let snap = TemperatureDevelopmentEngine.resolve(
            filmStockID: "polaroid_600",
            mode: .standard,
            temperatureCelsius: -12.0,
            temperatureSource: .simulated,
            capturedAt: Date(timeIntervalSince1970: 1765700000),
            timezoneIdentifier: "Asia/Shanghai",
            developmentSeed: 42
        )
        XCTAssertFalse(snap.resolvedRenderParameters.isApplied)
        XCTAssertNil(snap.temperatureCelsius)
        XCTAssertEqual(snap.defectType, ChemicalDefectType.none.rawValue)
    }

    func testIdenticalSeedProducesDeterministicSnapshot() {
        let date = Date(timeIntervalSince1970: 1765700000)
        let a = TemperatureDevelopmentEngine.resolve(
            filmStockID: "polaroid_sx70",
            mode: .seasonal,
            temperatureCelsius: -5.0,
            temperatureSource: .simulated,
            capturedAt: date,
            timezoneIdentifier: "Asia/Shanghai",
            developmentSeed: 99887766
        )
        let b = TemperatureDevelopmentEngine.resolve(
            filmStockID: "polaroid_sx70",
            mode: .seasonal,
            temperatureCelsius: -5.0,
            temperatureSource: .simulated,
            capturedAt: date,
            timezoneIdentifier: "Asia/Shanghai",
            developmentSeed: 99887766
        )
        XCTAssertEqual(a, b)
    }

    func testOfflineSimulatorSouthernHemisphereAndContinuity() {
        let tz = TimeZone(identifier: "Asia/Shanghai")!
        let july = Date(timeIntervalSince1970: 1784095200) // ~2026-07-15
        let north = SeasonalTemperatureSimulator.simulateCelsius(date: july, timeZone: tz, isSouthernHemisphere: false)
        let south = SeasonalTemperatureSimulator.simulateCelsius(date: july, timeZone: tz, isSouthernHemisphere: true)
        XCTAssertGreaterThan(north, 25.0)
        XCTAssertLessThan(south, 10.0)
    }

    func testRenderComparisonImagesAcrossTemperatures() throws {
        let size = CGSize(width: 720, height: 720)
        let renderer = UIGraphicsImageRenderer(size: size)
        let sampleImage = renderer.image { ctx in
            let cg = ctx.cgContext
            // Sky gradient
            UIColor(red: 0.36, green: 0.57, blue: 0.81, alpha: 1.0).setFill()
            cg.fill(CGRect(x: 0, y: 0, width: 720, height: 396))
            // Foliage
            UIColor(red: 0.27, green: 0.45, blue: 0.28, alpha: 1.0).setFill()
            cg.fill(CGRect(x: 0, y: 396, width: 720, height: 324))
            // Skin tone circle
            UIColor(red: 0.89, green: 0.73, blue: 0.62, alpha: 1.0).setFill()
            cg.fillEllipse(in: CGRect(x: 170, y: 260, width: 170, height: 170))
            // Bright white object & dark shadow object
            UIColor(red: 0.96, green: 0.96, blue: 0.94, alpha: 1.0).setFill()
            cg.fill(CGRect(x: 420, y: 260, width: 180, height: 220))
            UIColor(red: 0.11, green: 0.12, blue: 0.13, alpha: 1.0).setFill()
            cg.fill(CGRect(x: 110, y: 470, width: 200, height: 150))
        }
        guard let sampleJpeg = sampleImage.jpegData(compressionQuality: 0.95) else {
            XCTFail("Failed to create sample JPEG")
            return
        }

        let profile = FilmProfileCatalog.polaroid600
        let fixedSeed: UInt64 = 19810600
        let outDir = URL(fileURLWithPath: "/Users/raymond/.gemini/antigravity-cli/brain/c711e955-1196-40ed-8b13-b0f518db494b")

        let cases: [(name: String, temp: Double?)] = [
            ("seasonal_cmp_film_only", nil),
            ("seasonal_cmp_winter_-5C", -5.0),
            ("seasonal_cmp_spring_15C", 15.0),
            ("seasonal_cmp_normal_22C", 22.0),
            ("seasonal_cmp_summer_35C", 35.0),
            ("seasonal_cmp_extreme_42C", 42.0),
        ]

        for item in cases {
            let seasonalParams: ResolvedSeasonalRenderParameters? = item.temp.map { temp in
                TemperatureDevelopmentEngine.resolve(
                    filmStockID: profile.id,
                    mode: .seasonal,
                    temperatureCelsius: temp,
                    temperatureSource: .simulated,
                    capturedAt: Date(timeIntervalSince1970: 1765700000),
                    timezoneIdentifier: "Asia/Shanghai",
                    developmentSeed: Int64(bitPattern: fixedSeed),
                    includeDefects: false
                ).resolvedRenderParameters
            }

            let outData = try FilmEngine.shared.render(
                data: sampleJpeg,
                profile: profile,
                seed: fixedSeed,
                quality: .preview(maxDimension: 640, includePaper: true),
                seasonalParams: seasonalParams
            )
            XCTAssertGreaterThan(outData.count, 1000)
            let outFile = outDir.appendingPathComponent("\(item.name).jpg")
            try outData.write(to: outFile)
        }
    }
}
