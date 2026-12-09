//
//  LuminousTests.swift
//  LuminousTests
//
//  Created by raymond on 2026/12/8.
//

import XCTest
import SwiftData
import UIKit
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
        let service = PromptService(context: container.mainContext, clock: clock, prompts: prompts)
        let first = try service.today()
        XCTAssertEqual(try service.today().prompt, first.prompt)
        let restarted = PromptService(context: container.mainContext, clock: clock, prompts: prompts)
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
        let service = PromptService(context: container.mainContext, clock: clock, prompts: prompts)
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

    func testPerformanceExample() throws {
        // This is an example of a performance test case.
        self.measure {
            // Put the code you want to measure the time of here.
        }
    }

}
