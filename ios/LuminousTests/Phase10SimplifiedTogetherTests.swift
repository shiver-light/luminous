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
}
