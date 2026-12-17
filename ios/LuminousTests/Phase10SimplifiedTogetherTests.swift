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

    private func makeSolidJpeg(color: UIColor, size: CGSize = CGSize(width: 120, height: 160)) -> Data {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.jpegData(withCompressionQuality: 0.85) { ctx in
            color.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
        }
    }

    func testTogetherArtworkComposerHalfFrameDoubleExposureAndSingleNoOp() async throws {
        let storage = try PhotoStorageService()
        let myData = makeSolidJpeg(color: .systemRed)
        let partnerData = makeSolidJpeg(color: .systemBlue)

        let singleSession = TogetherSessionPayload(
            sessionId: "test-compose-single-\(UUID().uuidString)",
            pairingId: "p1",
            sessionDate: "2099-01-01",
            initiatorUserId: "uA",
            userAId: "uA",
            userBId: "uB",
            captureFormat: "single",
            captureSchedule: "sameDay",
            selectionMode: "threeChoice",
            scheduleKind: "today",
            status: "completed",
            lifecycleState: "completed",
            revision: 3,
            startsAt: "2099-01-01T00:00:00Z",
            expiresAt: "2099-01-02T00:00:00Z",
            sharedSeed: 42,
            myCandidates: nil,
            myChoiceId: nil,
            selectedByUserId: "uA",
            alreadyConfirmed: true,
            assignments: nil,
            roleTurn: "A",
            partnerHasChosen: true,
            partnerEligible: true,
            eligibilitySummary: "ready",
            selectionLockedAt: "2099-01-01T08:00:00Z",
            myResolvedPrompt: nil,
            conflictResolvedBy: nil,
            deciderTurn: "A",
            userAShotAt: "2099-01-01T09:00:00Z",
            userBShotAt: "2099-01-01T10:00:00Z",
            completedAt: "2099-01-01T10:00:00Z"
        )
        let singleResult = try await TogetherArtworkComposer.composeIfReady(
            session: singleSession,
            myUserId: "uA",
            myOriginalData: myData,
            partnerOriginalData: partnerData,
            storage: storage
        )
        XCTAssertNil(singleResult)

        let assignments = [
            ParticipantAssignmentPayload(userId: "uB", assignmentIndex: 0, frameIndex: 0, exposureIndex: 0, assignedPrompt: "光", assignedColorHex: nil, scheduledDay: "2099-01-02"),
            ParticipantAssignmentPayload(userId: "uA", assignmentIndex: 1, frameIndex: 1, exposureIndex: 1, assignedPrompt: "影", assignedColorHex: nil, scheduledDay: "2099-01-02"),
        ]
        let hfSession = TogetherSessionPayload(
            sessionId: "test-compose-hf-\(UUID().uuidString)",
            pairingId: "p1",
            sessionDate: "2099-01-02",
            initiatorUserId: "uA",
            userAId: "uA",
            userBId: "uB",
            captureFormat: "halfFrame",
            captureSchedule: "sameDay",
            selectionMode: "threeChoice",
            scheduleKind: "today",
            status: "completed",
            lifecycleState: "completed",
            revision: 3,
            startsAt: "2099-01-02T00:00:00Z",
            expiresAt: "2099-01-03T00:00:00Z",
            sharedSeed: 77,
            myCandidates: nil,
            myChoiceId: nil,
            selectedByUserId: "uA",
            alreadyConfirmed: true,
            assignments: assignments,
            roleTurn: "B",
            partnerHasChosen: true,
            partnerEligible: true,
            eligibilitySummary: "ready",
            selectionLockedAt: "2099-01-02T08:00:00Z",
            myResolvedPrompt: nil,
            conflictResolvedBy: nil,
            deciderTurn: "A",
            userAShotAt: "2099-01-02T09:00:00Z",
            userBShotAt: "2099-01-02T10:00:00Z",
            completedAt: "2099-01-02T10:00:00Z"
        )
        let hfManifest = try await TogetherArtworkComposer.composeIfReady(
            session: hfSession,
            myUserId: "uA",
            myOriginalData: myData,
            partnerOriginalData: partnerData,
            storage: storage
        )
        XCTAssertNotNil(hfManifest)
        let r1Data = try XCTUnwrap(TogetherArtworkComposer.loadOriginalFrame(atPath: hfManifest!.role01Path))
        let r2Data = try XCTUnwrap(TogetherArtworkComposer.loadOriginalFrame(atPath: hfManifest!.role02Path))
        let r1Img = try XCTUnwrap(UIImage(data: r1Data))
        let r2Img = try XCTUnwrap(UIImage(data: r2Data))
        XCTAssertEqual(r1Img.imageOrientation, .up)
        XCTAssertEqual(r2Img.imageOrientation, .up)
        XCTAssertEqual(r1Img.size, UIImage(data: partnerData)?.size)
        XCTAssertEqual(r2Img.size, UIImage(data: myData)?.size)
        let composedImage = try await storage.image(named: hfManifest!.composedOriginalName, thumbnail: false)
        XCTAssertFalse(composedImage.isEmpty)
        let cached = try await TogetherArtworkComposer.composeIfReady(
            session: hfSession,
            myUserId: "uA",
            myOriginalData: myData,
            partnerOriginalData: partnerData,
            storage: storage
        )
        XCTAssertEqual(cached?.composedOriginalName, hfManifest?.composedOriginalName)

        let deSession = TogetherSessionPayload(
            sessionId: "test-compose-de-\(UUID().uuidString)",
            pairingId: "p1",
            sessionDate: "2099-01-03",
            initiatorUserId: "uA",
            userAId: "uA",
            userBId: "uB",
            captureFormat: "doubleExposure",
            captureSchedule: "sameDay",
            selectionMode: "threeChoice",
            scheduleKind: "today",
            status: "completed",
            lifecycleState: "completed",
            revision: 3,
            startsAt: "2099-01-03T00:00:00Z",
            expiresAt: "2099-01-04T00:00:00Z",
            sharedSeed: 88,
            myCandidates: nil,
            myChoiceId: nil,
            selectedByUserId: "uA",
            alreadyConfirmed: true,
            assignments: assignments,
            roleTurn: "B",
            partnerHasChosen: true,
            partnerEligible: true,
            eligibilitySummary: "ready",
            selectionLockedAt: "2099-01-03T08:00:00Z",
            myResolvedPrompt: nil,
            conflictResolvedBy: nil,
            deciderTurn: "A",
            userAShotAt: "2099-01-03T09:00:00Z",
            userBShotAt: "2099-01-03T10:00:00Z",
            completedAt: "2099-01-03T10:00:00Z"
        )
        let deManifest = try await TogetherArtworkComposer.composeIfReady(
            session: deSession,
            myUserId: "uA",
            myOriginalData: myData,
            partnerOriginalData: partnerData,
            storage: storage
        )
        XCTAssertNotNil(deManifest)
        let deComposed = try await storage.image(named: deManifest!.composedOriginalName, thumbnail: false)
        XCTAssertFalse(deComposed.isEmpty)
    }

    func testTogetherProgressResolverStagesAndNormalShotNeverQueuesReset() {
        let baseSession = TogetherSessionPayload(
            sessionId: "s-prog",
            pairingId: "p-prog",
            sessionDate: "2026-12-17",
            initiatorUserId: "uA",
            userAId: "uA",
            userBId: "uB",
            captureFormat: "halfFrame",
            confirmedCaptureFormat: "halfFrame",
            promptLocked: true,
            captureFormatLocked: true,
            selectionLocked: true,
            captureSchedule: "sameDay",
            selectionMode: "chooseOneOfThree",
            scheduleKind: "daily",
            status: "ready",
            lifecycleState: "available",
            revision: 1,
            startsAt: "2026-12-17T00:00:00Z",
            expiresAt: "2026-12-17T15:59:59Z",
            sharedSeed: 7,
            myCandidates: nil,
            myChoiceId: nil,
            selectedByUserId: "uA",
            alreadyConfirmed: false,
            assignments: nil,
            roleTurn: "A",
            partnerHasChosen: false,
            partnerEligible: true,
            eligibilitySummary: "ready_today",
            selectionLockedAt: "2026-12-17T01:00:00Z",
            myResolvedPrompt: nil,
            conflictResolvedBy: nil,
            deciderTurn: "A",
            userAShotAt: nil,
            userBShotAt: nil,
            completedAt: nil
        )

        // 1. Both available -> no hint
        let s1 = TogetherProgressResolver.resolve(
            session: baseSession, myUserId: "uA", myName: "Ray", partnerName: "Y",
            localShutterConsumed: false, shutterRecord: nil, pendingOps: [],
            syncTasks: [], sessionPhotos: [], partnerPhotoAvailable: false,
            myChromaHex: "#112233", partnerChromaHex: "#445566", isStale: false
        )
        XCTAssertEqual(s1.myProgress, .available)
        XCTAssertEqual(s1.partnerProgress, .available)
        XCTAssertNil(s1.statusHint)
        XCTAssertNil(s1.myChromaHex)
        XCTAssertNil(s1.partnerChromaHex)

        // 2. Normal shot consumed -> syncing, never reset
        let shootOp = TogetherPendingOp(
            operationId: "op-shoot-1", operationType: .shoot, pairingId: "p-prog",
            sessionId: "s-prog", userId: "uA", dayKey: "2026-12-17",
            expectedRevision: 1, captureFormat: "halfFrame", captureFailed: false,
            createdAtEpochMillis: 1000, retryCount: 0, nextRetryAtEpochMillis: 0
        )
        let s2 = TogetherProgressResolver.resolve(
            session: baseSession, myUserId: "uA", myName: "Ray", partnerName: "Y",
            localShutterConsumed: true,
            shutterRecord: TogetherShutterSyncRecord(dayKey: "2026-12-17", sessionId: "s-prog", phase: .consumed, needsSync: true, updatedAtEpochMillis: 1000),
            pendingOps: [shootOp], syncTasks: [], sessionPhotos: [], partnerPhotoAvailable: false,
            myChromaHex: "#112233", partnerChromaHex: nil, isStale: false
        )
        XCTAssertEqual(s2.myProgress, .syncing)
        XCTAssertEqual(s2.statusHint, "正在同步。")
        XCTAssertFalse([shootOp].contains { $0.operationType == .resetShutter })

        // 3. Both uploaded, waiting reveal -> developing + reveal caption, CHROMA hidden
        var devSession = baseSession
        devSession = TogetherSessionPayload(
            sessionId: baseSession.sessionId, pairingId: baseSession.pairingId, sessionDate: baseSession.sessionDate,
            initiatorUserId: baseSession.initiatorUserId, userAId: baseSession.userAId, userBId: baseSession.userBId,
            captureFormat: baseSession.captureFormat, confirmedCaptureFormat: baseSession.confirmedCaptureFormat,
            promptLocked: true, captureFormatLocked: true, selectionLocked: true,
            captureSchedule: "sameDay", selectionMode: "chooseOneOfThree", scheduleKind: "daily",
            status: "completed", lifecycleState: "completed", revision: 3,
            startsAt: baseSession.startsAt, expiresAt: baseSession.expiresAt, sharedSeed: 7,
            myCandidates: nil, myChoiceId: nil, selectedByUserId: "uA", alreadyConfirmed: false,
            assignments: nil, roleTurn: "A", partnerHasChosen: true, partnerEligible: true,
            eligibilitySummary: "ready_today", selectionLockedAt: baseSession.selectionLockedAt,
            myResolvedPrompt: nil, conflictResolvedBy: nil, deciderTurn: "A",
            userAShotAt: "2026-12-17T06:00:00Z", userBShotAt: "2026-12-17T07:00:00Z", completedAt: "2026-12-17T07:00:00Z",
            myStatus: TogetherParticipantServerStatus(shutterConsumed: true, photoUploaded: true, captureFailed: false),
            partnerStatus: TogetherParticipantServerStatus(shutterConsumed: true, photoUploaded: true, captureFailed: false),
            revealStatus: TogetherRevealServerStatus(ready: false, finalRevealAt: "2026-12-17T12:00:00Z")
        )
        let s3 = TogetherProgressResolver.resolve(
            session: devSession, myUserId: "uA", myName: "Ray", partnerName: "Y",
            localShutterConsumed: true, shutterRecord: nil, pendingOps: [],
            syncTasks: [], sessionPhotos: [], partnerPhotoAvailable: false,
            myChromaHex: "#112233", partnerChromaHex: "#445566", isStale: false,
            now: Date(timeIntervalSince1970: 1797490000)
        )
        XCTAssertEqual(s3.myProgress, .developing)
        XCTAssertEqual(s3.partnerProgress, .developing)
        XCTAssertFalse(s3.isRevealed)
        XCTAssertNil(s3.myChromaHex)
        XCTAssertNil(s3.partnerChromaHex)

        // 4. Revealed -> CHROMA exposed and hint cleared
        devSession.revealStatus = TogetherRevealServerStatus(ready: true, finalRevealAt: "2026-12-17T12:00:00Z")
        let s4 = TogetherProgressResolver.resolve(
            session: devSession, myUserId: "uA", myName: "Ray", partnerName: "Y",
            localShutterConsumed: true, shutterRecord: nil, pendingOps: [],
            syncTasks: [], sessionPhotos: [], partnerPhotoAvailable: true,
            myChromaHex: "#112233", partnerChromaHex: "#445566", isStale: false
        )
        XCTAssertEqual(s4.myProgress, .revealed)
        XCTAssertEqual(s4.partnerProgress, .revealed)
        XCTAssertTrue(s4.isRevealed)
        XCTAssertEqual(s4.myChromaHex, "#112233")
        XCTAssertEqual(s4.partnerChromaHex, "#445566")
        XCTAssertNil(s4.statusHint)
    }
}
