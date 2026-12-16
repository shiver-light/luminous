import XCTest
@testable import Luminous

final class Phase10SimplifiedTogetherTests: XCTestCase {
    func testPromptAssignmentResolverNormalDualColorDualPromptAndRotation() {
        let dualPrompt = TogetherPromptCandidate(
            promptId: "sh_dual_04",
            promptTitle: "光影",
            englishTitle: "LIGHT AND SHADOW",
            promptType: "paired",
            visualSeed: 100,
            catalogVersion: "1.0",
            fromLabel: nil,
            colorHexA: nil,
            colorHexB: nil,
            firstPrompt: "光",
            secondPrompt: "影"
        )
        let assignA = PromptAssignmentResolver.resolve(
            candidate: dualPrompt,
            schedule: .acrossDays,
            userAId: "uA",
            userBId: "uB",
            currentUserId: "uA",
            roleTurn: "A"
        )
        let assignB = PromptAssignmentResolver.resolve(
            candidate: dualPrompt,
            schedule: .acrossDays,
            userAId: "uA",
            userBId: "uB",
            currentUserId: "uB",
            roleTurn: "A"
        )
        XCTAssertEqual(assignA.myPrompt, "光")
        XCTAssertEqual(assignB.myPrompt, "影")
        XCTAssertEqual(assignA.myFrameIndex, 0)
        XCTAssertEqual(assignB.myFrameIndex, 1)
        XCTAssertEqual(assignA.myScheduledDay, "TODAY")
        XCTAssertEqual(assignB.myScheduledDay, "TOMORROW")

        // After roleTurn rotates A -> B, B gets firstPrompt (0) and A gets secondPrompt (1)
        let rotatedA = PromptAssignmentResolver.resolve(
            candidate: dualPrompt,
            schedule: .sameDay,
            userAId: "uA",
            userBId: "uB",
            currentUserId: "uA",
            roleTurn: "B"
        )
        XCTAssertEqual(rotatedA.myPrompt, "影")
        XCTAssertEqual(rotatedA.myFrameIndex, 1)

        // Dual color keeps both true hex values and emphasizes current user's side
        let colorPair = TogetherPromptCandidate(
            promptId: "sh_pair_03",
            promptTitle: "冷暖",
            englishTitle: "WARM AND COOL",
            promptType: "colorPair",
            visualSeed: 200,
            catalogVersion: "1.0",
            fromLabel: nil,
            colorHexA: "#D68B50",
            colorHexB: "#394762",
            firstPrompt: "暖橙",
            secondPrompt: "深蓝"
        )
        let colorA = PromptAssignmentResolver.resolve(
            candidate: colorPair,
            schedule: .sameDay,
            userAId: "uA",
            userBId: "uB",
            currentUserId: "uA",
            roleTurn: "A"
        )
        XCTAssertEqual(colorA.myColorHex, "#D68B50")
        XCTAssertEqual(colorA.partnerColorHex, "#394762")
        XCTAssertEqual(colorA.emphasizedHalf, 0)
    }

    @MainActor
    func testSamePromptForcesSameDaySchedule() {
        let coord = TogetherCoordinator(configuration: APIConfiguration(environment: .staging))
        coord.selectCaptureMode(.twoHalves)
        coord.selectCaptureSchedule(.acrossDays)
        XCTAssertEqual(coord.captureSchedule, .acrossDays)

        coord.selectCaptureMode(.samePrompt)
        XCTAssertEqual(coord.captureSchedule, .sameDay)
    }

    func testStrictNoStringSplitAndCaptureContextSnapshotRoundTrip() throws {
        let nonDual = TogetherPromptCandidate(
            promptId: "poetry-099",
            promptTitle: "风与树梢",
            englishTitle: "WIND AND TREETOPS",
            promptType: "poetry",
            visualSeed: 12,
            catalogVersion: "1",
            fromLabel: nil,
            colorHexA: nil,
            colorHexB: nil,
            firstPrompt: nil,
            secondPrompt: nil
        )
        let assignA = PromptAssignmentResolver.resolve(
            candidate: nonDual,
            schedule: .sameDay,
            userAId: "uA",
            userBId: "uB",
            currentUserId: "uA",
            roleTurn: "A"
        )
        let assignB = PromptAssignmentResolver.resolve(
            candidate: nonDual,
            schedule: .sameDay,
            userAId: "uA",
            userBId: "uB",
            currentUserId: "uB",
            roleTurn: "A"
        )
        XCTAssertEqual(assignA.myPrompt, "风与树梢")
        XCTAssertEqual(assignB.myPrompt, "风与树梢")

        let now = Date(timeIntervalSince1970: 1_765_880_000)
        let snap = CaptureContextSnapshot(
            dayKey: "2026-12-16",
            scope: "together",
            promptId: "half_light_001",
            promptTitle: "光影",
            englishTitle: "LIGHT AND SHADOW",
            promptType: "light",
            catalogVersion: "1",
            visualSeed: 632824,
            firstPrompt: "光",
            secondPrompt: "影",
            colorHexA: nil,
            colorHexB: nil,
            captureFormat: "halfFrame",
            captureSchedule: "sameDay",
            inspirationMode: "chooseOneOfThree",
            pairingId: "pair-1",
            sessionId: "sess-1",
            assignmentIndex: 0,
            assignedPrompt: "光",
            assignedColor: nil,
            frameIndex: 0,
            exposureIndex: 0,
            capturedAt: now,
            personalRevealAt: now
        )
        let encoded = try JSONEncoder().encode(snap)
        let decoded = try JSONDecoder().decode(CaptureContextSnapshot.self, from: encoded)
        XCTAssertEqual(decoded, snap)
    }

    @MainActor
    func testDraftAndConfirmedCaptureFormatLocking() {
        let coord = TogetherCoordinator(configuration: APIConfiguration(environment: .staging))
        coord.selectCaptureMode(.twoHalves)
        XCTAssertEqual(coord.draftCaptureFormat, .twoHalves)
        XCTAssertEqual(coord.effectiveCaptureFormat, .twoHalves)
        XCTAssertFalse(coord.isCaptureFormatLocked)
    }
}
