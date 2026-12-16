package app.luminous

import app.luminous.core.session.TogetherPromptCandidate
import app.luminous.core.together.CaptureSchedule
import app.luminous.core.together.PromptAssignmentResolver
import app.luminous.core.together.TogetherCaptureMode
import org.junit.Assert.assertEquals
import org.junit.Test

class Phase10SimplifiedTogetherTests {
    @Test
    fun `prompt assignment resolver handles dual prompt dual color and role rotation`() {
        val dualPrompt = TogetherPromptCandidate(
            promptId = "sh_dual_04",
            promptTitle = "光影",
            englishTitle = "LIGHT AND SHADOW",
            promptType = "paired",
            visualSeed = 100L,
            catalogVersion = "1.0",
            firstPrompt = "光",
            secondPrompt = "影",
        )
        val assignA = PromptAssignmentResolver.resolve(dualPrompt, CaptureSchedule.ACROSS_DAYS, "uA", "uB", "uA", "A")
        val assignB = PromptAssignmentResolver.resolve(dualPrompt, CaptureSchedule.ACROSS_DAYS, "uA", "uB", "uB", "A")

        assertEquals("光", assignA.myPrompt)
        assertEquals("影", assignB.myPrompt)
        assertEquals(0, assignA.myFrameIndex)
        assertEquals(1, assignB.myFrameIndex)
        assertEquals("TODAY", assignA.myScheduledDay)
        assertEquals("TOMORROW", assignB.myScheduledDay)

        val rotatedA = PromptAssignmentResolver.resolve(dualPrompt, CaptureSchedule.SAME_DAY, "uA", "uB", "uA", "B")
        assertEquals("影", rotatedA.myPrompt)
        assertEquals(1, rotatedA.myFrameIndex)

        val colorPair = TogetherPromptCandidate(
            promptId = "sh_pair_03",
            promptTitle = "冷暖",
            englishTitle = "WARM AND COOL",
            promptType = "colorPair",
            visualSeed = 200L,
            catalogVersion = "1.0",
            colorHexA = "#D68B50",
            colorHexB = "#394762",
            firstPrompt = "暖橙",
            secondPrompt = "深蓝",
        )
        val colorA = PromptAssignmentResolver.resolve(colorPair, CaptureSchedule.SAME_DAY, "uA", "uB", "uA", "A")
        assertEquals("#D68B50", colorA.myColorHex)
        assertEquals("#394762", colorA.partnerColorHex)
        assertEquals(0, colorA.emphasizedHalf)
    }

    @Test
    fun `capture format wire names match unified server contract`() {
        assertEquals("single", TogetherCaptureMode.SAME_PROMPT.wireCaptureFormat)
        assertEquals("halfFrame", TogetherCaptureMode.TWO_HALVES.wireCaptureFormat)
        assertEquals("doubleExposure", TogetherCaptureMode.DOUBLE_EXPOSURE.wireCaptureFormat)
    }

    @Test
    fun `strict splitting never guesses from title and capture context snapshot round-trips`() {
        val nonDual = TogetherPromptCandidate(
            promptId = "poetry-099",
            promptTitle = "风与树梢",
            englishTitle = "WIND AND TREETOPS",
            promptType = "poetry",
            visualSeed = 12L,
            catalogVersion = "1",
        )
        val a = PromptAssignmentResolver.resolve(nonDual, CaptureSchedule.SAME_DAY, "uA", "uB", "uA", "A")
        val b = PromptAssignmentResolver.resolve(nonDual, CaptureSchedule.SAME_DAY, "uA", "uB", "uB", "A")
        assertEquals("风与树梢", a.myPrompt)
        assertEquals("风与树梢", b.myPrompt)

        val snap = app.luminous.core.together.CaptureContextSnapshot(
            dayKey = "2026-12-16",
            scope = "together",
            promptId = "half_light_001",
            promptTitle = "光影",
            englishTitle = "LIGHT AND SHADOW",
            promptType = "light",
            catalogVersion = "1",
            visualSeed = 632824L,
            firstPrompt = "光",
            secondPrompt = "影",
            captureFormat = "halfFrame",
            captureSchedule = "sameDay",
            inspirationMode = "chooseOneOfThree",
            pairingId = "pair-1",
            sessionId = "sess-1",
            assignmentIndex = 0,
            assignedPrompt = "光",
            frameIndex = 0,
            exposureIndex = 0,
            capturedAtEpochMillis = 1765880000000L,
            personalRevealAtEpochMillis = 1765880000000L,
        )
        val json = kotlinx.serialization.json.Json { encodeDefaults = true }
        val encoded = json.encodeToString(app.luminous.core.together.CaptureContextSnapshot.serializer(), snap)
        val decoded = json.decodeFromString(app.luminous.core.together.CaptureContextSnapshot.serializer(), encoded)
        assertEquals(snap, decoded)
    }

