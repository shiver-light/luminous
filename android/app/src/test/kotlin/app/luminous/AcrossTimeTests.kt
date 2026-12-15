package app.luminous

import app.luminous.core.acrosstime.AcrossTimeCoordinator
import app.luminous.core.acrosstime.AcrossTimeIntervalType
import app.luminous.core.acrosstime.AcrossTimeWork
import app.luminous.core.acrosstime.AcrossTimeWorkState
import app.luminous.core.acrosstime.CaptureFormat
import app.luminous.core.acrosstime.CaptureRecordSnapshot
import app.luminous.core.acrosstime.DoubleExposureBlendMode
import app.luminous.core.acrosstime.PairedPrompt
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class AcrossTimeTests {
    private val json = Json { ignoreUnknownKeys = true }

    @Test
    fun `half frame and double exposure catalogs have 100 unique prompts each`() {
        val halfFile = resolveSharedFile("inspiration/themes/half_frame.json")
        val doubleFile = resolveSharedFile("inspiration/themes/double_exposure.json")
        val halfFrames = json.decodeFromString<List<PairedPrompt>>(halfFile.readText())
        val doubleExposures = json.decodeFromString<List<PairedPrompt>>(doubleFile.readText())

        assertEquals(100, halfFrames.size)
        assertEquals(100, doubleExposures.size)
        assertEquals(100, halfFrames.map { it.id }.toSet().size)
        assertEquals(100, doubleExposures.map { it.id }.toSet().size)

        (halfFrames + doubleExposures).forEach { prompt ->
            assertTrue(prompt.title.isNotBlank())
            assertTrue(prompt.englishTitle.isNotBlank())
            assertTrue(prompt.firstPrompt.isNotBlank())
            assertTrue(prompt.secondPrompt.isNotBlank())
            assertTrue(prompt.visualSeed > 0)
        }
    }

    @Test
    fun `across time work effectiveState enforces next day and handles clock rollback`() {
        val day1 = "2026-12-15"
        val day2 = "2026-12-16"
        val day0 = "2026-12-14"
        assertEquals(day2, AcrossTimeCoordinator.nextDayKey(day1))

        val firstCapture = CaptureRecordSnapshot(
            captureID = "c1",
            workID = "w1",
            frameIndex = 1,
            capturedAtEpochMillis = 1_765_776_000_000L,
            effectiveDayID = day1,
            timeZoneIdentifier = "Asia/Shanghai",
            sourceImageName = "c1.jpg",
            thumbnailName = "c1_t.jpg",
            revealAtEpochMillis = 1_765_800_000_000L,
        )
        val work = AcrossTimeWork(
            workID = "w1",
            format = CaptureFormat.HALF_FRAME,
            state = AcrossTimeWorkState.WAITING_FOR_SECOND,
            createdAtEpochMillis = firstCapture.capturedAtEpochMillis,
            updatedAtEpochMillis = firstCapture.capturedAtEpochMillis,
            firstCapture = firstCapture,
            firstCaptureDate = day1,
            earliestSecondCaptureDate = day2,
            intervalType = AcrossTimeIntervalType.NEXT_DAY,
            inspirationModeRaw = "serendipity",
        )

        // Same day & clock rollback stay WAITING_FOR_SECOND
        assertEquals(AcrossTimeWorkState.WAITING_FOR_SECOND, work.effectiveState(day1))
        assertEquals(AcrossTimeWorkState.WAITING_FOR_SECOND, work.effectiveState(day0))

        // Next day or missed day transitions to READY_FOR_SECOND
        assertEquals(AcrossTimeWorkState.READY_FOR_SECOND, work.effectiveState(day2))
        assertEquals(AcrossTimeWorkState.READY_FOR_SECOND, work.effectiveState("2026-12-22"))
    }

    @Test
    fun `capture format and blend modes parse stably`() {
        assertEquals(CaptureFormat.SINGLE, CaptureFormat.fromId("single"))
        assertEquals(CaptureFormat.HALF_FRAME, CaptureFormat.fromId("halfFrame"))
        assertEquals(CaptureFormat.DOUBLE_EXPOSURE, CaptureFormat.fromId("doubleExposure"))
        assertEquals(CaptureFormat.SINGLE, CaptureFormat.fromId("unknown"))

        assertFalse(CaptureFormat.SINGLE.isAcrossTime)
        assertTrue(CaptureFormat.HALF_FRAME.isAcrossTime)
        assertTrue(CaptureFormat.DOUBLE_EXPOSURE.isAcrossTime)

        assertEquals(DoubleExposureBlendMode.SCREEN, DoubleExposureBlendMode.fromId("screen"))
        assertEquals(DoubleExposureBlendMode.LIGHTEN, DoubleExposureBlendMode.fromId("lighten"))
        assertEquals(DoubleExposureBlendMode.EXPOSURE_BLEND, DoubleExposureBlendMode.fromId("exposureBlend"))
    }

    private fun resolveSharedFile(relativePath: String): File {
        val candidates = listOf(
            File("../shared/$relativePath"),
            File("shared/$relativePath"),
            File("../../shared/$relativePath"),
        )
        return candidates.first { it.exists() }
    }
}
