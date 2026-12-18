package app.luminous

import app.luminous.core.session.TogetherPromptCandidate
import app.luminous.core.together.CaptureSchedule
import app.luminous.core.together.PromptAssignmentResolver
import app.luminous.core.together.TogetherCaptureMode
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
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

    @Test
    fun `together progress resolver separates stages and normal shot never queues reset`() {
        val baseSession = app.luminous.core.session.TogetherSessionPayload(
            sessionId = "s-prog",
            pairingId = "p-prog",
            sessionDate = "2026-12-17",
            initiatorUserId = "uA",
            userAId = "uA",
            userBId = "uB",
            captureFormat = "halfFrame",
            confirmedCaptureFormat = "halfFrame",
            promptLocked = true,
            captureFormatLocked = true,
            selectionLocked = true,
            captureSchedule = "sameDay",
            selectionMode = "chooseOneOfThree",
            scheduleKind = "daily",
            status = "ready",
            lifecycleState = "available",
            revision = 1L,
            startsAt = "2026-12-17T00:00:00Z",
            expiresAt = "2026-12-17T15:59:59Z",
            sharedSeed = 7L,
        )

        val s1 = app.luminous.core.together.TogetherProgressResolver.resolve(
            session = baseSession,
            myUserId = "uA",
            myName = "Ray",
            partnerName = "Y",
            localShutterConsumed = false,
            shutterRecord = null,
            pendingOps = emptyList(),
            syncTasks = emptyList(),
            sessionPhotos = emptyList(),
            partnerPhotoAvailable = false,
            myChromaHex = "#112233",
            partnerChromaHex = "#445566",
            isStale = false,
        )
        assertEquals(app.luminous.core.together.TogetherParticipantProgress.AVAILABLE, s1.myProgress)
        assertEquals(app.luminous.core.together.TogetherParticipantProgress.AVAILABLE, s1.partnerProgress)
        assertNull(s1.statusHint)
        assertNull(s1.myChromaHex)

        val shootOp = app.luminous.core.together.TogetherPendingOp(
            operationId = "op-shoot-1",
            operationType = app.luminous.core.together.TogetherPendingOpType.SHOOT,
            pairingId = "p-prog",
            sessionId = "s-prog",
            userId = "uA",
            dayKey = "2026-12-17",
            expectedRevision = 1L,
            captureFormat = "halfFrame",
            createdAtEpochMillis = 1000L,
        )
        val s2 = app.luminous.core.together.TogetherProgressResolver.resolve(
            session = baseSession,
            myUserId = "uA",
            myName = "Ray",
            partnerName = "Y",
            localShutterConsumed = true,
            shutterRecord = app.luminous.core.together.TogetherShutterSyncRecord(
                dayKey = "2026-12-17",
                sessionId = "s-prog",
                phase = app.luminous.core.together.TogetherShutterSyncPhase.CONSUMED,
                needsSync = true,
                updatedAtEpochMillis = 1000L,
            ),
            pendingOps = listOf(shootOp),
            syncTasks = emptyList(),
            sessionPhotos = emptyList(),
            partnerPhotoAvailable = false,
            myChromaHex = "#112233",
            partnerChromaHex = null,
            isStale = false,
        )
        assertEquals(app.luminous.core.together.TogetherParticipantProgress.SYNCING, s2.myProgress)
        assertEquals("正在同步。", s2.statusHint)
        assertTrue(listOf(shootOp).none { it.operationType == app.luminous.core.together.TogetherPendingOpType.RESET_SHUTTER })

        val devSession = baseSession.copy(
            status = "completed",
            lifecycleState = "completed",
            revision = 3L,
            userAShotAt = "2026-12-17T06:00:00Z",
            userBShotAt = "2026-12-17T07:00:00Z",
            completedAt = "2026-12-17T07:00:00Z",
            myStatus = app.luminous.core.session.TogetherParticipantServerStatus(shutterConsumed = true, photoUploaded = true),
            partnerStatus = app.luminous.core.session.TogetherParticipantServerStatus(shutterConsumed = true, photoUploaded = true),
            revealStatus = app.luminous.core.session.TogetherRevealServerStatus(ready = true, finalRevealAt = "2026-12-17T12:00:00Z"),
        )
        val s4 = app.luminous.core.together.TogetherProgressResolver.resolve(
            session = devSession,
            myUserId = "uA",
            myName = "Ray",
            partnerName = "Y",
            localShutterConsumed = true,
            shutterRecord = null,
            pendingOps = emptyList(),
            syncTasks = emptyList(),
            sessionPhotos = emptyList(),
            partnerPhotoAvailable = true,
            myChromaHex = "#112233",
            partnerChromaHex = "#445566",
            isStale = false,
        )
        assertEquals(app.luminous.core.together.TogetherParticipantProgress.REVEALED, s4.myProgress)
        assertEquals(app.luminous.core.together.TogetherParticipantProgress.REVEALED, s4.partnerProgress)
        assertTrue(s4.isRevealed)
        assertEquals("#112233", s4.myChromaHex)
        assertEquals("#445566", s4.partnerChromaHex)
        assertNull(s4.statusHint)
    }

    @Test
    fun `auto paper dynamic template expands canvas without cropping across aspect ratios`() {
        // 3:4 portrait 1200x1600 -> shortEdge = 1200
        val classic = app.luminous.core.imaging.PaperRenderer.dynamicTemplate(
            imageWidth = 1200,
            imageHeight = 1600,
            template = app.luminous.core.imaging.AutoPaperCatalog.classic,
        )
        assertEquals(1200, classic.imageWidth)
        assertEquals(1600, classic.imageHeight)
        assertEquals(48, classic.leftInset)
        assertEquals(48, classic.topInset)
        assertEquals(168, classic.bottomInset)
        assertEquals(1296, classic.outputWidth)
        assertEquals(1816, classic.outputHeight)

        // 16:9 landscape 1920x1080 -> shortEdge = 1080
        val minimal = app.luminous.core.imaging.PaperRenderer.dynamicTemplate(
            imageWidth = 1920,
            imageHeight = 1080,
            template = app.luminous.core.imaging.AutoPaperCatalog.minimal,
        )
        assertEquals(1920, minimal.imageWidth)
        assertEquals(1080, minimal.imageHeight)
        assertEquals(27, minimal.leftInset)
        assertEquals(27, minimal.topInset)
        assertEquals(27, minimal.bottomInset)

        // 1:1 square 1000x1000 -> shortEdge = 1000
        val gallery = app.luminous.core.imaging.PaperRenderer.dynamicTemplate(
            imageWidth = 1000,
            imageHeight = 1000,
            template = app.luminous.core.imaging.AutoPaperCatalog.gallery,
        )
        assertEquals(80, gallery.leftInset)
        assertEquals(80, gallery.topInset)
        assertEquals(100, gallery.bottomInset)
        assertEquals(1160, gallery.outputWidth)
        assertEquals(1180, gallery.outputHeight)
    }

    @Test
    fun `together render meta and archive time delta decode cleanly`() {
        val meta = app.luminous.core.together.TogetherPhotoRenderMeta(
            filmPresetId = "monochrome",
            renderSeed = 99L,
            adjustments = app.luminous.core.together.TogetherRenderAdjustments(saturation = 0f),
            paperMode = app.luminous.core.imaging.PaperMode.AUTO.wireValue,
            autoPaperEnabled = true,
            autoPaperTemplateId = "minimal",
        )
        val encoded = meta.encodeCompactJson()
        val decoded = app.luminous.core.together.TogetherPhotoRenderMeta.decode(encoded)
        assertEquals("monochrome", decoded?.filmPresetId)
        assertEquals("auto", decoded?.paperMode)
        assertEquals(true, decoded?.autoPaperEnabled)
        assertEquals("minimal", decoded?.autoPaperTemplateId)
        assertEquals(0f, decoded?.adjustments?.saturation)

        val legacy = app.luminous.core.together.TogetherPhotoRenderMeta.decode(
            """{"filmPresetId":"polaroid_sx70","renderSeed":42}""",
        )
        assertEquals("polaroid_sx70", legacy?.filmPresetId)
        assertEquals(42L, legacy?.renderSeed)
        assertNull(legacy?.autoPaperEnabled)

        assertEquals(
            "01h 16m apart",
            app.luminous.features.momentarchive.TogetherArchiveInfo.computeTimeDelta(
                "2026-12-18T08:00:00Z",
                "2026-12-18T09:16:00Z",
            ),
        )
        assertEquals(
            "< 1m apart",
            app.luminous.features.momentarchive.TogetherArchiveInfo.computeTimeDelta(
                "2026-12-18T08:00:00Z",
                "2026-12-18T08:00:20Z",
            ),
        )
    }

    @Test
    fun `protocol parsing, uint64 boundary seeds, film id normalization and upload policy`() {
        assertEquals(TogetherCaptureMode.SAME_PROMPT, TogetherCaptureMode.parse("single"))
        assertEquals(TogetherCaptureMode.SAME_PROMPT, TogetherCaptureMode.parse("samePrompt"))
        assertEquals(TogetherCaptureMode.TWO_HALVES, TogetherCaptureMode.parse("halfFrame"))
        assertEquals(TogetherCaptureMode.DOUBLE_EXPOSURE, TogetherCaptureMode.parse("doubleExposure"))
        assertNull(TogetherCaptureMode.parse("unknownFormat"))
        assertEquals(TogetherCaptureMode.SAME_PROMPT, TogetherCaptureMode.resolve("single", "halfFrame"))
        assertEquals(TogetherCaptureMode.SAME_PROMPT, TogetherCaptureMode.resolve(null, "samePrompt"))
        assertNull(TogetherCaptureMode.resolve("bad", "single"))

        assertEquals("polaroid_sx70", app.luminous.core.together.TogetherPhotoRenderMeta.canonicalFilmId("polaroidSX70"))
        assertEquals("polaroid_600", app.luminous.core.together.TogetherPhotoRenderMeta.canonicalFilmId("polaroid600"))
        assertEquals("polaroid_600", app.luminous.core.together.TogetherPhotoRenderMeta.canonicalFilmId("classic600"))
        assertEquals("polaroid_600", app.luminous.core.together.TogetherPhotoRenderMeta.canonicalFilmId("classic-600"))
        assertEquals("polaroid_spectra", app.luminous.core.together.TogetherPhotoRenderMeta.canonicalFilmId("polaroidSpectra"))
        assertEquals("polaroid_type669", app.luminous.core.together.TogetherPhotoRenderMeta.canonicalFilmId("polaroidType669"))

        val seeds = listOf("1", "42", "9223372036854775807", "9223372036854775808", "18446744073709551615")
        for (seed in seeds) {
            val raw = """{"filmPresetId":"polaroid600","renderSeed":$seed,"paperMode":"auto","autoPaperEnabled":true,"autoPaperTemplateId":"minimal","unexpected":"ignored"}"""
            val decoded = app.luminous.core.together.TogetherPhotoRenderMeta.decode(raw)
            assertTrue("Expected non-null for seed $seed", decoded != null)
            assertEquals("polaroid_600", decoded?.filmPresetId)
            assertEquals("auto", decoded?.paperMode)
            assertEquals(true, decoded?.autoPaperEnabled)
            assertEquals("minimal", decoded?.autoPaperTemplateId)
        }

        val singlePolicy = app.luminous.core.together.SharedPhotoUploadPolicy.forFormat("single")
        assertEquals(2880, singlePolicy.maxLongEdge)
        assertEquals(90, singlePolicy.initialQuality)
        assertEquals(2_000_000, singlePolicy.targetBytes)
        assertEquals(82, singlePolicy.minQuality)

        val hfPolicy = app.luminous.core.together.SharedPhotoUploadPolicy.forFormat("halfFrame")
        assertEquals(2560, hfPolicy.maxLongEdge)
        assertEquals(1_500_000, hfPolicy.targetBytes)

        val dePolicy = app.luminous.core.together.SharedPhotoUploadPolicy.forFormat("doubleExposure")
        assertEquals(2880, dePolicy.maxLongEdge)
        assertEquals(92, dePolicy.initialQuality)
        assertEquals(2_500_000, dePolicy.targetBytes)
        assertEquals(85, dePolicy.minQuality)
    }
}