    @Test
    fun `together ui state resolves effective capture format from confirmed over draft`() {
        val draftOnly = app.luminous.core.together.TogetherUiState(
            draftCaptureFormat = TogetherCaptureMode.TWO_HALVES,
            togetherSession = null,
        )
        assertEquals(TogetherCaptureMode.TWO_HALVES, draftOnly.effectiveCaptureFormat)
        assertEquals(false, draftOnly.isCaptureFormatLocked)

        val lockedSession = app.luminous.core.session.TogetherSessionPayload(
            sessionId = "s1",
            pairingId = "p1",
            sessionDate = "2026-12-16",
            initiatorUserId = "uA",
            userAId = "uA",
            userBId = "uB",
            captureFormat = "doubleExposure",
            confirmedCaptureFormat = "doubleExposure",
            promptLocked = true,
            captureFormatLocked = true,
            selectionLocked = true,
            selectionMode = "threeChoice",
            scheduleKind = "today",
            status = "ready",
            revision = 2L,
            startsAt = "2026-12-16T00:00:00Z",
            expiresAt = "2026-12-17T00:00:00Z",
            sharedSeed = 1L,
        )
        val lockedState = draftOnly.copy(togetherSession = lockedSession)
        assertEquals(true, lockedState.isCaptureFormatLocked)
        assertEquals(TogetherCaptureMode.DOUBLE_EXPOSURE, lockedState.confirmedCaptureFormat)
        assertEquals(TogetherCaptureMode.DOUBLE_EXPOSURE, lockedState.effectiveCaptureFormat)
    }

    @Test
    fun `together artwork composer orders role 01 and role 02 by frozen assignmentIndex`() {
        val assignments = listOf(
            app.luminous.core.session.ParticipantAssignmentPayload(
                userId = "uB",
                assignmentIndex = 0,
                frameIndex = 0,
                exposureIndex = 0,
                assignedPrompt = "光",
            ),
            app.luminous.core.session.ParticipantAssignmentPayload(
                userId = "uA",
                assignmentIndex = 1,
                frameIndex = 1,
                exposureIndex = 1,
                assignedPrompt = "影",
            ),
        )
        val session = app.luminous.core.session.TogetherSessionPayload(
            sessionId = "s-compose",
            pairingId = "p1",
            sessionDate = "2026-12-16",
            initiatorUserId = "uA",
            userAId = "uA",
            userBId = "uB",
            captureFormat = "halfFrame",
            confirmedCaptureFormat = "halfFrame",
            promptLocked = true,
            captureFormatLocked = true,
            selectionLocked = true,
            selectionMode = "threeChoice",
            scheduleKind = "today",
            status = "completed",
            revision = 3L,
            startsAt = "2026-12-16T00:00:00Z",
            expiresAt = "2026-12-17T00:00:00Z",
            sharedSeed = 123L,
            assignments = assignments,
        )
        val myBytes = byteArrayOf(1, 2, 3)
        val partnerBytes = byteArrayOf(4, 5, 6)
        val ordered = app.luminous.core.together.TogetherArtworkComposer.resolveOrderedFrames(
            session = session,
            myUserId = "uA",
            myBytes = myBytes,
            partnerBytes = partnerBytes,
        )!!
        assertEquals("uB", ordered.first.first)
        assertEquals(partnerBytes.toList(), ordered.first.second.toList())
        assertEquals("uA", ordered.second.first)
        assertEquals(myBytes.toList(), ordered.second.second.toList())

        val manifest = app.luminous.core.together.TogetherComposedManifest(
            sessionId = "s-compose",
            dayKey = "2026-12-16",
            captureFormat = "halfFrame",
            composedOriginalName = "comp.jpg",
            composedThumbnailName = "comp_t.jpg",
            role01OriginalPath = "/tmp/r1.jpg",
            role02OriginalPath = "/tmp/r2.jpg",
            role01UserId = "uB",
            role02UserId = "uA",
            composedAtEpochMillis = 999L,
        )
        val json = kotlinx.serialization.json.Json { encodeDefaults = true }
        val encoded = json.encodeToString(app.luminous.core.together.TogetherComposedManifest.serializer(), manifest)
        val decoded = json.decodeFromString(app.luminous.core.together.TogetherComposedManifest.serializer(), encoded)
        assertEquals(manifest, decoded)
    }
}
