//
//  LuminousTests.swift
//  LuminousTests
//
//  Created by raymond on 2026/12/8.
//

import AVFoundation
import CoreMotion
import ImageIO
import XCTest
import SwiftData
import UIKit
import SwiftUI
@testable import Luminous

private final class FakeClock: Clock {
    var now: Date
    init(_ now: Date) { self.now = now }
}

private actor MockCameraService: CameraCapturing {
    var isReady = true
    var shouldFail = false
    private(set) var captureCount = 0

    func configure(ready: Bool = true, fail: Bool = false) {
        isReady = ready
        shouldFail = fail
    }
    func preflight() throws {
        if !isReady { throw ShutterError.cameraUnavailable }
    }
    func capture() throws -> Data {
        captureCount += 1
        if shouldFail { throw ShutterError.captureFailed }
        return Data([1, 2, 3])
    }
}

final class LuminousTests: XCTestCase {

    @MainActor func testTypedThemeSnapshotSurvivesCatalogChangesAndLegacyFallsBackToPoetry() throws {
        let container = try ModelContainer(for: DailyPrompt.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let preferences = UserDefaults(suiteName: UUID().uuidString)!
        let clock = FakeClock(Date(timeIntervalSince1970: 1_700_000_000))
        let color = PhotoPrompt(id: "sage", title: "鼠尾草绿", hint: "寻找这一抹绿。", type: "color",
                                visual: ThemeVisual(colors: ["#A3B18A"]), contentVersion: 1)
        let service = PromptService(context: container.mainContext, clock: clock, prompts: [color],
                                    preferences: preferences, randomIndex: { _ in 50 })
        XCTAssertEqual(try service.today().selectedPrompt, color)
        let replaced = PromptService(context: container.mainContext, clock: clock,
                                     prompts: [.init(id: "sage", title: "新版名称", hint: "新版")],
                                     preferences: preferences)
        XCTAssertEqual(try replaced.today().selectedPrompt, color)
        let old = DailyPrompt(dayKey: "2020-01-01", prompt: .init(id: "old", title: "旧题", hint: "旧提示"), createdAt: clock.now)
        old.modeRaw = nil
        container.mainContext.insert(old)
        try container.mainContext.save()
        XCTAssertEqual(old.selectedPrompt?.themeType, .poetry)
        XCTAssertEqual(old.selectedPrompt?.title, "旧题")
    }

    func testThemeSelectionWeightsAndFiniteDistinctFallback() {
        XCTAssertEqual(ThemeSelectionConfig.groupWeights.reduce(0) { $0 + $1.1 }, 100)
        let themes = [
            PhotoPrompt(id: "one", title: "间", hint: "寻找间隙", type: "character"),
            PhotoPrompt(id: "two", title: "青", hint: "寻找青色", type: "color"),
            PhotoPrompt(id: "three", title: "三角", hint: "寻找三角", type: "geometry")
        ]
        let engine = InspirationEngine(themes: themes, randomIndex: { _ in 0 })
        let selected = engine.choose(count: 3, recentIDs: ["one", "two", "three"], yesterdayType: .character)
        XCTAssertEqual(Set(selected.map(\.id)).count, 3)
        XCTAssertEqual(Set(selected.map(\.themeType)).count, 3)
        XCTAssertFalse(ThemeCatalog.validate([.init(id: "bad", title: "色", hint: "寻找", type: "color",
                                                 visual: ThemeVisual(colors: ["not-hex"]))]))
        XCTAssertEqual(PhotoPrompt(id: "unknown", title: "未来类型", hint: "保留文字", type: "future").themeType, .poetry)
    }

    func testBundledThemeCatalogHasAllFourteenTypesAndValidVisualData() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "prompts", withExtension: "json"))
        let themes = try JSONDecoder().decode([PhotoPrompt].self, from: Data(contentsOf: url))
        let expected: [ThemeType: Int] = [
            .poetry: 200, .character: 50, .color: 80, .colorPair: 40, .geometry: 30,
            .light: 30, .emotion: 50, .texture: 40, .symbol: 20, .perspective: 30,
            .constraint: 50, .narrative: 100, .contrast: 60, .object: 100, .walk: 100
        ]
        XCTAssertEqual(themes.count, 980)
        XCTAssertTrue(ThemeCatalog.validate(themes))
        let nonWalk: [PhotoPrompt] = themes.filter { (item: PhotoPrompt) in item.themeType != ThemeType.walk }
        XCTAssertEqual(Set(nonWalk.map(\.title)).count, 880)
        for (type, count) in expected { XCTAssertEqual(themes.filter { $0.themeType == type }.count, count) }
        XCTAssertEqual(themes.filter { $0.isSpecial == true }.count, 6)
        XCTAssertTrue(themes.filter { $0.themeType == .color }.allSatisfy { $0.visual?.colors?.count == 1 })
        XCTAssertTrue(themes.filter { $0.themeType == .colorPair }.allSatisfy { $0.visual?.colors?.count == 2 })
        XCTAssertTrue(themes.filter { $0.themeType == .color || $0.themeType == .colorPair }
            .allSatisfy { $0.visual?.colorNames?.count == $0.visual?.colors?.count })
        XCTAssertTrue(themes.filter { $0.themeType == .geometry }.allSatisfy { $0.visual?.geometry != nil })
        for theme in themes where theme.themeType == .object {
            let symbol = try XCTUnwrap(theme.visual?.object, "\(theme.id) 缺少物件线稿")
            XCTAssertTrue(ObjectArtworkCatalog.customNames.contains(symbol) || UIImage(systemName: symbol) != nil,
                          "\(theme.id) 无效图标：\(symbol)")
        }
    }

    @MainActor func testEveryThemeTypeRendersFullCompactAndDetail() throws {
        let themes = ThemeCatalog.load()
        XCTAssertEqual(themes.count, 980)
        for type in ThemeType.allCases {
            let theme = try XCTUnwrap(themes.first { $0.themeType == type })
            for size in [ThemeDisplaySize.full, .compact, .detail] {
                let renderer = ImageRenderer(content: InspirationThemeView(theme: theme, size: size)
                    .frame(width: 340, height: size == .full ? 560 : 100))
                renderer.scale = 1
                XCTAssertNotNil(renderer.uiImage, "\(type.rawValue) \(size) 渲染失败")
            }
        }
        for name in ObjectArtworkCatalog.customNames {
            let theme = try XCTUnwrap(themes.first { $0.visual?.object == name })
            let renderer = ImageRenderer(content: InspirationThemeView(theme: theme, size: .compact)
                .frame(width: 340, height: 100))
            XCTAssertNotNil(renderer.uiImage, "\(name) 自定义线稿渲染失败")
        }
    }

    func testWeightedThemeSamplingAndSpecialRateWithSeededRandomness() {
        let themes = ThemeCatalog.load()
        var state: UInt64 = 0x12345678
        let engine = InspirationEngine(themes: themes, randomIndex: { upper in
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Int((state >> 32) % UInt64(upper))
        })
        var groups: [String: Int] = [:]
        var specials = 0
        for _ in 0..<10_000 {
            let theme = engine.choose(count: 1)[0]
            groups[theme.categoryGroup, default: 0] += 1
            if theme.isSpecial == true { specials += 1 }
        }
        XCTAssertTrue((180...400).contains(specials), "特别灵光比例失衡: \(specials)")
        for (group, weight) in ThemeSelectionConfig.groupWeights {
            let actual = groups[group, default: 0]
            XCTAssertGreaterThan(actual, 0, "\(group) 从未出现")
            XCTAssertLessThan(abs(actual - weight * 100), 360, "\(group) 抽取偏差过大")
        }
    }

    func testThemeEngineAvoidsRecentIDsAndKeepsChoiceVisuallyDistinct() {
        let themes = ThemeCatalog.load()
        let recent = Set(themes.prefix(90).map(\.id))
        let engine = InspirationEngine(themes: themes, randomIndex: { _ in 50 })
        let choice = engine.choose(count: 3, recentIDs: recent, yesterdayType: .poetry)
        XCTAssertEqual(choice.count, 3)
        XCTAssertEqual(Set(choice.map(\.id)).count, 3)
        XCTAssertEqual(Set(choice.map(\.themeType)).count, 3)
        XCTAssertTrue(choice.allSatisfy { !recent.contains($0.id) })
        XCTAssertLessThanOrEqual(choice.filter { $0.isSpecial == true }.count, 1)
    }

    @MainActor func testInspirationModesPersistCandidatesAndApplyNextDay() throws {
        let container = try ModelContainer(for: DailyPrompt.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let preferences = UserDefaults(suiteName: UUID().uuidString)!
        let clock = FakeClock(ISO8601DateFormatter().date(from: "2026-12-09T12:00:00Z")!)
        let prompts = (1...6).map { PhotoPrompt(id: "p\($0)", title: "命题\($0)", hint: "寻找") }
        let service = PromptService(context: container.mainContext, clock: clock, prompts: prompts, preferences: preferences)
        XCTAssertEqual(service.preferredMode, .serendipity)
        let first = try service.today()
        XCTAssertEqual(first.mode, .serendipity)
        XCTAssertNotNil(first.selectedPrompt)
        service.setPreferredMode(.choice)
        XCTAssertEqual(try service.today().promptID, first.promptID)
        XCTAssertEqual(try service.today().mode, .serendipity)

        clock.now = Calendar.current.date(byAdding: .day, value: 1, to: clock.now)!
        let choice = try service.today()
        XCTAssertEqual(choice.mode, .choice)
        XCTAssertEqual(choice.candidates.count, 3)
        XCTAssertEqual(Set(choice.candidates.map(\.id)).count, 3)
        XCTAssertNil(choice.selectedPrompt)
        let restarted = PromptService(context: container.mainContext, clock: clock, prompts: prompts, preferences: preferences)
        XCTAssertEqual(try restarted.today().candidates, choice.candidates)
        let chosen = choice.candidates[1]
        XCTAssertEqual(try restarted.confirm(candidateID: chosen.id).selectedPrompt, chosen)
        XCTAssertNotNil(choice.confirmedAt)
        XCTAssertThrowsError(try service.confirm(candidateID: choice.candidates[0].id))

        service.setPreferredMode(.freestyle)
        XCTAssertEqual(try service.today().mode, .choice)
        clock.now = Calendar.current.date(byAdding: .day, value: 1, to: clock.now)!
        let free = try service.today()
        XCTAssertEqual(free.mode, .freestyle)
        XCTAssertNil(free.selectedPrompt)
        XCTAssertTrue(free.candidates.isEmpty)
    }

    @MainActor func testChoiceMustBeConfirmedBeforeShutterAndAllModesRemainSingleUse() async throws {
        let container = try ModelContainer(for: DailyPrompt.self, ShutterRecord.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let preferences = UserDefaults(suiteName: UUID().uuidString)!
        let clock = FakeClock(ISO8601DateFormatter().date(from: "2026-12-09T12:00:00Z")!)
        let prompts = (1...4).map { PhotoPrompt(id: "p\($0)", title: "命题\($0)", hint: "寻找") }
        let service = PromptService(context: container.mainContext, clock: clock, prompts: prompts, preferences: preferences)
        let gate = ShutterGate(container: container, clock: clock, inspiration: service)
        let camera = MockCameraService()
        service.setPreferredMode(.choice)
        let choice = try service.today()
        do {
            _ = try await gate.capture(using: camera)
            XCTFail("未确认命题却核销快门")
        } catch ShutterError.promptNotSelected { }
        XCTAssertNil(try gate.record(for: choice.dayKey))
        let beforeCaptureCount = await camera.captureCount
        XCTAssertEqual(beforeCaptureCount, 0)
        _ = try service.confirm(candidateID: choice.candidates[0].id)
        _ = try await gate.capture(using: camera)
        do { _ = try await gate.capture(using: camera); XCTFail("重复捕获") }
        catch ShutterError.alreadyUsed { }

        service.setPreferredMode(.freestyle)
        clock.now = Calendar.current.date(byAdding: .day, value: 1, to: clock.now)!
        XCTAssertNil(try service.today().selectedPrompt)
        _ = try await gate.capture(using: camera)
        do { _ = try await gate.capture(using: camera); XCTFail("重复捕获") }
        catch ShutterError.alreadyUsed { }

        service.setPreferredMode(.serendipity)
        clock.now = Calendar.current.date(byAdding: .day, value: 1, to: clock.now)!
        _ = try await gate.capture(using: camera)
        do { _ = try await gate.capture(using: camera); XCTFail("重复捕获") }
        catch ShutterError.alreadyUsed { }
        let finalCaptureCount = await camera.captureCount
        XCTAssertEqual(finalCaptureCount, 3)
    }

    @MainActor func testLegacyDailyPromptReadsAsRandomWithoutChangingHistory() throws {
        let container = try ModelContainer(for: DailyPrompt.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let old = DailyPrompt(dayKey: "2023-11-14", prompt: PhotoPrompt(id: "old", title: "旧命题", hint: "旧提示"), createdAt: now)
        old.modeRaw = nil
        old.confirmedAt = nil
        container.mainContext.insert(old)
        try container.mainContext.save()
        let fetched = try XCTUnwrap(container.mainContext.fetch(FetchDescriptor<DailyPrompt>()).first)
        XCTAssertEqual(fetched.mode, .serendipity)
        XCTAssertEqual(fetched.selectedPrompt?.title, "旧命题")
        XCTAssertEqual(fetched.dayKey, "2023-11-14")
    }

    @MainActor func testChoiceCandidatesSurvivePersistentStoreReopen() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let schema = Schema([DailyPrompt.self])
        let config = ModelConfiguration(schema: schema, url: root.appendingPathComponent("daily.sqlite"), cloudKitDatabase: .none)
        let clock = FakeClock(ISO8601DateFormatter().date(from: "2026-12-09T12:00:00Z")!)
        let preferences = UserDefaults(suiteName: UUID().uuidString)!
        preferences.set(InspirationMode.choice.rawValue, forKey: "inspirationMode")
        let prompts = (1...4).map { PhotoPrompt(id: "p\($0)", title: "命题\($0)", hint: "寻找") }
        let original: [PhotoPrompt]
        do {
            let container = try ModelContainer(for: schema, configurations: [config])
            original = try PromptService(context: container.mainContext, clock: clock, prompts: prompts,
                                         preferences: preferences).today().candidates
        }
        let reopened = try ModelContainer(for: schema, configurations: [config])
        let service = PromptService(context: reopened.mainContext, clock: clock, prompts: prompts, preferences: preferences)
        XCTAssertEqual(try service.today().candidates, original)
    }

    @MainActor func testConcurrentChoiceConfirmationLocksExactlyOnePrompt() async throws {
        let container = try ModelContainer(for: DailyPrompt.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let preferences = UserDefaults(suiteName: UUID().uuidString)!
        preferences.set(InspirationMode.choice.rawValue, forKey: "inspirationMode")
        let clock = FakeClock(Date(timeIntervalSince1970: 1_700_000_000))
        let prompts = (1...3).map { PhotoPrompt(id: "p\($0)", title: "命题\($0)", hint: "寻找") }
        let service = PromptService(context: container.mainContext, clock: clock, prompts: prompts, preferences: preferences)
        let ids = try service.today().candidates.map(\.id)
        let successCount = await withTaskGroup(of: Bool.self, returning: Int.self) { group in
            for index in 0..<10 {
                group.addTask { @MainActor in (try? service.confirm(candidateID: ids[index % ids.count])) != nil }
            }
            var count = 0
            for await success in group { if success { count += 1 } }
            return count
        }
        XCTAssertEqual(successCount, 1)
        XCTAssertNotNil(try service.today().selectedPrompt)
    }

    #if DEBUG
    func testDebugEasterEggAcceptsFiveDatesOnlyAfterTenConsecutiveTaps() {
        let keys = ["1991-11-01", "2002-04-29", "1966-06-09", "1965-05-21", "2023-11-05"]
        XCTAssertEqual(DebugEasterEggTapTracker.triggerKeys, Set(keys))
        for key in keys {
            var tracker = DebugEasterEggTapTracker()
            for count in 1...9 {
                XCTAssertFalse(tracker.register(dayKey: key))
                XCTAssertEqual(tracker.count, count)
            }
            XCTAssertTrue(tracker.register(dayKey: key))
            XCTAssertEqual(tracker.count, 0)
        }
        var tracker = DebugEasterEggTapTracker()
        XCTAssertFalse(tracker.register(dayKey: "1991-11-01"))
        XCTAssertFalse(tracker.register(dayKey: "2002-04-29"))
        XCTAssertEqual(tracker.count, 1)
        XCTAssertFalse(tracker.register(dayKey: "2026-12-10"))
        XCTAssertEqual(tracker.count, 0)
    }

    func testTimeExceptionFeedbackStagesAndNoExtraUnlockFeedback() {
        for count in 1...5 {
            let stage = TimeExceptionFeedback.forTap(count)
            XCTAssertEqual(stage?.sound, .tick)
            XCTAssertEqual(stage?.rotation, 0)
            XCTAssertEqual(stage?.haptic, TimeExceptionHaptic.none)
        }
        XCTAssertEqual(TimeExceptionFeedback.forTap(6)?.sound, .deepTick)
        XCTAssertEqual(TimeExceptionFeedback.forTap(6)?.haptic, TimeExceptionHaptic.none)
        XCTAssertEqual(TimeExceptionFeedback.forTap(7)?.rotation, 1.5)
        XCTAssertEqual(TimeExceptionFeedback.forTap(8)?.offset, 2.5)
        XCTAssertEqual(TimeExceptionFeedback.forTap(9)?.haptic, .medium)
        XCTAssertEqual(TimeExceptionFeedback.forTap(10)?.sound, .release)
        XCTAssertEqual(TimeExceptionFeedback.forTap(10)?.rotation, 0)
        XCTAssertNil(TimeExceptionFeedback.forTap(11))
    }

    func testTimeExceptionSoundResourcesArePackaged() throws {
        for sound in TimeExceptionSound.allCases {
            let url = try XCTUnwrap(Bundle.main.url(forResource: sound.rawValue, withExtension: "wav"))
            XCTAssertGreaterThan(try Data(contentsOf: url).count, 100)
        }
    }

    func testTimeExceptionContentPreservesAllTwelveLinesAndSixDismissals() {
        XCTAssertEqual(TimeExceptionMonologue.all.map(\.text), [
            "不如我哋由頭嚟過。", "Meet me in Montauk.", "今度は今度。今は今。",
            "Pas de souvenirs. Pas de projets.", "没有人知道今天发生过两次。", "今天，可以再发生一次。",
            "世界刚刚走了一会儿神。", "我们在时间之外见面。",
            "为了寻找你，我搬进鸟的眼睛，经常盯着路过的风。",
            "如果有多一張船飛，你會唔會同我一齊走？",
            "Baby, you are gonna miss that plane.",
            "如果记忆也是一个罐头的话，我希望这一罐罐头不会过期。"
        ])
        XCTAssertEqual(TimeExceptionMonologue.all.map(\.attribution), [
            "春光乍泄", "Eternal Sunshine of the Spotless Mind", "PERFECT DAYS", "La Jetée",
            "L", "L", "L", "L", "路边野餐", "花樣年華", "Before Sunset", "重庆森林"
        ])
        XCTAssertEqual(TimeExceptionDismissal.all.map(\.text), [
            "Forgot it.", "Nevermind.", "Let it be.", "As it was.", "Not this time.", "Let it go."
        ])
    }

    func testTimeExceptionShuffleBagsCompleteRoundsPersistAndAvoidBoundaryRepeats() throws {
        let suite = "TimeExceptionBags-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let quoteIDs = TimeExceptionMonologue.all.map(\.id)
        let dismissalIDs = TimeExceptionDismissal.all.map(\.id)
        let quotes = TimeExceptionShuffleBag(storageKey: "quotes", ids: quoteIDs, defaults: defaults, randomIndex: { _ in 0 })
        let dismissals = TimeExceptionShuffleBag(storageKey: "dismissals", ids: dismissalIDs, defaults: defaults, randomIndex: { _ in 0 })
        let firstRound = (0..<12).compactMap { _ in quotes.nextID() }
        XCTAssertEqual(Set(firstRound), Set(quoteIDs))
        XCTAssertNil(defaults.data(forKey: "dismissals"), "独白池不应推进取消语池")
        let recreated = TimeExceptionShuffleBag(storageKey: "quotes", ids: quoteIDs, defaults: defaults, randomIndex: { _ in 0 })
        let secondRound = (0..<12).compactMap { _ in recreated.nextID() }
        XCTAssertEqual(Set(secondRound), Set(quoteIDs))
        XCTAssertNotEqual(firstRound.last, secondRound.first)
        let dismissFirst = (0..<6).compactMap { _ in dismissals.nextID() }
        let dismissSecond = (0..<6).compactMap { _ in dismissals.nextID() }
        XCTAssertEqual(Set(dismissFirst), Set(dismissalIDs))
        XCTAssertEqual(Set(dismissSecond), Set(dismissalIDs))
        XCTAssertNotEqual(dismissFirst.last, dismissSecond.first)
    }

    func testTimeExceptionShuffleBagMigratesPoolChangesAndCorruptState() throws {
        let suite = "TimeExceptionMigration-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let old = TimeExceptionShuffleBag(storageKey: "test", ids: ["A", "B", "C"], defaults: defaults, randomIndex: { _ in 0 })
        _ = old.nextID()
        let updated = TimeExceptionShuffleBag(storageKey: "test", version: 2, ids: ["A", "C", "D"],
                                              defaults: defaults, randomIndex: { _ in 0 })
        let results = (0..<4).compactMap { _ in updated.nextID() }
        XCTAssertFalse(results.contains("B"))
        XCTAssertTrue(results.contains("D"))
        let state = try JSONDecoder().decode(TimeExceptionShuffleBagState.self,
                                             from: XCTUnwrap(defaults.data(forKey: "test")))
        XCTAssertEqual(state.poolVersion, 2)
        defaults.set(Data("invalid".utf8), forKey: "test")
        XCTAssertNotNil(updated.nextID())
    }

    @MainActor func testTimeExceptionAllVisualCombinationsRenderWithoutChangingRealPools() throws {
        let beforeQuotes = UserDefaults.standard.data(forKey: "timeException.monologueBag")
        let beforeDismissals = UserDefaults.standard.data(forKey: "timeException.dismissalBag")
        for appearance in LuminousAppearance.allCases {
            for quote in TimeExceptionMonologue.all {
                for dismissal in TimeExceptionDismissal.all {
                    let view = TimeExceptionLetter(reduceMotion: true,
                                                   selection: .init(monologue: quote, dismissal: dismissal),
                                                   appearance: appearance,
                                                   onReexpose: {}, onReselect: {}, onDismiss: {})
                    let renderer = ImageRenderer(content: view)
                    renderer.proposedSize = ProposedViewSize(width: 390, height: 844)
                    renderer.scale = 0.5
                    XCTAssertNotNil(renderer.uiImage, "\(appearance.rawValue) \(quote.id) \(dismissal.id)")
                }
            }
        }
        XCTAssertEqual(UserDefaults.standard.data(forKey: "timeException.monologueBag"), beforeQuotes)
        XCTAssertEqual(UserDefaults.standard.data(forKey: "timeException.dismissalBag"), beforeDismissals)
    }

    @MainActor func testDebugThemeRerollKeepsModeAndReplacesRandomTheme() throws {
        let container = try ModelContainer(for: DailyPrompt.self, ShutterRecord.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let clock = FakeClock(ISO8601DateFormatter().date(from: "2026-12-10T12:00:00Z")!)
        let themes = ["晨光", "影子", "一扇窗", "远方"].enumerated().map {
            PhotoPrompt(id: "test-\($0.offset)", title: $0.element, hint: "留意这一刻。", type: "poetry")
        }
        let service = PromptService(context: container.mainContext, clock: clock, prompts: themes,
                                    preferences: UserDefaults(suiteName: UUID().uuidString)!, randomIndex: { _ in 0 })
        let original = try service.today()
        let firstID = try XCTUnwrap(original.selectedPrompt?.id)
        let dayKey = original.dayKey
        let rerolled = try service.regenerateTodayForDebug()
        XCTAssertEqual(rerolled.dayKey, dayKey)
        XCTAssertEqual(rerolled.mode, .serendipity)
        XCTAssertNotEqual(rerolled.selectedPrompt?.id, firstID)
        XCTAssertEqual(try service.today().selectedPrompt?.id, rerolled.selectedPrompt?.id)
    }

    @MainActor func testDebugThemeRerollReplacesChoiceCandidatesButNeverCapturedTheme() throws {
        let container = try ModelContainer(for: DailyPrompt.self, ShutterRecord.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let clock = FakeClock(ISO8601DateFormatter().date(from: "2026-12-10T12:00:00Z")!)
        let preferences = UserDefaults(suiteName: UUID().uuidString)!
        preferences.set(InspirationMode.choice.rawValue, forKey: "inspirationMode")
        let types = ["poetry", "color", "geometry", "emotion", "light", "object"]
        let themes = types.enumerated().map {
            PhotoPrompt(id: "test-\($0.offset)", title: "主题\($0.offset)", hint: "寻找它。", type: $0.element)
        }
        let service = PromptService(context: container.mainContext, clock: clock, prompts: themes,
                                    preferences: preferences, randomIndex: { _ in 0 })
        let original = try service.today()
        let oldIDs = Set(original.candidates.map(\.id))
        _ = try service.confirm(candidateID: original.candidates[0].id)
        let rerolled = try service.regenerateTodayForDebug()
        XCTAssertEqual(rerolled.mode, .choice)
        XCTAssertNil(rerolled.selectedPrompt)
        XCTAssertNil(rerolled.confirmedAt)
        XCTAssertEqual(rerolled.candidates.count, 3)
        XCTAssertTrue(oldIDs.isDisjoint(with: Set(rerolled.candidates.map(\.id))))
        container.mainContext.insert(ShutterRecord(dayKey: rerolled.dayKey, captureToken: UUID(),
                                                   consumedAt: clock.now, timeZoneID: "UTC"))
        try container.mainContext.save()
        let savedIDs = rerolled.candidates.map(\.id)
        XCTAssertThrowsError(try service.regenerateTodayForDebug())
        XCTAssertEqual(try service.today().candidates.map(\.id), savedIDs)
    }

    @MainActor func testDebugResetRemovesOnlyTodayArtworkAndShutter() async throws {
        let container = try ModelContainer(for: DailyPrompt.self, ShutterRecord.self, Artwork.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = try PhotoStorageService(root: root)
        let original = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).jpegData(withCompressionQuality: 0.8) { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
        }
        let photo = try await storage.save(data: original)
        let clock = FakeClock(ISO8601DateFormatter().date(from: "2026-12-09T12:00:00Z")!)
        let today = DayKeyProvider().key(for: clock.now)
        let yesterday = DayKeyProvider().key(for: Calendar.current.date(byAdding: .day, value: -1, to: clock.now)!)
        container.mainContext.insert(Artwork(dayKey: today, originalName: photo.originalName,
                                             thumbnailName: photo.thumbnailName, capturedAt: clock.now, revealAt: clock.now))
        let todayRecord = ShutterRecord(dayKey: today, captureToken: UUID(), consumedAt: clock.now, timeZoneID: "UTC")
        todayRecord.stateRaw = ShutterState.revealed.rawValue
        container.mainContext.insert(todayRecord)
        container.mainContext.insert(ShutterRecord(dayKey: yesterday, captureToken: UUID(), consumedAt: clock.now, timeZoneID: "UTC"))
        try container.mainContext.save()
        let library = LibraryViewModel(container: container, storage: storage, clock: clock)
        let camera = CameraViewModel(container: container, camera: CameraService(), storage: storage, clock: clock)
        camera.previewOnlyForTests = true
        await camera.prepare()
        XCTAssertNotNil(camera.todayState)
        let reset = await library.resetTodayForDebug()
        XCTAssertTrue(reset)
        camera.invalidateAfterDebugReset()
        XCTAssertNil(camera.todayState)
        await camera.prepare()
        XCTAssertTrue(camera.isReady, "重置后再次进入相机应恢复预览和快门")
        XCTAssertNil(try ShutterGate(container: container, clock: clock).record(for: today))
        XCTAssertNotNil(try ShutterGate(container: container, clock: clock).record(for: yesterday))
        XCTAssertTrue(try container.mainContext.fetch(FetchDescriptor<Artwork>()).isEmpty)
        do { _ = try await storage.image(named: photo.originalName); XCTFail("原图未删除") }
        catch { }
        let newClaim = try ShutterGate(container: container, clock: clock).claim(token: UUID())
        XCTAssertTrue(newClaim.isNew)
    }

    @MainActor func testDebugResetDoesNotDeleteCaptureInProgress() async throws {
        let container = try ModelContainer(for: DailyPrompt.self, ShutterRecord.self, Artwork.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = try PhotoStorageService(root: root)
        let clock = FakeClock(Date(timeIntervalSince1970: 1_700_000_000))
        let key = DayKeyProvider().key(for: clock.now)
        let record = ShutterRecord(dayKey: key, captureToken: UUID(), consumedAt: clock.now, timeZoneID: "UTC")
        record.stateRaw = ShutterState.processing.rawValue
        container.mainContext.insert(record)
        try container.mainContext.save()

        let library = LibraryViewModel(container: container, storage: storage, clock: clock)
        let didReset = await library.resetTodayForDebug()
        XCTAssertFalse(didReset)
        XCTAssertNotNil(try ShutterGate(container: container, clock: clock).record(for: key))
    }

    @MainActor func testPhysicalCameraCanCaptureAgainAfterDebugReset() async throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("需要真机相机")
        #else
        let container = try ModelContainer(for: DailyPrompt.self, ShutterRecord.self, Artwork.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = try PhotoStorageService(root: root)
        let clock = SystemClock()
        let service = CameraService()
        let camera = CameraViewModel(container: container, camera: service, storage: storage, clock: clock)
        let library = LibraryViewModel(container: container, storage: storage, clock: clock)

        await camera.prepare()
        XCTAssertTrue(camera.isReady, camera.status)
        await camera.switchCamera()
        XCTAssertEqual(camera.controls.cameraPosition, .front)
        await camera.switchCamera()
        XCTAssertEqual(camera.controls.cameraPosition, .back)
        await camera.capture()
        XCTAssertTrue(camera.todayState == .revealed || camera.todayState == .pendingReveal, camera.status)
        XCTAssertEqual(try container.mainContext.fetch(FetchDescriptor<Artwork>()).count, 1)
        let didReset = await library.resetTodayForDebug()
        XCTAssertTrue(didReset)
        camera.invalidateAfterDebugReset()
        await camera.prepare()
        XCTAssertTrue(camera.isReady, camera.status)
        await camera.capture()
        XCTAssertTrue(camera.todayState == .revealed || camera.todayState == .pendingReveal, camera.status)
        XCTAssertEqual(try container.mainContext.fetch(FetchDescriptor<Artwork>()).count, 1)
        XCTAssertEqual(try container.mainContext.fetch(FetchDescriptor<ShutterRecord>()).count, 1)
        #endif
    }
    #endif

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    @MainActor func testExample() throws {
        let container = try ModelContainer(for: DailyPrompt.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let clock = FakeClock(Date(timeIntervalSince1970: 1_700_000_000))
        let prompts = [PhotoPrompt(id: "a", title: "微光", hint: "寻找微光")]
        let preferences = UserDefaults(suiteName: UUID().uuidString)!
        let service = PromptService(context: container.mainContext, clock: clock, prompts: prompts, preferences: preferences)
        let first = try service.today()
        XCTAssertEqual(try service.today().prompt, first.prompt)
        let restarted = PromptService(context: container.mainContext, clock: clock, prompts: prompts, preferences: preferences)
        XCTAssertEqual(try restarted.today().persistentModelID, first.persistentModelID)
        clock.now = clock.now.addingTimeInterval(86_400)
        XCTAssertNotEqual(try service.today().dayKey, first.dayKey)
    }

    func testDayKeysAtLeapDayAndTimeZones() {
        let date = ISO8601DateFormatter().date(from: "2024-03-01T00:30:00Z")!
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        var west = Calendar(identifier: .gregorian)
        west.timeZone = TimeZone(secondsFromGMT: -8 * 3600)!
        XCTAssertEqual(DayKeyProvider(calendar: utc).key(for: date), "2024-03-01")
        XCTAssertEqual(DayKeyProvider(calendar: west).key(for: date), "2024-02-29")
    }

    func testMonthLayoutHandlesLeapYearAndWeekStarts() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 2
        let leapDate = ISO8601DateFormatter().date(from: "2024-02-15T12:00:00Z")!
        let leap = MonthLayout(containing: leapDate, calendar: calendar)
        XCTAssertEqual(leap.dayCount, 29)
        XCTAssertEqual(leap.leadingBlankCount, 3)
        XCTAssertEqual(DayKeyProvider(calendar: calendar).key(for: leap.date(for: 29)!), "2024-02-29")
        XCTAssertNil(leap.date(for: 30))
        let ordinaryDate = ISO8601DateFormatter().date(from: "2025-02-15T12:00:00Z")!
        XCTAssertEqual(MonthLayout(containing: ordinaryDate, calendar: calendar).dayCount, 28)
        let endDate = ISO8601DateFormatter().date(from: "2026-12-30T12:00:00Z")!
        let december = MonthLayout(containing: endDate, calendar: calendar)
        XCTAssertEqual(december.dayCount, 31)
        XCTAssertEqual(DayKeyProvider(calendar: calendar).key(for: december.date(for: 31)!), "2026-12-31")
        calendar.firstWeekday = 1
        XCTAssertEqual(MonthLayout(containing: leapDate, calendar: calendar).leadingBlankCount, 4)
        let october = ISO8601DateFormatter().date(from: "2026-10-15T12:00:00Z")!
        let octoberLayout = MonthLayout(containing: october, calendar: calendar)
        XCTAssertEqual(octoberLayout.leadingBlankCount, 4)
        XCTAssertEqual(octoberLayout.dayCount, 31)
        XCTAssertEqual(DayKeyProvider(calendar: calendar).key(for: octoberLayout.date(for: 1)!), "2026-10-01")
    }

    func testCalendarMonthNavigationCrossesYearsAndRejectsFuture() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let clock = FakeClock(ISO8601DateFormatter().date(from: "2026-01-15T12:00:00Z")!)
        var navigation = CalendarMonthNavigation(clock: clock, calendarProvider: { calendar })
        XCTAssertEqual(navigation.selected, YearMonth(year: 2026, month: 1))
        XCTAssertFalse(navigation.shift(1))
        XCTAssertTrue(navigation.shift(-1))
        XCTAssertEqual(navigation.selected, YearMonth(year: 2025, month: 12))
        XCTAssertTrue(navigation.shift(1))
        XCTAssertEqual(navigation.selected, YearMonth(year: 2026, month: 1))
        XCTAssertFalse(navigation.selectMonth(2))
        XCTAssertFalse(navigation.selectYear(2027))
        XCTAssertTrue(navigation.selectYear(2024))
        XCTAssertTrue(navigation.selectMonth(2))
        XCTAssertEqual(navigation.selected, YearMonth(year: 2024, month: 2))
        XCTAssertEqual(MonthLayout(containing: navigation.selectedDate, calendar: calendar).dayCount, 29)
        XCTAssertTrue(navigation.selectYear(1900))
        XCTAssertTrue(navigation.selectMonth(1))
        XCTAssertEqual(navigation.selected, YearMonth(year: 1900, month: 1))
        XCTAssertTrue(navigation.selectYear(2026))
        XCTAssertEqual(navigation.yearPageStart, 2017)
        XCTAssertFalse(navigation.stepYearPage(1))
        XCTAssertTrue(navigation.stepYearPage(-1))
        XCTAssertEqual(navigation.yearPageStart, 2005)
    }

    func testCalendarMonthNavigationReturnsToCurrentAndTracksDateChanges() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let clock = FakeClock(ISO8601DateFormatter().date(from: "2026-12-15T12:00:00Z")!)
        var navigation = CalendarMonthNavigation(clock: clock, calendarProvider: { calendar })
        XCTAssertTrue(navigation.shift(-1))
        clock.now = ISO8601DateFormatter().date(from: "2027-01-01T12:00:00Z")!
        navigation.syncWithClock()
        XCTAssertEqual(navigation.selected, YearMonth(year: 2026, month: 11))
        navigation.returnToCurrentMonth()
        XCTAssertEqual(navigation.selected, YearMonth(year: 2027, month: 1))
        clock.now = ISO8601DateFormatter().date(from: "2027-02-01T12:00:00Z")!
        navigation.syncWithClock()
        XCTAssertEqual(navigation.selected, YearMonth(year: 2027, month: 2))
        clock.now = ISO8601DateFormatter().date(from: "2027-01-31T12:00:00Z")!
        navigation.syncWithClock()
        XCTAssertEqual(navigation.selected, YearMonth(year: 2027, month: 1))
        XCTAssertFalse(navigation.shift(1))
    }

    func testCalendarMonthNavigationRechecksTimeZoneOnResume() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let clock = FakeClock(ISO8601DateFormatter().date(from: "2026-01-01T00:30:00Z")!)
        var navigation = CalendarMonthNavigation(clock: clock, calendarProvider: { calendar })
        XCTAssertEqual(navigation.selected, YearMonth(year: 2026, month: 1))
        calendar.timeZone = TimeZone(secondsFromGMT: -8 * 3600)!
        navigation.syncWithClock()
        XCTAssertEqual(navigation.selected, YearMonth(year: 2025, month: 12))
        XCTAssertFalse(navigation.shift(1))
    }

    @MainActor func testShutterConcurrencyAndRecovery() async throws {
        let container = try ModelContainer(for: ShutterRecord.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let clock = FakeClock(Date(timeIntervalSince1970: 1_700_000_000))
        let gate = ShutterGate(container: container, clock: clock)
        let camera = MockCameraService()
        let wins = await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<10 {
                group.addTask { (try? await gate.capture(using: camera)) != nil }
            }
            var count = 0
            for await won in group where won { count += 1 }
            return count
        }
        XCTAssertEqual(wins, 1)
        let firstCount = await camera.captureCount
        XCTAssertEqual(firstCount, 1)

        let dayKey = DayKeyProvider().key(for: clock.now)
        try gate.markDeleted(dayKey: dayKey)
        let restarted = ShutterGate(container: container, clock: clock)
        do {
            _ = try await restarted.capture(using: camera)
            XCTFail("Deleted artwork must not restore the shutter")
        } catch ShutterError.alreadyUsed { }
        clock.now = clock.now.addingTimeInterval(86_400)
        _ = try await restarted.capture(using: camera)
        let secondCount = await camera.captureCount
        XCTAssertEqual(secondCount, 2)
    }

    @MainActor func testDuplicateClaimTokenIsIdempotent() async throws {
        let container = try ModelContainer(for: ShutterRecord.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let gate = ShutterGate(container: container, clock: FakeClock(Date(timeIntervalSince1970: 1_700_000_000)))
        let token = UUID()
        let first = try gate.claim(token: token)
        let repeatClaim = try gate.claim(token: token)
        XCTAssertTrue(first.isNew)
        XCTAssertFalse(repeatClaim.isNew)
        XCTAssertEqual(first.record.captureToken, repeatClaim.record.captureToken)
        do {
            _ = try gate.claim(token: UUID())
            XCTFail("A second token must not claim the same day")
        } catch ShutterError.alreadyUsed { }
    }

    @MainActor func testClaimWriteFailureNeverCallsCamera() async throws {
        let container = try ModelContainer(for: ShutterRecord.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let gate = ShutterGate(container: container, beforeClaimSave: { throw ShutterError.claimFailed })
        let camera = MockCameraService()
        do {
            _ = try await gate.capture(using: camera)
            XCTFail("Claim failure must abort capture")
        } catch ShutterError.claimFailed { }
        let count = await camera.captureCount
        XCTAssertEqual(count, 0)
    }

    @MainActor func testInterruptedClaimRemainsConsumedAfterRecovery() async throws {
        let container = try ModelContainer(for: ShutterRecord.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let clock = FakeClock(Date(timeIntervalSince1970: 1_700_000_000))
        let first = ShutterGate(container: container, clock: clock)
        _ = try first.claim(token: UUID())
        let restarted = ShutterGate(container: container, clock: clock)
        try await restarted.recover()
        let key = DayKeyProvider().key(for: clock.now)
        let record = try restarted.record(for: key)
        XCTAssertEqual(record?.state, .failedConsumed)
        do {
            _ = try restarted.claim(token: UUID())
            XCTFail("Recovery must not restore the shutter")
        } catch ShutterError.alreadyUsed { }
    }

    @MainActor func testPreflightFailureDoesNotConsumeAndPostClaimFailureDoes() async throws {
        let container = try ModelContainer(for: ShutterRecord.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let clock = FakeClock(Date(timeIntervalSince1970: 1_700_000_000))
        let gate = ShutterGate(container: container, clock: clock)
        let camera = MockCameraService()
        await camera.configure(ready: false)
        do {
            _ = try await gate.capture(using: camera)
            XCTFail("Unavailable camera should reject")
        } catch ShutterError.cameraUnavailable { }
        let preflightCount = await camera.captureCount
        XCTAssertEqual(preflightCount, 0)
        await camera.configure(fail: true)
        do {
            _ = try await gate.capture(using: camera)
            XCTFail("Failed capture should throw")
        } catch ShutterError.captureFailed { }
        let key = DayKeyProvider().key(for: clock.now)
        let record = try gate.record(for: key)
        XCTAssertEqual(record?.state, .failedConsumed)
        let failedCount = await camera.captureCount
        XCTAssertEqual(failedCount, 1)
    }

    func testPhotoStoragePreservesOriginal() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = try PhotoStorageService(root: root)
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100))
        let original = renderer.jpegData(withCompressionQuality: 0.9) { context in
            UIColor.orange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
        }
        let saved = try await storage.save(data: original)
        let loaded = try await storage.image(named: saved.originalName)
        XCTAssertEqual(loaded, original)
        let thumb = try await storage.image(named: saved.thumbnailName, thumbnail: true)
        XCTAssertFalse(thumb.isEmpty)
        let processor = ImageProcessingService()
        let adjusted = try await processor.render(original: loaded, adjustments: ImageAdjustments(film: true))
        XCTAssertFalse(adjusted.isEmpty)
        let afterEditing = try await storage.image(named: saved.originalName)
        XCTAssertEqual(afterEditing, original)
    }

    @MainActor func testFilmAdjustmentUpdatesPreviewBeforeSaving() async throws {
        let container = try ModelContainer(for: DailyPrompt.self, ShutterRecord.self, Artwork.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = try PhotoStorageService(root: root)
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 160, height: 120))
        let original = renderer.jpegData(withCompressionQuality: 0.95) { context in
            UIColor.orange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 160, height: 120))
            UIColor.blue.setFill()
            context.fill(CGRect(x: 40, y: 30, width: 80, height: 60))
        }
        let saved = try await storage.save(data: original)
        let clock = FakeClock(Date(timeIntervalSince1970: 1_700_000_000))
        let key = DayKeyProvider().key(for: clock.now)
        let artwork = Artwork(dayKey: key, originalName: saved.originalName,
                              thumbnailName: saved.thumbnailName, capturedAt: clock.now,
                              revealAt: clock.now)
        let record = ShutterRecord(dayKey: key, captureToken: UUID(), consumedAt: clock.now,
                                   timeZoneID: "UTC")
        record.stateRaw = ShutterState.revealed.rawValue
        container.mainContext.insert(record)
        container.mainContext.insert(artwork)
        try container.mainContext.save()

        let library = LibraryViewModel(container: container, storage: storage, clock: clock)
        await library.refresh()
        let thumbnailBefore = try XCTUnwrap(library.entries[key]?.thumbnail)
        await library.open(dayKey: key)
        let before = try XCTUnwrap(library.selectedImage)
        library.adjustments.film = true
        await library.updatePreview()
        let after = try XCTUnwrap(library.selectedImage)
        XCTAssertNotEqual(after, before)
        XCTAssertNil(artwork.adjustmentsData)
        let storedOriginal = try await storage.image(named: saved.originalName)
        XCTAssertEqual(storedOriginal, original)

        await library.applyAdjustments()
        XCTAssertNotNil(artwork.adjustmentsData)
        let thumbnailAfter = try XCTUnwrap(library.entries[key]?.thumbnail)
        XCTAssertNotEqual(thumbnailAfter, thumbnailBefore)
        let storedThumbnail = try await storage.image(named: saved.thumbnailName, thumbnail: true)
        XCTAssertEqual(storedThumbnail, thumbnailBefore)
        let reopened = LibraryViewModel(container: container, storage: storage, clock: clock)
        await reopened.refresh()
        XCTAssertEqual(reopened.entries[key]?.thumbnail, thumbnailAfter)
        await reopened.open(dayKey: key)
        XCTAssertTrue(reopened.adjustments.film)
    }

    @MainActor func testPendingRevealDoesNotExposeThumbnailAcrossDays() async throws {
        let container = try ModelContainer(for: DailyPrompt.self, ShutterRecord.self, Artwork.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let clock = FakeClock(Date(timeIntervalSince1970: 1_700_000_000))
        let key = DayKeyProvider().key(for: clock.now)
        let claim = ShutterRecord(dayKey: key, captureToken: UUID(), consumedAt: clock.now, timeZoneID: "UTC")
        claim.stateRaw = ShutterState.pendingReveal.rawValue
        let artwork = Artwork(dayKey: key, originalName: "original", thumbnailName: "thumbnail",
                              capturedAt: clock.now, revealAt: clock.now.addingTimeInterval(90_000))
        container.mainContext.insert(claim)
        container.mainContext.insert(artwork)
        try container.mainContext.save()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = LibraryViewModel(container: container, storage: try PhotoStorageService(root: root), clock: clock)
        clock.now = clock.now.addingTimeInterval(86_400)
        await library.refresh()
        XCTAssertEqual(library.entries[key]?.state, .pendingReveal)
        XCTAssertNil(library.entries[key]?.thumbnail)
        clock.now = clock.now.addingTimeInterval(3_601)
        await library.refresh()
        XCTAssertEqual(library.entries[key]?.state, .revealed)
    }

    @MainActor func testPhotoEditingUndoRedoCancelAndSave() async throws {
        let container = try ModelContainer(for: DailyPrompt.self, ShutterRecord.self, Artwork.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = try PhotoStorageService(root: root)
        let original = UIGraphicsImageRenderer(size: CGSize(width: 80, height: 80)).jpegData(withCompressionQuality: 0.9) { context in
            UIColor.orange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 80, height: 80))
        }
        let saved = try await storage.save(data: original)
        let clock = FakeClock(Date(timeIntervalSince1970: 1_700_000_000))
        let key = DayKeyProvider().key(for: clock.now)
        let artwork = Artwork(dayKey: key, originalName: saved.originalName,
                              thumbnailName: saved.thumbnailName, capturedAt: clock.now, revealAt: clock.now)
        container.mainContext.insert(artwork)
        try container.mainContext.save()
        let library = LibraryViewModel(container: container, storage: storage, clock: clock)
        await library.open(dayKey: key)

        library.beginEditing()
        library.toggleFilm()
        library.beginContinuousAdjustment()
        library.setAdjustment(\.exposure, to: 0.7)
        library.setAdjustment(\.exposure, to: 1.0)
        library.endContinuousAdjustment()
        XCTAssertTrue(library.canUndo)
        library.undoAdjustment()
        XCTAssertEqual(library.adjustments.exposure, 0)
        XCTAssertTrue(library.adjustments.film)
        library.redoAdjustment()
        XCTAssertEqual(library.adjustments.exposure, 1.0)
        library.undoAdjustment()
        library.undoAdjustment()
        XCTAssertFalse(library.adjustments.film)
        library.redoAdjustment()
        XCTAssertTrue(library.adjustments.film)
        library.setAdjustment(\.saturation, to: 1.4)
        XCTAssertFalse(library.canRedo)
        library.cancelEditing()
        XCTAssertEqual(library.adjustments, ImageAdjustments())
        XCTAssertNil(artwork.adjustmentsData)

        library.beginEditing()
        library.toggleFilm()
        let didSave = await library.saveEditing()
        XCTAssertTrue(didSave)
        XCTAssertNotNil(artwork.adjustmentsData)
        let storedOriginal = try await storage.image(named: saved.originalName)
        XCTAssertEqual(storedOriginal, original)
        await library.open(dayKey: key)
        XCTAssertTrue(library.adjustments.film)
    }

    @MainActor func testHomePreviewHidesPendingPhotoAndRevealsAtScheduledTime() async throws {
        let container = try ModelContainer(for: DailyPrompt.self, ShutterRecord.self, Artwork.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = try PhotoStorageService(root: root)
        let original = UIGraphicsImageRenderer(size: CGSize(width: 96, height: 64)).jpegData(withCompressionQuality: 0.9) { context in
            UIColor.orange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 96, height: 64))
        }
        let saved = try await storage.save(data: original)
        let clock = FakeClock(Date(timeIntervalSince1970: 1_700_000_000))
        let key = DayKeyProvider().key(for: clock.now)
        let revealAt = clock.now.addingTimeInterval(3_600)
        let artwork = Artwork(dayKey: key, originalName: saved.originalName,
                              thumbnailName: saved.thumbnailName, capturedAt: clock.now, revealAt: revealAt)
        let record = ShutterRecord(dayKey: key, captureToken: UUID(), consumedAt: clock.now, timeZoneID: "UTC")
        record.stateRaw = ShutterState.pendingReveal.rawValue
        container.mainContext.insert(artwork)
        container.mainContext.insert(record)
        try container.mainContext.save()
        let prompts = [PhotoPrompt(id: "p", title: "光", hint: "观察光")]
        let service = PromptService(context: container.mainContext, clock: clock, prompts: prompts,
                                    preferences: UserDefaults(suiteName: UUID().uuidString)!)
        let home = InspirationViewModel(service: service, gate: ShutterGate(container: container, clock: clock),
                                        artworks: ArtworkRepository(context: container.mainContext), storage: storage, clock: clock)

        await home.refresh()
        XCTAssertEqual(home.shutterState, .pendingReveal)
        XCTAssertNil(home.todayImage)
        XCTAssertEqual(home.revealAt, revealAt)

        clock.now = revealAt.addingTimeInterval(1)
        await home.refresh()
        XCTAssertEqual(home.shutterState, .revealed)
        XCTAssertNotNil(UIImage(data: try XCTUnwrap(home.todayImage)))
        let stored = try await storage.image(named: saved.originalName)
        XCTAssertEqual(stored, original)
    }

    @MainActor func testCameraTabRestoresTodaysPhotoAfterReveal() async throws {
        let container = try ModelContainer(for: DailyPrompt.self, ShutterRecord.self, Artwork.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = try PhotoStorageService(root: root)
        let original = UIGraphicsImageRenderer(size: CGSize(width: 80, height: 80)).jpegData(withCompressionQuality: 0.9) { context in
            UIColor.orange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 80, height: 80))
        }
        let saved = try await storage.save(data: original)
        let clock = FakeClock(Date(timeIntervalSince1970: 1_700_000_000))
        let key = DayKeyProvider().key(for: clock.now)
        let revealAt = clock.now.addingTimeInterval(3_600)
        let artwork = Artwork(dayKey: key, originalName: saved.originalName,
                              thumbnailName: saved.thumbnailName, capturedAt: clock.now, revealAt: revealAt)
        let record = ShutterRecord(dayKey: key, captureToken: UUID(), consumedAt: clock.now, timeZoneID: "UTC")
        record.stateRaw = ShutterState.pendingReveal.rawValue
        container.mainContext.insert(record)
        container.mainContext.insert(artwork)
        try container.mainContext.save()

        let camera = CameraViewModel(container: container, camera: CameraService(), storage: storage, clock: clock)
        await camera.prepare()
        XCTAssertNil(camera.imageData)
        XCTAssertEqual(camera.todayState, .pendingReveal)
        XCTAssertTrue(camera.status.contains("等待显影"))

        clock.now = revealAt.addingTimeInterval(1)
        await camera.prepare()
        XCTAssertNotNil(camera.imageData)
        XCTAssertEqual(camera.todayState, .revealed)
        XCTAssertNotNil(UIImage(data: try XCTUnwrap(camera.imageData)))

        let restarted = CameraViewModel(container: container, camera: CameraService(), storage: storage, clock: clock)
        await restarted.prepare()
        XCTAssertNotNil(restarted.imageData)
        XCTAssertEqual(restarted.todayState, .revealed)
    }

    @MainActor func testSettingsViewModelClearsOnlyExportCacheAndTracksModes() async throws {
        let container = try ModelContainer(for: DailyPrompt.self, ShutterRecord.self, Artwork.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = try PhotoStorageService(root: root)
        let original = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).jpegData(withCompressionQuality: 0.9) { context in
            UIColor.gray.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }
        let saved = try await storage.save(data: original)
        _ = try await storage.export(data: original)

        let suiteName = "LuminousTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let promptService = PromptService(context: container.mainContext, clock: FakeClock(Date(timeIntervalSince1970: 1_700_000_000)),
                                          preferences: defaults)

        let settings = SettingsViewModel(storage: storage, inspiration: promptService)
        settings.refreshInspiration()
        XCTAssertEqual(settings.todayMode, .serendipity)

        settings.selectMode(.choice)
        XCTAssertEqual(settings.preferredMode, .choice)
        XCTAssertEqual(settings.todayMode, .serendipity)

        await settings.refreshStorage()
        XCTAssertGreaterThan(settings.exportCacheBytes, 0)

        await settings.clearExportCache()
        XCTAssertEqual(settings.exportCacheBytes, 0)
        XCTAssertEqual(settings.cacheStatusMessage, "已清理临时导出缓存。")

        // Original photo remains intact after clearing export cache.
        let preservedOriginal = try await storage.image(named: saved.originalName)
        XCTAssertEqual(preservedOriginal, original)

        // Second clear reports empty cache feedback.
        await settings.clearExportCache()
        XCTAssertEqual(settings.cacheStatusMessage, "当前没有可清理的导出缓存。")

        await settings.refreshPermissions()
        XCTAssertFalse(settings.cameraPermissionStatus.isEmpty)
        XCTAssertFalse(settings.photoLibraryPermissionStatus.isEmpty)
        XCTAssertFalse(settings.notificationPermissionStatus.isEmpty)
    }

    func testCameraCapabilitiesZoomMappingAndClamping() {
        let caps = CameraCapabilities(
            position: .back,
            minDisplayZoom: 0.5,
            maxDisplayZoom: 6.0,
            displayScaleDivisor: 2.0,
            zoomPresets: [
                CameraZoomPreset(displayFactor: 0.5, isOptical: true),
                CameraZoomPreset(displayFactor: 1.0, isOptical: true),
                CameraZoomPreset(displayFactor: 2.0, isOptical: false)
            ],
            supportedFlashModes: [.auto, .on, .off],
            minEV: -2.0,
            maxEV: 2.0,
            minISO: 50,
            maxISO: 800,
            minExposureSeconds: 1.0 / 1000.0,
            maxExposureSeconds: 0.25,
            supportsManualFocus: true,
            supportsManualWhiteBalance: true,
            supportsManualExposure: true,
            supportsFrontCamera: true
        )
        XCTAssertEqual(caps.videoZoomFactor(forDisplay: 0.5), 1.0, accuracy: 0.001)
        XCTAssertEqual(caps.videoZoomFactor(forDisplay: 1.0), 2.0, accuracy: 0.001)
        XCTAssertEqual(caps.videoZoomFactor(forDisplay: 2.0), 4.0, accuracy: 0.001)
        XCTAssertEqual(caps.displayZoomFactor(forVideo: 1.0), 0.5, accuracy: 0.001)
        XCTAssertEqual(caps.displayZoomFactor(forVideo: 2.0), 1.0, accuracy: 0.001)
        XCTAssertEqual(caps.clampedDisplayZoom(0.1), 0.5, accuracy: 0.001)
        XCTAssertEqual(caps.clampedDisplayZoom(12.0), 6.0, accuracy: 0.001)
    }

    func testCameraControlStateResetForCameraSwitch() {
        var state = CameraControlState()
        state.zoomDisplayFactor = 2.5
        state.evBias = 1.3
        state.aeAfLocked = true
        state.isAutoWhiteBalance = false
        state.isAutoExposure = false
        state.isAutoFocus = false
        state.flashMode = .auto

        let frontCaps = CameraCapabilities.fallback(position: .front, supportsFrontCamera: true)
        state.resetForCameraSwitch(capabilities: frontCaps)

        XCTAssertEqual(state.cameraPosition, .front)
        XCTAssertEqual(state.zoomDisplayFactor, 1.0, accuracy: 0.001)
        XCTAssertEqual(state.evBias, 0.0, accuracy: 0.001)
        XCTAssertFalse(state.aeAfLocked)
        XCTAssertTrue(state.isAutoWhiteBalance)
        XCTAssertTrue(state.isAutoExposure)
        XCTAssertTrue(state.isAutoFocus)
        XCTAssertEqual(state.flashMode, .off)

        let noWBCaps = CameraCapabilities(
            position: .back,
            minDisplayZoom: 0.5,
            maxDisplayZoom: 6.0,
            displayScaleDivisor: 2.0,
            zoomPresets: [CameraZoomPreset(displayFactor: 1.0, isOptical: true)],
            supportedFlashModes: [.auto, .on, .off],
            minEV: -2.0,
            maxEV: 2.0,
            minISO: 50,
            maxISO: 800,
            minExposureSeconds: 1.0 / 1000.0,
            maxExposureSeconds: 0.25,
            supportsManualFocus: false,
            supportsManualWhiteBalance: false,
            supportsManualExposure: true,
            supportsFrontCamera: true
        )
        state.activeAdvancedTool = .whiteBalance
        state.resetForCameraSwitch(capabilities: noWBCaps)
        XCTAssertEqual(state.activeAdvancedTool, .iso)
        XCTAssertFalse(noWBCaps.supportedAdvancedTools.contains(.whiteBalance))
    }

    func testClassic600ProfileAndDeterministicFilmEngineRendering() throws {
        let profile = FilmProfileCatalog.classic600
        XCTAssertEqual(profile.id, "polaroid_600")
        XCTAssertEqual(FilmProfileCatalog.profile(id: "classic-600")?.id, "polaroid_600")
        XCTAssertEqual(profile.saturation, 0.84, accuracy: 0.001)
        XCTAssertEqual(profile.contrast, 1.06, accuracy: 0.001)
        XCTAssertEqual(profile.warmthOffsetKelvin, 350, accuracy: 0.1)
        XCTAssertEqual(profile.softnessRadius, 0.65, accuracy: 0.001)
        XCTAssertEqual(profile.grainAmount, 0.035, accuracy: 0.001)
        XCTAssertEqual(profile.vignetteAmount, 0.18, accuracy: 0.001)
        XCTAssertFalse(profile.halationEnabled)
        XCTAssertFalse(profile.lightLeakEnabled)
        XCTAssertFalse(profile.agingEnabled)
        XCTAssertEqual(profile.toneCurvePoints.count, 5)
        XCTAssertEqual(profile.paperTemplate?.outputWidth, 1769)
        XCTAssertEqual(profile.paperTemplate?.outputHeight, 2150)
        XCTAssertEqual(profile.paperTemplate?.imageWidth, 1536)
        XCTAssertEqual(profile.paperTemplate?.imageHeight, 1579)
        XCTAssertEqual(profile.paperTemplate?.leftInset, 116)
        XCTAssertEqual(profile.paperTemplate?.topInset, 116)
        XCTAssertEqual(profile.paperTemplate?.bottomInset, 455)

        let source = UIGraphicsImageRenderer(size: CGSize(width: 240, height: 180)).jpegData(withCompressionQuality: 0.9) { ctx in
            UIColor(red: 0.45, green: 0.62, blue: 0.50, alpha: 1).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 240, height: 180))
        }

        let first = try FilmEngine.shared.render(data: source, profile: profile, seed: 4242, quality: .fullResolution(includePaper: true))
        let second = try FilmEngine.shared.render(data: source, profile: profile, seed: 4242, quality: .fullResolution(includePaper: true))
        XCTAssertEqual(first, second)

        let img = try XCTUnwrap(UIImage(data: first))
        XCTAssertEqual(Int(img.size.width * img.scale), 1769)
        XCTAssertEqual(Int(img.size.height * img.scale), 2150)

        let preview = try FilmEngine.shared.render(data: source, profile: profile, seed: 4242, quality: .preview(maxDimension: 400, includePaper: false))
        let previewImg = try XCTUnwrap(UIImage(data: preview))
        XCTAssertLessThanOrEqual(Int(previewImg.size.width * previewImg.scale), 400)
    }

    @MainActor func testPolaroidClassicsProfilesAndComparisonRenders() throws {
        XCTAssertEqual(FilmProfileCatalog.allProfiles.map(\.id), [
            "polaroid_sx70", "polaroid_600", "polaroid_spectra", "polaroid_type669"
        ])
        XCTAssertEqual(FilmProfileCatalog.sx70.paperTemplate?.outputSize, CGSize(width: 1769, height: 2150))
        XCTAssertEqual(FilmProfileCatalog.polaroid600.paperTemplate?.outputSize, CGSize(width: 1769, height: 2150))
        XCTAssertEqual(FilmProfileCatalog.spectra.paperTemplate?.outputSize, CGSize(width: 2060, height: 2040))
        XCTAssertEqual(FilmProfileCatalog.type669.paperTemplate?.outputSize, CGSize(width: 2160, height: 1660))

        let outDir = URL(fileURLWithPath: "/tmp/luminous-film-lab")
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

        let source = FilmLabView.makeSamplePhotoData()
        try source.write(to: outDir.appendingPathComponent("original.jpg"))

        for profile in FilmProfileCatalog.allProfiles {
            let rendered = try FilmEngine.shared.render(
                data: source,
                profile: profile,
                seed: 19810600,
                quality: .fullResolution(includePaper: true)
            )
            let img = try XCTUnwrap(UIImage(data: rendered))
            XCTAssertEqual(Int(img.size.width * img.scale), profile.paperTemplate?.outputWidth)
            XCTAssertEqual(Int(img.size.height * img.scale), profile.paperTemplate?.outputHeight)
            try rendered.write(to: outDir.appendingPathComponent("\(profile.id).jpg"))
        }
    }

    func testCubeLUTLoaderParsesValid2x2x2Cube() throws {
        let cube = """
        TITLE "Test"
        LUT_3D_SIZE 2
        0.0 0.0 0.0
        1.0 0.0 0.0
        0.0 1.0 0.0
        1.0 1.0 0.0
        0.0 0.0 1.0
        1.0 0.0 1.0
        0.0 1.0 1.0
        1.0 1.0 1.0
        """
        let parsed = try CubeLUTLoader.parse(contents: cube)
        XCTAssertEqual(parsed.dimension, 2)
        XCTAssertEqual(parsed.cubeData.count, 8 * 4 * MemoryLayout<Float>.size)
    }

    @MainActor func testCameraControlsAndCancelledTimerDoNotConsumeShutter() async throws {
        let container = try ModelContainer(for: DailyPrompt.self, ShutterRecord.self, Artwork.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = try PhotoStorageService(root: root)
        let clock = FakeClock(Date(timeIntervalSince1970: 1_700_000_000))
        let camera = CameraService()
        let vm = CameraViewModel(container: container, camera: camera, storage: storage, clock: clock)

        vm.toggleGrid()
        vm.toggleLevel()
        vm.togglePanel(.ev)
        XCTAssertEqual(vm.controls.activePanel, .ev)
        vm.togglePanel(.film)
        XCTAssertEqual(vm.controls.activePanel, .film)
        vm.setFilmPreset(.warmFilm)
        vm.setTimer(.three)
        vm.cancelCountdown()
        vm.handleDisappearOrBackground()

        let key = DayKeyProvider().key(for: clock.now)
        let gate = ShutterGate(container: container, clock: clock)
        XCTAssertNil(try gate.record(for: key))
        XCTAssertNil(vm.countdownRemaining)
    }

    @MainActor func testMomentOrientationDirectionAndClockHourMapping() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)

        let north = CameraOrientationMetadata(azimuthDegrees: 0, elevationDegrees: 0, rollDegrees: 0, headingAccuracy: 10, referenceFrame: .trueNorth, sampledAt: now, isValid: true)
        XCTAssertEqual(north.chineseDirection, "北")
        XCTAssertEqual(north.englishAbbreviation, "N")
        XCTAssertEqual(north.clockHour, 12)

        let wrap360 = CameraOrientationMetadata(azimuthDegrees: 359.9, elevationDegrees: 0, rollDegrees: 0, headingAccuracy: 10, referenceFrame: .trueNorth, sampledAt: now, isValid: true)
        XCTAssertEqual(wrap360.chineseDirection, "北")
        XCTAssertEqual(wrap360.clockHour, 12)

        let east = CameraOrientationMetadata(azimuthDegrees: 90, elevationDegrees: 15, rollDegrees: 0, headingAccuracy: 10, referenceFrame: .trueNorth, sampledAt: now, isValid: true)
        XCTAssertEqual(east.chineseDirection, "东")
        XCTAssertEqual(east.clockHour, 3)
        XCTAssertEqual(east.perspectiveCategory, .lookingUp)

        let southWest = CameraOrientationMetadata(azimuthDegrees: 225, elevationDegrees: -18, rollDegrees: 0, headingAccuracy: 10, referenceFrame: .magneticNorth, sampledAt: now, isValid: true)
        XCTAssertEqual(southWest.chineseDirection, "西南")
        XCTAssertEqual(southWest.englishAbbreviation, "SW")
        XCTAssertEqual(southWest.clockHour, 8)
        XCTAssertEqual(southWest.perspectiveCategory, .lookingDown)

        // Identity rotation: device +Z points Up, -Z points Down (so back camera points straight down, front straight up)
        let identity = CMRotationMatrix(m11: 1, m12: 0, m13: 0,
                                        m21: 0, m22: 1, m23: 0,
                                        m31: 0, m32: 0, m33: 1)
        let verticalBack = CameraOrientationService.computeOrientation(
            rotationMatrix: identity,
            magneticAccuracy: .high,
            referenceFrame: .trueNorth,
            cameraPosition: .back,
            sampledAt: now
        )
        XCTAssertNil(verticalBack.azimuthDegrees)
        XCTAssertEqual(verticalBack.elevationDegrees, -90, accuracy: 0.1)

        // Device upright in portrait: device +Y = Up (0,0,1), +Z = South/Back (0,1,0) or North:
        // R_x(+90deg): m11=1, m22=0, m23=1, m32=-1, m33=0 -> wx=m31*dz=0, wy=m32*dz=-dz, wz=0
        let upright = CMRotationMatrix(m11: 1, m12: 0, m13: 0,
                                       m21: 0, m22: 0, m23: 1,
                                       m31: 0, m32: -1, m33: 0)
        let backHeading = CameraOrientationService.computeOrientation(
            rotationMatrix: upright,
            magneticAccuracy: .high,
            referenceFrame: .trueNorth,
            cameraPosition: .back,
            sampledAt: now
        )
        let frontHeading = CameraOrientationService.computeOrientation(
            rotationMatrix: upright,
            magneticAccuracy: .high,
            referenceFrame: .trueNorth,
            cameraPosition: .front,
            sampledAt: now
        )
        XCTAssertNotNil(backHeading.azimuthDegrees)
        XCTAssertNotNil(frontHeading.azimuthDegrees)
        let diff = abs((backHeading.azimuthDegrees ?? 0) - (frontHeading.azimuthDegrees ?? 0))
        XCTAssertEqual(diff, 180, accuracy: 0.1)
    }

    func testSolarPositionCalculatorAndPolarHandling() {
        var cal = Calendar(identifier: .gregorian)
        let tz = TimeZone(identifier: "Asia/Shanghai")!
        cal.timeZone = tz
        let noonBeijing = cal.date(from: DateComponents(year: 2026, month: 6, day: 21, hour: 12, minute: 30))!
        let solar = SolarPositionCalculator.calculate(date: noonBeijing, latitude: 39.9042, longitude: 116.4074, timeZone: tz)
        XCTAssertGreaterThan(solar.elevationDegrees, 50)
        XCTAssertNotNil(solar.sunrise)
        XCTAssertNotNil(solar.sunset)
        XCTAssertNotNil(solar.solarNoon)
        if let sr = solar.sunrise, let ss = solar.sunset {
            XCTAssertLessThan(sr, ss)
        }

        // Polar summer at 80°N should not crash and sunrise/sunset are nil
        let polar = SolarPositionCalculator.calculate(date: noonBeijing, latitude: 80.0, longitude: 15.0, timeZone: .gmt)
        XCTAssertGreaterThan(polar.elevationDegrees, 0)
        XCTAssertNil(polar.sunrise)
        XCTAssertNil(polar.sunset)
    }

    func testLunarPhaseCalculatorEightPhases() {
        XCTAssertEqual(LunarPhaseCalculator.classifyPhase(ratio: 0.01), .newMoon)
        XCTAssertEqual(LunarPhaseCalculator.classifyPhase(ratio: 0.12), .waxingCrescent)
        XCTAssertEqual(LunarPhaseCalculator.classifyPhase(ratio: 0.25), .firstQuarter)
        XCTAssertEqual(LunarPhaseCalculator.classifyPhase(ratio: 0.38), .waxingGibbous)
        XCTAssertEqual(LunarPhaseCalculator.classifyPhase(ratio: 0.50), .fullMoon)
        XCTAssertEqual(LunarPhaseCalculator.classifyPhase(ratio: 0.62), .waningGibbous)
        XCTAssertEqual(LunarPhaseCalculator.classifyPhase(ratio: 0.75), .lastQuarter)
        XCTAssertEqual(LunarPhaseCalculator.classifyPhase(ratio: 0.88), .waningCrescent)

        let lunar = LunarPhaseCalculator.calculate(date: Date(timeIntervalSince1970: 1_700_000_000))
        XCTAssertGreaterThanOrEqual(lunar.illuminationPercent, 0)
        XCTAssertLessThanOrEqual(lunar.illuminationPercent, 100)
    }

    @MainActor func testMomentMetadataPersistenceAndClearLocationData() throws {
        let container = try ModelContainer(for: DailyPrompt.self, ShutterRecord.self, Artwork.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let repo = ArtworkRepository(context: container.mainContext)
        let now = Date(timeIntervalSince1970: 1_700_000_000)

        let metadata = MomentMetadata(
            schemaVersion: 1,
            archiveNumber: 1,
            capturedAt: now,
            captureTimeSource: .shutterClaim,
            timeZoneIdentifier: "Asia/Shanghai",
            location: LocationMetadata(
                city: "北京",
                latitude: 39.9042,
                longitude: 116.4074,
                altitudeMeters: 48,
                horizontalAccuracy: 10,
                verticalAccuracy: 8,
                sampledAt: now,
                isCalculatedOnly: false
            ),
            cameraOrientation: CameraOrientationMetadata(
                azimuthDegrees: 225,
                elevationDegrees: 12,
                rollDegrees: 0,
                headingAccuracy: 10,
                referenceFrame: .trueNorth,
                sampledAt: now,
                isValid: true
            ),
            lunarPhase: LunarPhaseCalculator.calculate(date: now)
        )
        let encoded = try JSONEncoder().encode(metadata)
        let artwork = Artwork(
            dayKey: "2026-12-10",
            originalName: "test.jpg",
            thumbnailName: "test_thumb.jpg",
            capturedAt: now,
            revealAt: now,
            archiveNumber: 1
        )
        artwork.momentData = encoded
        container.mainContext.insert(artwork)
        try container.mainContext.save()

        XCTAssertEqual(try repo.nextArchiveNumber(), 2)

        try repo.clearAllLocationData()
        let fetched = try repo.record(for: "2026-12-10")
        let decoded = try XCTUnwrap(fetched?.momentData.flatMap { try? JSONDecoder().decode(MomentMetadata.self, from: $0) })
        XCTAssertNil(decoded.location)
        XCTAssertEqual(decoded.cameraOrientation?.azimuthDegrees, 225)
        XCTAssertNotNil(decoded.lunarPhase)
    }

    func testMomentShareRendererStripsGPSMetadata() throws {
        let baseData = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).jpegData(withCompressionQuality: 0.8) { ctx in
            UIColor.gray.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }
        guard let src = CGImageSourceCreateWithData(baseData as CFData, nil),
              let type = CGImageSourceGetType(src) else {
            return XCTFail("Failed to create image source")
        }
        let mutable = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(mutable, type, 1, nil) else {
            return XCTFail("Failed to create image destination")
        }
        let gpsProps: [CFString: Any] = [
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 39.9042,
                kCGImagePropertyGPSLongitude: 116.4074
            ]
        ]
        CGImageDestinationAddImageFromSource(dest, src, 0, gpsProps as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(dest))

        let stripped = MomentShareRenderer.stripGPSMetadata(from: mutable as Data)
        let strippedSrc = try XCTUnwrap(CGImageSourceCreateWithData(stripped as CFData, nil))
        let props = CGImageSourceCopyPropertiesAtIndex(strippedSrc, 0, nil) as? [CFString: Any]
        XCTAssertNil(props?[kCGImagePropertyGPSDictionary])
    }

    func testMomentArchiveSettingsDefaults() {
        let suiteName = "luminous.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        XCTAssertTrue(MomentArchiveSettings.recordDirection(defaults))
        XCTAssertTrue(MomentArchiveSettings.recordPerspective(defaults))
        XCTAssertTrue(MomentArchiveSettings.recordLunar(defaults))
        XCTAssertFalse(MomentArchiveSettings.recordLight(defaults))
        XCTAssertFalse(MomentArchiveSettings.recordWeather(defaults))
        XCTAssertFalse(MomentArchiveSettings.recordCity(defaults))
        XCTAssertFalse(MomentArchiveSettings.saveExactLocation(defaults))
    }

    func testAdaptiveRevealedPhotoSizingAcrossFormats() {
        let availableWidth: CGFloat = 345
        let maxHeight: CGFloat = 440

        // Portrait 3:4
        let portrait = AdaptiveRevealedPhotoView.fittedSize(
            for: CGSize(width: 3000, height: 4000),
            availableWidth: availableWidth,
            maxHeight: maxHeight
        )
        XCTAssertEqual(portrait.width / portrait.height, 0.75, accuracy: 0.001)
        XCTAssertLessThanOrEqual(portrait.width, availableWidth + 0.01)
        XCTAssertLessThanOrEqual(portrait.height, maxHeight + 0.01)

        // Landscape 4:3
        let landscape = AdaptiveRevealedPhotoView.fittedSize(
            for: CGSize(width: 4000, height: 3000),
            availableWidth: availableWidth,
            maxHeight: maxHeight
        )
        XCTAssertEqual(landscape.width, availableWidth, accuracy: 0.01)
        XCTAssertEqual(landscape.height, availableWidth * 0.75, accuracy: 0.01)

        // Square 1:1
        let square = AdaptiveRevealedPhotoView.fittedSize(
            for: CGSize(width: 2000, height: 2000),
            availableWidth: availableWidth,
            maxHeight: maxHeight
        )
        XCTAssertEqual(square.width, availableWidth, accuracy: 0.01)
        XCTAssertEqual(square.height, availableWidth, accuracy: 0.01)

        // Classic 600 Polaroid (1760 x 2140)
        let polaroid = AdaptiveRevealedPhotoView.fittedSize(
            for: CGSize(width: 1760, height: 2140),
            availableWidth: availableWidth,
            maxHeight: maxHeight
        )
        XCTAssertEqual(polaroid.width / polaroid.height, 1760.0 / 2140.0, accuracy: 0.001)
        XCTAssertLessThanOrEqual(polaroid.height, maxHeight + 0.01)

        // Instax Mini (1080 x 1728)
        let instax = AdaptiveRevealedPhotoView.fittedSize(
            for: CGSize(width: 1080, height: 1728),
            availableWidth: availableWidth,
            maxHeight: maxHeight
        )
        XCTAssertEqual(instax.width / instax.height, 1080.0 / 1728.0, accuracy: 0.001)
        XCTAssertLessThanOrEqual(instax.height, maxHeight + 0.01)
    }

    @MainActor func testHomeStatesOffscreenRendering() throws {
        let outDir = URL(fileURLWithPath: "/tmp/luminous-home-previews")
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

        func makeSampleImage(size: CGSize, paperBorder: Bool = false) -> UIImage {
            UIGraphicsImageRenderer(size: size).image { ctx in
                if paperBorder {
                    UIColor(red: 0.965, green: 0.953, blue: 0.922, alpha: 1).setFill()
                    ctx.fill(CGRect(origin: .zero, size: size))
                    let insetX = size.width * 0.0625
                    let insetTop = size.width * 0.0625
                    let insetBottom = size.height * 0.21
                    let photoRect = CGRect(x: insetX, y: insetTop,
                                           width: size.width - insetX * 2,
                                           height: size.height - insetTop - insetBottom)
                    UIColor(red: 0.34, green: 0.44, blue: 0.38, alpha: 1).setFill()
                    ctx.fill(photoRect)
                } else {
                    UIColor(red: 0.38, green: 0.48, blue: 0.42, alpha: 1).setFill()
                    ctx.fill(CGRect(origin: .zero, size: size))
                }
            }
        }

        let cases: [(String, UIImage, String, String)] = [
            ("home-revealed-portrait.png", makeSampleImage(size: CGSize(width: 900, height: 1200)), "寂静", "18:00 · 情绪 / EMOTION"),
            ("home-revealed-landscape.png", makeSampleImage(size: CGSize(width: 1200, height: 900)), "光影之间", "17:20 · 光影 / LIGHT"),
            ("home-revealed-polaroid.png", makeSampleImage(size: CGSize(width: 880, height: 1070), paperBorder: true), "无题", "16:45 · UNTITLED"),
            ("home-revealed-instax.png", makeSampleImage(size: CGSize(width: 540, height: 864), paperBorder: true), "归途", "19:10 · 故事 / NARRATIVE")
        ]

        for (filename, img, title, annotation) in cases {
            let preview = VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Luminous.").font(LuminousTypography.brand).foregroundStyle(LuminousTheme.ink)
                    Spacer()
                    Image(systemName: "slider.horizontal.3").font(.system(size: 19)).foregroundStyle(LuminousTheme.ink)
                }
                .padding(.bottom, 12)
                HStack(alignment: .lastTextBaseline, spacing: 12) {
                    Text("10").font(.system(size: 50, weight: .light, design: .serif)).foregroundStyle(LuminousTheme.ink)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("December")
                        Text("Thursday")
                    }
                    .font(LuminousTypography.supporting)
                    .foregroundStyle(LuminousTheme.muted)
                }
                Rectangle().fill(LuminousTheme.divider).frame(height: 1).padding(.vertical, 12)
                Text("TODAY'S FRAME / 今日作品")
                    .font(.system(size: 11, weight: .medium)).tracking(1.2)
                    .foregroundStyle(LuminousTheme.muted).padding(.bottom, 14)
                AdaptiveRevealedPhotoView(image: img, availableWidth: 345, maxHeight: 420)
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(title).font(.system(size: 26, weight: .regular, design: .serif)).foregroundStyle(LuminousTheme.ink)
                        Text(annotation).font(.footnote.monospacedDigit()).foregroundStyle(LuminousTheme.muted)
                    }
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.system(size: 16)).foregroundStyle(LuminousTheme.ink)
                }
                .padding(.top, 14)
                Rectangle().fill(LuminousTheme.divider).frame(height: 0.8).padding(.vertical, 14)
                Text("今天的世界，已被收藏。").font(LuminousTypography.supporting).foregroundStyle(LuminousTheme.muted)
            }
            .padding(24)
            .frame(width: 393, alignment: .leading)
            .background(LuminousTheme.paper)

            let renderer = ImageRenderer(content: preview)
            renderer.scale = 2.0
            let rendered = try XCTUnwrap(renderer.uiImage)
            let data = try XCTUnwrap(rendered.pngData())
            try data.write(to: outDir.appendingPathComponent(filename))
        }

        let pendingPreview = VStack(alignment: .leading, spacing: 0) {
            Text("PENDING REVEAL / 等待显影")
                .font(.system(size: 11, weight: .medium)).tracking(1.2)
                .foregroundStyle(LuminousTheme.muted).padding(.bottom, 14)
            TodayPhotoStage(
                state: .pendingReveal,
                statusKnown: true,
                imageData: nil,
                revealAt: Date(timeIntervalSince1970: 1_700_000_000)
            )
            .frame(width: 345, height: 230)
        }
        .padding(24)
        .frame(width: 393, alignment: .leading)
        .background(LuminousTheme.paper)

        let pendingRenderer = ImageRenderer(content: pendingPreview)
        pendingRenderer.scale = 2.0
        let pendingImage = try XCTUnwrap(pendingRenderer.uiImage)
        try XCTUnwrap(pendingImage.pngData()).write(to: outDir.appendingPathComponent("home-pending-reveal.png"))
    }

    func testMomentSummarySelectorPriorityAndOfflineFallbacks() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let validOrientation = CameraOrientationMetadata(
            azimuthDegrees: 281,
            elevationDegrees: 12,
            rollDegrees: 0,
            headingAccuracy: 10,
            referenceFrame: .trueNorth,
            sampledAt: now,
            isValid: true
        )
        let fullWeather = WeatherMetadata(
            status: .available,
            condition: "多云",
            symbolName: "cloud.sun",
            temperatureCelsius: 6,
            apparentTemperatureCelsius: 4,
            humidityPercent: 42,
            windSpeedMetersPerSecond: 3.2,
            windDirection: "西北",
            observationTime: now,
            fetchedAt: now,
            source: "Apple Weather"
        )
        let solar = SolarMetadata(
            azimuthDegrees: 238,
            elevationDegrees: 8,
            sunrise: now.addingTimeInterval(-36000),
            sunset: now.addingTimeInterval(2520),
            solarNoon: now.addingTimeInterval(-18000),
            lightPeriod: .goldenHour,
            minutesToSunriseOrSunset: 42,
            calculationVersion: 1,
            isCalculatedOnly: true
        )
        let lunar = LunarPhaseCalculator.calculate(date: now)
        let exif = CameraEXIFMetadata(
            focalLengthMM: 6.86,
            focalLength35mm: 24,
            aperture: 1.78,
            exposureTimeSeconds: 1.0 / 125.0,
            iso: 100,
            exposureBias: 0.0,
            flashFired: false,
            lensModel: "iPhone Main",
            cameraType: "iPhone"
        )

        // 1. Full metadata -> P1 direction, P2 weather, P3 lightPeriod
        let fullMoment = MomentMetadata(
            capturedAt: now,
            captureTimeSource: .shutterClaim,
            timeZoneIdentifier: "Asia/Shanghai",
            cameraOrientation: validOrientation,
            weather: fullWeather,
            solarPosition: solar,
            lunarPhase: lunar,
            cameraEXIF: exif
        )
        XCTAssertEqual(MomentSummarySelector.select(from: fullMoment).map(\.id), [.direction, .weather, .lightPeriod])

        // 2. Offline / no weather / no location -> P1 direction, P4 perspective, P5 lunarPhase
        let offlineMoment = MomentMetadata(
            capturedAt: now,
            captureTimeSource: .shutterClaim,
            timeZoneIdentifier: "Asia/Shanghai",
            cameraOrientation: validOrientation,
            weather: WeatherMetadata(status: .unavailable),
            solarPosition: nil,
            lunarPhase: lunar,
            cameraEXIF: exif
        )
        XCTAssertEqual(MomentSummarySelector.select(from: offlineMoment).map(\.id), [.direction, .perspective, .lunarPhase])

        // 3. Only EXIF -> P6 focalLength, P7 shutterSpeed, P8 iso
        let exifOnlyMoment = MomentMetadata(
            capturedAt: now,
            captureTimeSource: .exif,
            timeZoneIdentifier: "Asia/Shanghai",
            cameraEXIF: exif
        )
        XCTAssertEqual(MomentSummarySelector.select(from: exifOnlyMoment).map(\.id), [.focalLength, .shutterSpeed, .iso])

        // 4. Invalid direction (referenceFrame == .unavailable) -> direction skipped, perspective & lunar kept
        var invalidDir = validOrientation
        invalidDir.referenceFrame = .unavailable
        let twoItemMoment = MomentMetadata(
            capturedAt: now,
            captureTimeSource: .shutterClaim,
            timeZoneIdentifier: "Asia/Shanghai",
            cameraOrientation: invalidDir,
            lunarPhase: lunar
        )
        XCTAssertEqual(MomentSummarySelector.select(from: twoItemMoment).map(\.id), [.perspective, .lunarPhase])

        // 5. Single valid item -> returns 1 item
        let singleMoment = MomentMetadata(
            capturedAt: now,
            captureTimeSource: .shutterClaim,
            timeZoneIdentifier: "Asia/Shanghai",
            lunarPhase: lunar
        )
        XCTAssertEqual(MomentSummarySelector.select(from: singleMoment).map(\.id), [.lunarPhase])

        // 6. Empty metadata -> returns 0 items
        let emptyMoment = MomentMetadata(
            capturedAt: now,
            captureTimeSource: .artworkTimestamp,
            timeZoneIdentifier: "Asia/Shanghai"
        )
        XCTAssertTrue(MomentSummarySelector.select(from: emptyMoment).isEmpty)
    }

    @MainActor func testMomentSummaryAdaptiveOffscreenRendering() throws {
        let outDir = URL(fileURLWithPath: "/tmp/luminous-summary-previews")
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let orientation = CameraOrientationMetadata(
            azimuthDegrees: 281,
            elevationDegrees: 12,
            rollDegrees: 0,
            headingAccuracy: 10,
            referenceFrame: .trueNorth,
            sampledAt: now,
            isValid: true
        )
        let lunar = LunarPhaseCalculator.calculate(date: now)
        let weather = WeatherMetadata(
            status: .available,
            condition: "多云",
            symbolName: "cloud.sun",
            temperatureCelsius: 6
        )
        let solar = SolarMetadata(
            azimuthDegrees: 238,
            elevationDegrees: 8,
            sunrise: nil,
            sunset: nil,
            solarNoon: nil,
            lightPeriod: .goldenHour,
            minutesToSunriseOrSunset: nil,
            calculationVersion: 1,
            isCalculatedOnly: true
        )

        func renderBlock(filename: String, moment: MomentMetadata) throws {
            let items = MomentSummarySelector.select(from: moment)
            let view = VStack(alignment: .leading, spacing: 0) {
                if items.count >= 2 {
                    MomentSummaryView(items: items) { _ in }
                }
                if moment.hasAnyArchiveContent {
                    SettingsDivider(subtle: false)
                    HStack(spacing: 12) {
                        Image(systemName: "doc.text.magnifyingglass")
                            .font(.system(size: 16, weight: .light))
                            .foregroundStyle(LuminousTheme.forest)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("瞬间档案").font(.body).foregroundStyle(LuminousTheme.ink)
                            Text("MOMENT ARCHIVE").font(.system(size: 10, weight: .medium)).tracking(1.1)
                                .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                        }
                        Spacer(minLength: 8)
                        if items.count == 1, let only = items.first {
                            HStack(spacing: 5) {
                                MomentSummaryIconView(kind: only.icon, size: 16)
                                Text(only.valueText)
                                    .font(.subheadline.monospacedDigit())
                                    .foregroundStyle(LuminousTheme.ink)
                            }
                        }
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                    }
                    .frame(minHeight: 54)
                }
            }
            .padding(24)
            .frame(width: 393, alignment: .leading)
            .background(LuminousTheme.paper)

            let renderer = ImageRenderer(content: view)
            renderer.scale = 2.0
            let img = try XCTUnwrap(renderer.uiImage)
            try XCTUnwrap(img.pngData()).write(to: outDir.appendingPathComponent(filename))
        }

        try renderBlock(
            filename: "summary-3-items-full.png",
            moment: MomentMetadata(capturedAt: now, captureTimeSource: .shutterClaim, timeZoneIdentifier: "Asia/Shanghai", cameraOrientation: orientation, weather: weather, solarPosition: solar, lunarPhase: lunar)
        )
        try renderBlock(
            filename: "summary-3-items-offline.png",
            moment: MomentMetadata(capturedAt: now, captureTimeSource: .shutterClaim, timeZoneIdentifier: "Asia/Shanghai", cameraOrientation: orientation, weather: WeatherMetadata(status: .unavailable), solarPosition: nil, lunarPhase: lunar)
        )
        var invalidDir = orientation
        invalidDir.referenceFrame = .unavailable
        try renderBlock(
            filename: "summary-2-items.png",
            moment: MomentMetadata(capturedAt: now, captureTimeSource: .shutterClaim, timeZoneIdentifier: "Asia/Shanghai", cameraOrientation: invalidDir, lunarPhase: lunar)
        )
        try renderBlock(
            filename: "summary-1-item-merged.png",
            moment: MomentMetadata(capturedAt: now, captureTimeSource: .shutterClaim, timeZoneIdentifier: "Asia/Shanghai", lunarPhase: lunar)
        )
        try renderBlock(
            filename: "summary-0-items-archive-only.png",
            moment: MomentMetadata(capturedAt: now, captureTimeSource: .artworkTimestamp, timeZoneIdentifier: "Asia/Shanghai", location: LocationMetadata(city: "北京"))
        )
    }

    func testFilmStockPersistenceAndHistoricalSnapshotPreservation() async throws {
        let suite = "luminous.filmstock.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertEqual(CameraFilmPreset.loadSaved(defaults: defaults), .polaroid600)
        defaults.set("classic600", forKey: "selectedFilmStockPreset")
        XCTAssertEqual(CameraFilmPreset.loadSaved(defaults: defaults), .polaroid600)

        CameraFilmPreset.save(.polaroidSpectra, defaults: defaults)
        XCTAssertEqual(CameraFilmPreset.loadSaved(defaults: defaults), .polaroidSpectra)

        // Verify historical adjustments snapshot preserves exact parameters independent of catalog
        var customSnapshot = FilmProfileCatalog.sx70
        customSnapshot.saturation = 0.55
        let adj = ImageAdjustments(
            filmProfileID: customSnapshot.id,
            filmProfileVersion: customSnapshot.version,
            paperProfileID: customSnapshot.paperTemplate?.id,
            paperProfileVersion: customSnapshot.version,
            filmSeed: 777,
            developmentDurationSeconds: 60,
            renderedParametersSnapshot: customSnapshot
        )
        let source = UIGraphicsImageRenderer(size: CGSize(width: 240, height: 180)).jpegData(withCompressionQuality: 0.9) { ctx in
            UIColor(red: 0.25, green: 0.65, blue: 0.45, alpha: 1).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 240, height: 180))
        }
        let service = ImageProcessingService()
        let renderedCustom = try await service.render(original: source, adjustments: adj)
        let defaultAdj = CameraFilmPreset.polaroidSX70.adjustments
        let renderedDefault = try await service.render(original: source, adjustments: defaultAdj)
        XCTAssertNotEqual(renderedCustom, renderedDefault)
    }

    @MainActor func testCalendarGridMetricsAndThumbnailGeneration() async throws {
        // Verify 7-column layout metrics across small, medium, and large iPhone widths
        for width in [CGFloat(375), CGFloat(393), CGFloat(430)] {
            let m = CalendarGridMetrics.compute(containerWidth: width)
            let totalGridWidth = m.cellWidth * 7 + m.columnSpacing * 6
            XCTAssertLessThanOrEqual(totalGridWidth, width - LuminousSpacing.large * 2 + 0.01)
            XCTAssertGreaterThan(m.thumbnailSize, 20)
            XCTAssertLessThanOrEqual(m.thumbnailSize, m.cellWidth - 6 + 0.01)
            XCTAssertLessThanOrEqual(m.thumbnailSize, m.cellHeight - m.dateHeaderHeight - 6 + 0.01)
        }

        let source = FilmLabView.makeSamplePhotoData()
        let service = ImageProcessingService()
        for preset in [CameraFilmPreset.original, .polaroidSX70, .polaroid600, .polaroidSpectra, .polaroidType669] {
            let thumbData = try await service.renderCalendarThumbnail(
                original: source,
                adjustments: preset.adjustments,
                maxPixelSize: 240
            )
            let img = try XCTUnwrap(UIImage(data: thumbData))
            XCTAssertLessThanOrEqual(max(img.size.width, img.size.height), 241)
            if let template = preset.filmProfile?.paperTemplate {
                // Must be borderless imaging area, NOT full paper output dimensions
                XCTAssertNotEqual(Int(img.size.width), template.outputWidth)
                XCTAssertEqual(img.size.width / img.size.height, template.imageAspectRatio, accuracy: 0.03)
            }
        }

        // Verify fallback imaging extraction from pre-composited paper
        let fullPaper = try FilmEngine.shared.render(
            data: source,
            profile: FilmProfileCatalog.polaroid600,
            seed: 42,
            quality: .fullResolution(includePaper: true)
        )
        let extracted = ImageProcessingService.extractImagingArea(
            from: fullPaper,
            template: FilmProfileCatalog.classicPaper600
        )
        let extractedImg = try XCTUnwrap(extracted.flatMap(UIImage.init(data:)))
        XCTAssertEqual(Int(extractedImg.size.width), FilmProfileCatalog.classicPaper600.imageWidth)
        XCTAssertEqual(Int(extractedImg.size.height), FilmProfileCatalog.classicPaper600.imageHeight)
    }

    @MainActor func testCalendarMixedTypesOffscreenRendering() async throws {
        let outDir = URL(fileURLWithPath: "/tmp/luminous-calendar-previews")
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

        let service = ImageProcessingService()
        let baseData = FilmLabView.makeSamplePhotoData()
        let presets: [CameraFilmPreset] = [.original, .polaroidSX70, .polaroid600, .polaroidSpectra, .polaroidType669]
        var thumbs: [UIImage] = []
        for p in presets {
            let data = try await service.renderCalendarThumbnail(original: baseData, adjustments: p.adjustments, maxPixelSize: 240)
            thumbs.append(try XCTUnwrap(UIImage(data: data)))
        }

        for (label, width) in [("se", CGFloat(375)), ("promax", CGFloat(430))] {
            let metrics = CalendarGridMetrics.compute(containerWidth: width)
            let row1 = HStack(spacing: metrics.columnSpacing) {
                ForEach(0..<7, id: \.self) { col in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(col + 10)")
                            .font(LuminousTypography.eyebrow.monospacedDigit())
                            .foregroundStyle(LuminousTheme.ink)
                            .frame(height: metrics.dateHeaderHeight, alignment: .leading)
                            .padding(.horizontal, 4)
                            .padding(.top, 2)

                        Group {
                            if col < thumbs.count {
                                Image(uiImage: thumbs[col])
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: metrics.thumbnailSize, height: metrics.thumbnailSize)
                                    .clipShape(RoundedRectangle(cornerRadius: 3))
                            } else if col == 5 {
                                Image(systemName: "film")
                                    .font(.system(size: 13, weight: .light))
                                    .foregroundStyle(LuminousTheme.muted)
                            } else {
                                Color.clear
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                        .padding(.bottom, 2)
                    }
                    .frame(width: metrics.cellWidth, height: metrics.cellHeight)
                    .background(RoundedRectangle(cornerRadius: 8).fill(LuminousTheme.moss))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
            .padding(.horizontal, LuminousSpacing.large)
            .padding(.vertical, 16)
            .frame(width: width)
            .background(LuminousTheme.paper)

            let renderer = ImageRenderer(content: row1)
            renderer.scale = 2.0
            let rendered = try XCTUnwrap(renderer.uiImage)
            try XCTUnwrap(rendered.pngData()).write(to: outDir.appendingPathComponent("calendar-mixed-\(label).png"))
        }
    }

    func testPerformanceExample() throws {
        // This is an example of a performance test case.
        self.measure {
            // Put the code you want to measure the time of here.
        }
    }

}
