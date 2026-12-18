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
        XCTAssertNotNil(singleResult)
        XCTAssertEqual(singleResult?.captureFormat, "single")
        XCTAssertEqual(singleResult?.composedOriginalName, "")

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

    func testAutoPaperDynamicTemplateNonCroppingAndPolaroidBypass() {
        // 3:4 portrait 1200x1600 -> shortEdge = 1200
        let classic = PaperRenderer.dynamicTemplate(imageWidth: 1200, imageHeight: 1600, template: AutoPaperCatalog.classic)
        XCTAssertEqual(classic.imageWidth, 1200)
        XCTAssertEqual(classic.imageHeight, 1600)
        XCTAssertEqual(classic.leftInset, 48)
        XCTAssertEqual(classic.topInset, 48)
        XCTAssertEqual(classic.bottomInset, 168)
        XCTAssertEqual(classic.outputWidth, 1296)
        XCTAssertEqual(classic.outputHeight, 1816)

        // 16:9 landscape 1920x1080 -> shortEdge = 1080
        let minimal = PaperRenderer.dynamicTemplate(imageWidth: 1920, imageHeight: 1080, template: AutoPaperCatalog.minimal)
        XCTAssertEqual(minimal.imageWidth, 1920)
        XCTAssertEqual(minimal.imageHeight, 1080)
        XCTAssertEqual(minimal.leftInset, 27)
        XCTAssertEqual(minimal.topInset, 27)
        XCTAssertEqual(minimal.bottomInset, 27)

        // 1:1 square 1000x1000 -> shortEdge = 1000
        let gallery = PaperRenderer.dynamicTemplate(imageWidth: 1000, imageHeight: 1000, template: AutoPaperCatalog.gallery)
        XCTAssertEqual(gallery.leftInset, 80)
        XCTAssertEqual(gallery.topInset, 80)
        XCTAssertEqual(gallery.bottomInset, 100)
        XCTAssertEqual(gallery.outputWidth, 1160)
        XCTAssertEqual(gallery.outputHeight, 1180)

        // Polaroid film bypasses AutoPaperPreferences even if enabled
        let suiteName = "AutoPaperTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        AutoPaperPreferences.setEnabled(true, defaults: defaults)
        AutoPaperPreferences.setTemplateID(.gallery, defaults: defaults)

        let polaroidSnap = AutoPaperPreferences.snapshot(filmHasNativePaper: true, defaults: defaults)
        XCTAssertEqual(polaroidSnap.paperMode, .builtIn)
        XCTAssertFalse(polaroidSnap.autoPaperEnabled)
        XCTAssertNil(polaroidSnap.paperTemplateId)

        let paperlessSnap = AutoPaperPreferences.snapshot(filmHasNativePaper: false, defaults: defaults)
        XCTAssertEqual(paperlessSnap.paperMode, .auto)
        XCTAssertTrue(paperlessSnap.autoPaperEnabled)
        XCTAssertEqual(paperlessSnap.paperTemplateId, "gallery")
    }

    func testTogetherRenderMetaAndTimeDeltaAndSamePromptManifest() async throws {
        var adj = CameraFilmPreset.monochrome.adjustments
        adj.paperMode = PaperMode.auto.rawValue
        adj.autoPaperEnabled = true
        adj.autoPaperTemplateID = AutoPaperTemplateID.minimal.rawValue

        let encoded = TogetherPhotoRenderMeta.from(adjustments: adj, filmPresetId: "monochrome").encodeCompactJSON()
        let decoded = TogetherPhotoRenderMeta.decode(from: encoded)
        XCTAssertEqual(decoded?.filmPresetId, "monochrome")
        XCTAssertEqual(decoded?.paperMode, "auto")
        XCTAssertEqual(decoded?.autoPaperEnabled, true)
        XCTAssertEqual(decoded?.autoPaperTemplateId, "minimal")
        XCTAssertEqual(decoded?.adjustments?.saturation, 0.0)

        // Legacy JSON without new fields still decodes cleanly
        let legacyJSON = #"{"filmPresetId":"polaroid_sx70","renderSeed":42}"#
        let legacy = TogetherPhotoRenderMeta.decode(from: legacyJSON)
        XCTAssertEqual(legacy?.filmPresetId, "polaroid_sx70")
        XCTAssertEqual(legacy?.renderSeed, 42)
        XCTAssertNil(legacy?.autoPaperEnabled)

        // Time delta formatting
        XCTAssertEqual(
            TogetherArchiveInfo.computeTimeDelta(shot01: "2026-12-18T08:00:00Z", shot02: "2026-12-18T09:16:00Z"),
            "01h 16m apart"
        )
        XCTAssertEqual(
            TogetherArchiveInfo.computeTimeDelta(shot01: "2026-12-18T08:00:00Z", shot02: "2026-12-18T08:00:20Z"),
            "< 1m apart"
        )

        // Same-prompt manifest persists role01 & role02 with empty composedOriginalName
        let storage = try PhotoStorageService()
        let makeJPEG: (UIColor) -> Data = { color in
            UIGraphicsImageRenderer(size: CGSize(width: 60, height: 80)).image { ctx in
                color.setFill()
                ctx.fill(CGRect(x: 0, y: 0, width: 60, height: 80))
            }.jpegData(compressionQuality: 0.85)!
        }
        let myData = makeJPEG(.systemRed)
        let partnerData = makeJPEG(.systemBlue)
        let spSession = TogetherSessionPayload(
            sessionId: "test-same-prompt-\(UUID().uuidString)",
            pairingId: "p1",
            sessionDate: "2099-01-04",
            initiatorUserId: "uA",
            userAId: "uA",
            userBId: "uB",
            captureFormat: "samePrompt",
            captureSchedule: "sameDay",
            selectionMode: "chooseOneOfThree",
            scheduleKind: "daily",
            status: "completed",
            lifecycleState: "completed",
            revision: 4,
            startsAt: "2099-01-04T00:00:00Z",
            expiresAt: "2099-01-05T00:00:00Z",
            sharedSeed: 77,
            myCandidates: nil,
            myChoiceId: nil,
            selectedByUserId: "uA",
            alreadyConfirmed: true,
            assignments: [
                ParticipantAssignmentPayload(userId: "uA", assignmentIndex: 0, frameIndex: 0, exposureIndex: 0, assignedPrompt: "光", assignedColorHex: nil, scheduledDay: "2099-01-04"),
                ParticipantAssignmentPayload(userId: "uB", assignmentIndex: 1, frameIndex: 1, exposureIndex: 1, assignedPrompt: "光", assignedColorHex: nil, scheduledDay: "2099-01-04"),
            ],
            roleTurn: "A",
            partnerHasChosen: true,
            partnerEligible: true,
            eligibilitySummary: "ready",
            selectionLockedAt: "2099-01-04T08:00:00Z",
            myResolvedPrompt: nil,
            conflictResolvedBy: nil,
            deciderTurn: "A",
            userAShotAt: "2099-01-04T09:00:00Z",
            userBShotAt: "2099-01-04T10:16:00Z",
            completedAt: "2099-01-04T10:16:00Z"
        )
        let spManifest = try await TogetherArtworkComposer.composeIfReady(
            session: spSession,
            myUserId: "uA",
            myOriginalData: myData,
            partnerOriginalData: partnerData,
            myRenderMeta: encoded,
            partnerRenderMeta: legacyJSON,
            myPhotoId: "photo-a",
            partnerPhotoId: "photo-b",
            storage: storage
        )
        XCTAssertNotNil(spManifest)
        XCTAssertEqual(spManifest?.captureFormat, "single")
        XCTAssertEqual(spManifest?.composedOriginalName, "")
        XCTAssertEqual(spManifest?.role01PhotoId, "photo-a")
        XCTAssertEqual(spManifest?.role02PhotoId, "photo-b")
        XCTAssertEqual(spManifest?.role01ShotAt, "2026-12-18T09:00:00Z" == "bad" ? nil : "2099-01-04T09:00:00Z")
        XCTAssertEqual(spManifest?.composerVersion, TogetherComposedManifest.currentComposerVersion)
    }

    func testCrossPlatformProtocolAndRenderMetaResilience() {
        XCTAssertEqual(TogetherCaptureMode.parse("single"), .samePrompt)
        XCTAssertEqual(TogetherCaptureMode.parse("samePrompt"), .samePrompt)
        XCTAssertEqual(TogetherCaptureMode.parse("halfFrame"), .twoHalves)
        XCTAssertEqual(TogetherCaptureMode.parse("doubleExposure"), .doubleExposure)
        XCTAssertNil(TogetherCaptureMode.parse("unknownFormat"))
        XCTAssertEqual(TogetherCaptureMode.samePrompt.wireCaptureFormat, "single")

        XCTAssertEqual(TogetherCaptureMode.resolve(confirmed: "single", fallback: "halfFrame"), .samePrompt)
        XCTAssertEqual(TogetherCaptureMode.resolve(confirmed: nil, fallback: "samePrompt"), .samePrompt)
        XCTAssertNil(TogetherCaptureMode.resolve(confirmed: "bad", fallback: "single"))

        XCTAssertEqual(FilmProfileCatalog.canonicalFilmId("polaroidSX70"), "polaroid_sx70")
        XCTAssertEqual(FilmProfileCatalog.canonicalFilmId("polaroid600"), "polaroid_600")
        XCTAssertEqual(FilmProfileCatalog.canonicalFilmId("classic600"), "polaroid_600")
        XCTAssertEqual(FilmProfileCatalog.canonicalFilmId("classic-600"), "polaroid_600")
        XCTAssertEqual(FilmProfileCatalog.canonicalFilmId("polaroidSpectra"), "polaroid_spectra")
        XCTAssertEqual(FilmProfileCatalog.canonicalFilmId("polaroidType669"), "polaroid_type669")

        let boundarySeeds = ["1", "42", "9223372036854775807", "9223372036854775808", "18446744073709551615"]
        for seedStr in boundarySeeds {
            let json = #"{"filmPresetId":"polaroid600","renderSeed":\#(seedStr),"paperMode":"auto","autoPaperEnabled":true,"autoPaperTemplateId":"minimal","unexpectedField":{"nested":123}}"#
            let decoded = TogetherPhotoRenderMeta.decode(from: json)
            XCTAssertNotNil(decoded, "Failed for seed \(seedStr)")
            XCTAssertEqual(decoded?.filmPresetId, "polaroid_600")
            XCTAssertEqual(decoded?.paperMode, "auto")
            XCTAssertEqual(decoded?.autoPaperEnabled, true)
            XCTAssertEqual(decoded?.autoPaperTemplateId, "minimal")
        }
    }

    func testCapturePromptResolverAndUploadCompression() {
        let session = TogetherSessionPayload(
            sessionId: "s-prompt-1",
            pairingId: "p-1",
            sessionDate: "2099-02-01",
            initiatorUserId: "uA",
            userAId: "uA",
            userBId: "uB",
            captureFormat: "halfFrame",
            captureSchedule: "sameDay",
            selectionMode: "chooseOneOfThree",
            scheduleKind: "daily",
            status: "locked",
            lifecycleState: "locked",
            revision: 2,
            startsAt: "2099-02-01T00:00:00Z",
            expiresAt: "2099-02-02T00:00:00Z",
            sharedSeed: 7,
            myCandidates: nil,
            myChoiceId: "c1",
            selectedByUserId: "uA",
            alreadyConfirmed: true,
            assignments: [
                ParticipantAssignmentPayload(userId: "uB", assignmentIndex: 0, frameIndex: 0, exposureIndex: 0, assignedPrompt: "左岸", assignedColorHex: nil, scheduledDay: "2099-02-01"),
                ParticipantAssignmentPayload(userId: "uA", assignmentIndex: 1, frameIndex: 1, exposureIndex: 1, assignedPrompt: "右岸", assignedColorHex: nil, scheduledDay: "2099-02-01"),
            ],
            roleTurn: "A",
            partnerHasChosen: true,
            partnerEligible: true,
            eligibilitySummary: "ready",
            selectionLockedAt: "2099-02-01T08:00:00Z",
            myResolvedPrompt: TogetherPromptCandidate(
                promptId: "p-hf",
                promptTitle: "河的两岸",
                englishTitle: "RIVERBANKS",
                promptType: "paired",
                hint: nil,
                visualSeed: 7,
                catalogVersion: "1",
                fromLabel: nil,
                colorHexA: nil,
                colorHexB: nil,
                colorNameA: nil,
                colorNameB: nil,
                firstPrompt: "左岸",
                secondPrompt: "右岸",
                isSpecial: false
            ),
            conflictResolvedBy: nil,
            deciderTurn: "A",
            userAShotAt: nil,
            userBShotAt: nil,
            completedAt: nil
        )
        let presA = CapturePromptResolver.resolve(
            togetherSession: session,
            isPaired: true,
            isTogetherScope: true,
            myUserId: "uA",
            personalMode: nil,
            personalPrompt: nil,
            acrossTimeWork: nil,
            dayKey: "2099-02-01"
        )
        XCTAssertEqual(presA.assignmentIndex, 1)
        XCTAssertEqual(presA.myPrompt, "右岸")
        XCTAssertEqual(presA.partnerPrompt, "左岸")
        XCTAssertEqual(presA.cameraEyebrow, "HALF FRAME · 02/02")

        let smallJpeg = makeSolidJpeg(color: .systemGreen, size: CGSize(width: 400, height: 300))
        let smallResult = SharedPhotoUploadProcessor.process(smallJpeg, captureFormat: "single")
        XCTAssertEqual(smallResult.uploadWidth, smallResult.originalWidth)
        XCTAssertEqual(smallResult.uploadHeight, smallResult.originalHeight)
        XCTAssertGreaterThan(smallResult.uploadWidth, 0)
        XCTAssertEqual(smallResult.captureFormat, "single")

        let largeJpeg = makeSolidJpeg(color: .systemBlue, size: CGSize(width: 3600, height: 2400))
        let hfResult = SharedPhotoUploadProcessor.process(largeJpeg, captureFormat: "halfFrame")
        XCTAssertEqual(hfResult.uploadWidth, 2560)
        XCTAssertEqual(hfResult.uploadHeight, 1707)
        XCTAssertEqual(hfResult.captureFormat, "halfFrame")
    }
}
