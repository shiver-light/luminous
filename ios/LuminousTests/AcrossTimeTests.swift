import SwiftData
import UIKit
import XCTest
@testable import Luminous

@MainActor
final class AcrossTimeTests: XCTestCase {
    func testPairedPromptCatalogsCompleteAndValid() {
        let halfFrames = PairedPromptRepository.shared.prompts(for: .halfFrame)
        let doubleExposures = PairedPromptRepository.shared.prompts(for: .doubleExposure)

        XCTAssertEqual(halfFrames.count, 100)
        XCTAssertEqual(doubleExposures.count, 100)
        XCTAssertEqual(Set(halfFrames.map(\.id)).count, 100)
        XCTAssertEqual(Set(doubleExposures.map(\.id)).count, 100)

        for prompt in halfFrames + doubleExposures {
            XCTAssertFalse(prompt.title.isEmpty)
            XCTAssertFalse(prompt.englishTitle.isEmpty)
            XCTAssertFalse(prompt.firstPrompt.isEmpty)
            XCTAssertFalse(prompt.secondPrompt.isEmpty)
            XCTAssertGreaterThan(prompt.visualSeed, 0)
        }
    }

    func testAcrossTimeStateMachineAndTimeExceptionReset() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(
            for: DailyPrompt.self, ShutterRecord.self, Artwork.self, AcrossTimeWorkRecord.self,
            configurations: config
        )
        let coordinator = AcrossTimeCoordinator(context: container.mainContext)

        let day1 = "2026-12-15"
        let day2 = "2026-12-16"
        let day0 = "2026-12-14"
        let next = AcrossTimeCoordinator.nextDayKey(after: day1)
        XCTAssertEqual(next, day2)

        let firstCapture = CaptureRecordSnapshot(
            captureID: "c1",
            workID: "w1",
            frameIndex: 1,
            capturedAt: Date(timeIntervalSince1970: 1_765_776_000),
            effectiveDayID: day1,
            timeZoneIdentifier: "Asia/Shanghai",
            sourceImageName: "c1.jpg",
            thumbnailName: "c1_t.jpg",
            revealAt: Date(timeIntervalSince1970: 1_765_800_000)
        )
        let work = AcrossTimeWork(
            workID: "w1",
            format: .halfFrame,
            state: .waitingForSecond,
            createdAt: firstCapture.capturedAt,
            updatedAt: firstCapture.capturedAt,
            firstCapture: firstCapture,
            secondCapture: nil,
            firstCaptureDate: day1,
            secondCaptureDate: nil,
            earliestSecondCaptureDate: day2,
            intervalType: .nextDay,
            pairedPromptSnapshot: PairedPromptRepository.shared.prompts(for: .halfFrame).first,
            inspirationModeRaw: "serendipity",
            filmProfileID: "polaroid_sx70",
            paperProfileID: "polaroid_sx70",
            filmSeed: 42
        )
        try coordinator.save(work: work)

        // Same day or clock rollback cannot unlock second frame.
        XCTAssertEqual(try coordinator.activePendingWork(todayKey: day1)?.state, .waitingForSecond)
        XCTAssertEqual(try coordinator.activePendingWork(todayKey: day0)?.state, .waitingForSecond)

        // Next day or missed day unlocks second frame.
        XCTAssertEqual(try coordinator.activePendingWork(todayKey: day2)?.state, .readyForSecond)
        XCTAssertEqual(try coordinator.activePendingWork(todayKey: "2026-12-20")?.state, .readyForSecond)

        // Day 2 completion & Day 2 Time Exception reset reverts back to readyForSecond.
        let secondCapture = CaptureRecordSnapshot(
            captureID: "c2",
            workID: "w1",
            frameIndex: 2,
            capturedAt: Date(timeIntervalSince1970: 1_765_862_400),
            effectiveDayID: day2,
            timeZoneIdentifier: "Asia/Shanghai",
            sourceImageName: "c2.jpg",
            thumbnailName: "c2_t.jpg",
            revealAt: Date(timeIntervalSince1970: 1_765_886_400)
        )
        var completed = work
        completed.secondCapture = secondCapture
        completed.secondCaptureDate = day2
        completed.state = .completed
        completed.finalRevealAt = max(firstCapture.revealAt, secondCapture.revealAt)
        completed.finalImageName = "final_w1.jpg"
        try coordinator.save(work: completed)

