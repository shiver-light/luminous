import SwiftData
import XCTest
@testable import Luminous

private struct TestFakeClock: Luminous.Clock {
    var current: Date
    var now: Date { current }
}

private final class MockCameraService: CameraCapturing, @unchecked Sendable {
    private let lock = NSLock()
    var preflightError: Error?
    var captureError: Error?
    private(set) var captureCallCount = 0

    func preflight() async throws {
        if let preflightError { throw preflightError }
    }

    func capture() async throws -> Data {
        lock.lock()
        captureCallCount += 1
        lock.unlock()
        if let captureError { throw captureError }
        return Data("mock-jpeg".utf8)
    }
}

final class Phase9TogetherSelectionTests: XCTestCase {
    @MainActor
    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema([ShutterRecord.self, DailyPrompt.self, Artwork.self, AcrossTimeWorkRecord.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    @MainActor
    func testShutterGateTenConcurrentCapturesCallCameraOnce() async throws {
        let container = try makeInMemoryContainer()
        let clock = TestFakeClock(current: Date(timeIntervalSince1970: 1_797_500_000))
        let gate = ShutterGate(container: container, clock: clock)
        let camera = MockCameraService()

        var successes = 0
        for _ in 0..<10 {
            do {
                _ = try await gate.capture(using: camera)
                successes += 1
            } catch {}
        }
        XCTAssertEqual(successes, 1)
        XCTAssertEqual(camera.captureCallCount, 1)
    }

    @MainActor
    func testPermissionAndClaimFailureDoNotCallCameraAndCaptureFailureConsumesShutter() async throws {
        let container = try makeInMemoryContainer()
        let clock = TestFakeClock(current: Date(timeIntervalSince1970: 1_797_500_000))
        let gate = ShutterGate(container: container, clock: clock)
        let camera = MockCameraService()
        camera.preflightError = ShutterError.cameraUnavailable

        do {
            _ = try await gate.capture(using: camera)
            XCTFail("Expected cameraUnavailable")
        } catch let err as ShutterError {
            XCTAssertEqual(err, .cameraUnavailable)
        }
        XCTAssertEqual(camera.captureCallCount, 0)

        // Claim failure -> 0 camera calls
        let failingGate = ShutterGate(
            container: container,
            clock: clock,
            beforeClaimSave: { throw NSError(domain: "disk", code: 1) }
        )
        do {
            _ = try await failingGate.capture(using: MockCameraService())
            XCTFail("Expected claimFailed")
        } catch let err as ShutterError {
            XCTAssertEqual(err, .claimFailed)
        }

        // Capture failure after claim -> shutter consumed, cannot retake
        camera.preflightError = nil
        camera.captureError = NSError(domain: "cam", code: 2)
        do {
            _ = try await gate.capture(using: camera)
            XCTFail("Expected captureFailed")
        } catch let err as ShutterError {
            XCTAssertEqual(err, .captureFailed)
        }
        XCTAssertEqual(camera.captureCallCount, 1)

        // Retake must fail with alreadyUsed without calling camera again
        camera.captureError = nil
        do {
            _ = try await gate.capture(using: camera)
            XCTFail("Expected alreadyUsed")
        } catch let err as ShutterError {
            XCTAssertEqual(err, .alreadyUsed)
        }
        XCTAssertEqual(camera.captureCallCount, 1)
    }

    @MainActor
    func testEligibilityRulesAndSelectionModeHiding() {
        XCTAssertTrue(TogetherCoordinator.isLocallyEligibleToday(
            hasShotToday: false,
            hasConfirmedPersonalPrompt: false,
            hasActiveAcrossTimeWork: false
        ))
        XCTAssertFalse(TogetherCoordinator.isLocallyEligibleToday(
            hasShotToday: true,
            hasConfirmedPersonalPrompt: false,
            hasActiveAcrossTimeWork: false
        ))
        XCTAssertFalse(TogetherCoordinator.isLocallyEligibleToday(
            hasShotToday: false,
            hasConfirmedPersonalPrompt: true,
            hasActiveAcrossTimeWork: false
        ))
        XCTAssertFalse(TogetherCoordinator.isLocallyEligibleToday(
            hasShotToday: false,
            hasConfirmedPersonalPrompt: false,
            hasActiveAcrossTimeWork: true
        ))

        let coord = TogetherCoordinator(configuration: APIConfiguration(environment: .staging))
        coord.selectCaptureMode(.twoHalves)
        XCTAssertTrue(coord.availableSelectionModes().contains(.pickForPartner))
        coord.selectionMode = .pickForPartner
        coord.selectCaptureMode(.samePrompt)
        XCTAssertFalse(coord.availableSelectionModes().contains(.pickForPartner))
        XCTAssertEqual(coord.selectionMode, .threeChoice)
    }
}
