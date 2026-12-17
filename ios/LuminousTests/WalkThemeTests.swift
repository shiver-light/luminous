import SwiftUI
import UIKit
import XCTest
@testable import Luminous

final class WalkThemeTests: XCTestCase {
    func testWalkCatalogCompletenessAndVisualBindings() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "prompts", withExtension: "json"))
        let themes = try JSONDecoder().decode([PhotoPrompt].self, from: Data(contentsOf: url))
        let walks = themes.filter { $0.themeType == .walk }
        XCTAssertEqual(walks.count, 100)
        XCTAssertEqual(Set(walks.map(\.id)).count, 100)
        XCTAssertEqual(Set(walks.map(\.hint)).count, 100)

        let expectedSubtypes = Set(["turn", "distance", "duration", "reverse", "explore", "seek", "follow", "pause", "detour", "chance"])
        let bySubtype = Dictionary(grouping: walks) { $0.subtype ?? $0.visual?.subtype ?? "" }
        XCTAssertEqual(Set(bySubtype.keys), expectedSubtypes)
        for sub in expectedSubtypes {
            XCTAssertEqual(bySubtype[sub]?.count, 10, "Subtype \(sub) should have 10 instructions")
        }

        let distinctVariants = Set(walks.compactMap { $0.visual?.variant })
        XCTAssertGreaterThanOrEqual(distinctVariants.count, 30)
        XCTAssertTrue(walks.allSatisfy { $0.visual?.kind == "walkingRoute" && ($0.visual?.visualSeed ?? 0) > 0 })
        XCTAssertTrue(walks.allSatisfy { $0.isSpecial != true })
    }

    func testWalkRandomRulesChoiceDistinctnessAndConsecutiveAvoidance() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "prompts", withExtension: "json"))
        let themes = try JSONDecoder().decode([PhotoPrompt].self, from: Data(contentsOf: url))
        var counter = 0
        let engine = InspirationEngine(themes: themes) { bound in
            counter += 1
            return (counter * 37) % max(bound, 1)
        }

        // Choice mode: at most 1 walk among 3 candidates
        for _ in 0..<20 {
            let candidates = engine.choose(count: 3)
            XCTAssertEqual(candidates.count, 3)
            XCTAssertLessThanOrEqual(candidates.filter { $0.themeType == .walk }.count, 1)
        }

        // Consecutive day avoidance when yesterday was walk
        for _ in 0..<20 {
            let nextDay = engine.choose(count: 3, yesterdayType: .walk)
            XCTAssertFalse(nextDay.contains { $0.themeType == .walk })
        }
    }

    @MainActor
    func testRenderWalkThemeAcrossAppearancesAndSizes() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "prompts", withExtension: "json"))
        let themes = try JSONDecoder().decode([PhotoPrompt].self, from: Data(contentsOf: url))
        let samples = [
            try XCTUnwrap(themes.first { $0.id == "walk_turn_001" }),
            try XCTUnwrap(themes.first { $0.id == "walk_reverse_001" }),
            try XCTUnwrap(themes.first { $0.id == "walk_duration_001" }),
        ]

        let outDir = URL(fileURLWithPath: "/Users/raymond/.gemini/antigravity-cli/brain/c711e955-1196-40ed-8b13-b0f518db494b")
        let previousAppearance = UserDefaults.standard.string(forKey: "appAppearance")
        defer {
            if let previousAppearance {
                UserDefaults.standard.set(previousAppearance, forKey: "appAppearance")
            } else {
                UserDefaults.standard.removeObject(forKey: "appAppearance")
            }
        }

        for appearance in [LuminousAppearance.editorial, .botanical, .darkroom] {
            UserDefaults.standard.set(appearance.rawValue, forKey: "appAppearance")
            let view = VStack(alignment: .leading, spacing: 18) {
                InspirationThemeView(theme: samples[1], size: .full)
                Divider()
                InspirationThemeView(theme: samples[0], size: .compact)
                Divider()
                InspirationThemeView(theme: samples[2], size: .detail)
            }
            .padding(24)
            .frame(width: 390)
            .background(LuminousTheme.paper)

            let renderer = ImageRenderer(content: view)
            renderer.scale = 2.0
            let img = try XCTUnwrap(renderer.uiImage)
            let data = try XCTUnwrap(img.pngData())
            let fileURL = outDir.appendingPathComponent("walk_preview_\(appearance.rawValue).png")
            try data.write(to: fileURL)
            XCTAssertGreaterThan(data.count, 5000)
        }
    }
}
