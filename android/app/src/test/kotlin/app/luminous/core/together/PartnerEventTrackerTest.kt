package app.luminous.core.together

import app.luminous.core.session.TogetherPromptCandidate
import app.luminous.core.session.TogetherSessionPayload
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PartnerEventTrackerTest {

    private fun baseSession(
        sessionId: String = "sess-1",
        revision: Long = 1L,
        promptLocked: Boolean = false,
        captureFormatLocked: Boolean = false,
        selectionLockedAt: String? = null,
        selectedByUserId: String? = null,
        promptId: String = "",
        promptTitle: String = "",
        userAShotAt: String? = null,
        userBShotAt: String? = null,
        captureFormat: String = "halfFrame",
    ): TogetherSessionPayload = TogetherSessionPayload(
        sessionId = sessionId,
        pairingId = "pair-1",
        sessionDate = "2026-12-18",
        initiatorUserId = "user-a",
        userAId = "user-a",
        userBId = "user-b",
        captureFormat = captureFormat,
        confirmedCaptureFormat = if (captureFormatLocked) captureFormat else null,
        selectionMode = "chooseOneOfThree",
        scheduleKind = "same_day",
        status = "active",
        startsAt = "2026-12-18T00:00:00Z",
        expiresAt = "2026-12-19T00:00:00Z",
        sharedSeed = 42L,
        promptLocked = promptLocked,
        captureFormatLocked = captureFormatLocked,
        selectionLockedAt = selectionLockedAt,
        selectedByUserId = selectedByUserId,
        userAShotAt = userAShotAt,
        userBShotAt = userBShotAt,
        myResolvedPrompt = if (promptId.isNotEmpty()) {
            TogetherPromptCandidate(
                promptId = promptId,
                promptTitle = promptTitle,
                promptType = "poetry",
                visualSeed = 1L,
                catalogVersion = "1",
            )
        } else {
            null
        },
        revision = revision,
    )

    @Test
    fun pairingTransitions_emitOnceAndRespectInitialHydration() {
        val tracker = PartnerEventTracker()

        assertNull(
            tracker.evaluatePairingTransition(
                previousState = BetweenUsRelationshipState.UNREGISTERED,
                nextState = BetweenUsRelationshipState.PAIRED,
                pairingId = "pair-1",
                isInitialHydration = true,
            ),
        )

        val established = tracker.evaluatePairingTransition(
            previousState = BetweenUsRelationshipState.INVITATION_PENDING,
            nextState = BetweenUsRelationshipState.PAIRED,
            pairingId = "pair-1",
            isInitialHydration = false,
        )
        assertEquals("你们开始共同记录时间了。", established?.message)

        // Duplicate same pairingId should not emit again
        assertNull(
            tracker.evaluatePairingTransition(
                previousState = BetweenUsRelationshipState.INVITATION_PENDING,
                nextState = BetweenUsRelationshipState.PAIRED,
                pairingId = "pair-1",
                isInitialHydration = false,
            ),
        )

        val dissolved = tracker.evaluatePairingTransition(
            previousState = BetweenUsRelationshipState.PAIRED,
            nextState = BetweenUsRelationshipState.UNPAIRED,
            pairingId = "pair-1",
            isInitialHydration = false,
        )
        assertEquals("共同摄影已结束。", dissolved?.message)

        // Re-pairing with a new pairingId emits again
        val rePaired = tracker.evaluatePairingTransition(
            previousState = BetweenUsRelationshipState.INVITATION_PENDING,
            nextState = BetweenUsRelationshipState.PAIRED,
            pairingId = "pair-2",
            isInitialHydration = false,
        )
        assertEquals("你们开始共同记录时间了。", rePaired?.message)
    }

    @Test
    fun promptSelectResetAndReselectSamePrompt_emitsDistinctEvents() {
        val tracker = PartnerEventTracker()
        val s1 = baseSession(revision = 1L)
        val s2 = baseSession(
            revision = 2L,
            promptLocked = true,
            captureFormatLocked = true,
            selectionLockedAt = "2026-12-18T10:01:00Z",
            selectedByUserId = "user-b",
            promptId = "poetry-001",
            promptTitle = "枝叶的另一面",
        )
        val ev1 = tracker.evaluateSessionTransition(s1, s2, myUserId = "user-a", persistedPartnerShot = false, isInitialHydration = false)
        assertEquals(listOf("对方选择了「枝叶的另一面」。"), ev1.map { it.message })

        // Polling same revision again produces nothing
        assertTrue(tracker.evaluateSessionTransition(s2, s2, myUserId = "user-a", persistedPartnerShot = false, isInitialHydration = false).isEmpty())

        // Partner resets prompt
        val s3 = baseSession(revision = 3L)
        val ev2 = tracker.evaluateSessionTransition(s2, s3, myUserId = "user-a", persistedPartnerShot = false, isInitialHydration = false)
        assertEquals(listOf("今天的灵感可以重新选择了。"), ev2.map { it.message })

        // Partner selects the SAME prompt again (different selectionLockedAt & revision)
        val s4 = baseSession(
            revision = 4L,
            promptLocked = true,
            captureFormatLocked = true,
            selectionLockedAt = "2026-12-18T10:05:00Z",
            selectedByUserId = "user-b",
            promptId = "poetry-001",
            promptTitle = "枝叶的另一面",
        )
        val ev3 = tracker.evaluateSessionTransition(s3, s4, myUserId = "user-a", persistedPartnerShot = false, isInitialHydration = false)
        assertEquals(listOf("对方选择了「枝叶的另一面」。"), ev3.map { it.message })

        // Even if s3 was missed between polls (s2 -> s4 directly), selectionLockedAt changed so it still detects!
        val trackerMissedReset = PartnerEventTracker()
        trackerMissedReset.evaluateSessionTransition(s1, s2, myUserId = "user-a", persistedPartnerShot = false, isInitialHydration = false)
        val evDirect = trackerMissedReset.evaluateSessionTransition(s2, s4, myUserId = "user-a", persistedPartnerShot = false, isInitialHydration = false)
        assertEquals(listOf("对方选择了「枝叶的另一面」。"), evDirect.map { it.message })
    }

    @Test
    fun selfActionsAreSuppressedAndCaptureResetCycleWorks() {
        val tracker = PartnerEventTracker()
        val s1 = baseSession(revision = 2L, promptLocked = true, captureFormatLocked = true, selectionLockedAt = "t1", selectedByUserId = "user-a")
        tracker.markLocalPromptReset("sess-1", 3L)
        val s2 = baseSession(revision = 3L)
        assertTrue(tracker.evaluateSessionTransition(s1, s2, myUserId = "user-a", persistedPartnerShot = false, isInitialHydration = false).isEmpty())

        // Partner captures, resets shutter, captures again
        val s3 = s1.copy(revision = 4L, userBShotAt = "2026-12-18T10:10:00Z")
        assertEquals(
            listOf("对方完成了今天的拍摄。"),
            tracker.evaluateSessionTransition(s2, s3, myUserId = "user-a", persistedPartnerShot = false, isInitialHydration = false).map { it.message },
        )

        val s4 = s1.copy(revision = 5L, userBShotAt = null)
        assertEquals(
            listOf("对方重新获得了今天的快门。"),
            tracker.evaluateSessionTransition(s3, s4, myUserId = "user-a", persistedPartnerShot = true, isInitialHydration = false).map { it.message },
        )

        val s5 = s1.copy(revision = 6L, userBShotAt = "2026-12-18T10:15:00Z")
        assertEquals(
            listOf("对方完成了今天的拍摄。"),
            tracker.evaluateSessionTransition(s4, s5, myUserId = "user-a", persistedPartnerShot = false, isInitialHydration = false).map { it.message },
        )
    }

    @Test
    fun artworkReadyMessagesMatchCaptureFormat() {
        val tracker = PartnerEventTracker()
        assertEquals(
            "你们的半格照片已显影。",
            tracker.evaluateArtworkReady("s1", "2026-12-18", TogetherCaptureMode.TWO_HALVES, isInitialHydration = false)?.message,
        )
        assertEquals(
            "两束光，终于重叠。",
            tracker.evaluateArtworkReady("s2", "2026-12-18", TogetherCaptureMode.DOUBLE_EXPOSURE, isInitialHydration = false)?.message,
        )
        assertEquals(
            "今天的两张照片，相遇了。",
            tracker.evaluateArtworkReady("s3", "2026-12-18", TogetherCaptureMode.SAME_PROMPT, isInitialHydration = false)?.message,
        )
    }
}