        XCTAssertEqual(completed.finalRevealAt, secondCapture.revealAt)

        try coordinator.handleDayReset(dayKey: day2)
        let reverted = try coordinator.work(forID: "w1")
        XCTAssertEqual(reverted?.state, .readyForSecond)
        XCTAssertNil(reverted?.secondCapture)
        XCTAssertNotNil(reverted?.firstCapture)

        // Day 1 Time Exception reset removes unfinished work.
        try coordinator.handleDayReset(dayKey: day1)
        XCTAssertNil(try coordinator.work(forID: "w1"))
    }

    func testHalfFrameAndDoubleExposureRendering() throws {
        let firstData = makeSolidJpeg(color: UIColor(red: 0.18, green: 0.35, blue: 0.48, alpha: 1.0), size: CGSize(width: 900, height: 1200))
        let secondData = makeSolidJpeg(color: UIColor(red: 0.85, green: 0.58, blue: 0.25, alpha: 1.0), size: CGSize(width: 900, height: 1200))
        let profile = FilmProfileCatalog.profile(id: "polaroid_sx70")

        let unfinished = try HalfFrameRenderer.render(
            firstData: firstData,
            secondData: nil,
            profile: profile,
            firstSeed: 101,
            secondSeed: 102,
            firstDateLabel: "DEC 15",
            secondDateLabel: nil,
            isFullResolution: false
        )
        let unfinishedImg = try XCTUnwrap(UIImage(data: unfinished))
        XCTAssertGreaterThan(unfinishedImg.size.width, unfinishedImg.size.height)

        let completed = try HalfFrameRenderer.render(
            firstData: firstData,
            secondData: secondData,
            profile: profile,
            firstSeed: 101,
            secondSeed: 102,
            firstDateLabel: "DEC 15",
            secondDateLabel: "DEC 16",
            isFullResolution: false
        )
        let completedImg = try XCTUnwrap(UIImage(data: completed))
        XCTAssertGreaterThan(completedImg.size.width, completedImg.size.height)

        let doubleScreen = try DoubleExposureRenderer.render(
            firstData: firstData,
            secondData: secondData,
            profile: profile,
            seed: 202,
            blendMode: .screen,
            isFullResolution: false
        )
        XCTAssertNotNil(UIImage(data: doubleScreen))

        let doubleLighten = try DoubleExposureRenderer.render(
            firstData: firstData,
            secondData: secondData,
            profile: profile,
            seed: 202,
            blendMode: .lighten,
            isFullResolution: false
        )
        XCTAssertNotNil(UIImage(data: doubleLighten))

        let doubleExposureBlend = try DoubleExposureRenderer.render(
            firstData: firstData,
            secondData: secondData,
            profile: profile,
            seed: 202,
            blendMode: .exposureBlend,
            isFullResolution: false
        )
        XCTAssertNotNil(UIImage(data: doubleExposureBlend))

        let artifactDir = URL(fileURLWithPath: "/Users/raymond/.gemini/antigravity-cli/brain/c711e955-1196-40ed-8b13-b0f518db494b")
        if FileManager.default.fileExists(atPath: artifactDir.path) {
            try? unfinished.write(to: artifactDir.appendingPathComponent("across_time_half_frame_unfinished.jpg"))
            try? completed.write(to: artifactDir.appendingPathComponent("across_time_half_frame_completed.jpg"))
            try? doubleScreen.write(to: artifactDir.appendingPathComponent("across_time_double_screen.jpg"))
            try? doubleLighten.write(to: artifactDir.appendingPathComponent("across_time_double_lighten.jpg"))
            try? doubleExposureBlend.write(to: artifactDir.appendingPathComponent("across_time_double_blend.jpg"))
        }
    }

    private func makeSolidJpeg(color: UIColor, size: CGSize) -> Data {
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { ctx in
            color.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            UIColor.white.withAlphaComponent(0.35).setFill()
            ctx.fill(CGRect(x: size.width * 0.25, y: size.height * 0.25, width: size.width * 0.5, height: size.height * 0.5))
        }
        return image.jpegData(compressionQuality: 0.92)!
    }
}
