package app.luminous

import app.luminous.core.development.RevealScheduleCalculator
import app.luminous.core.storage.DevelopmentMode
import app.luminous.core.storage.PhotoStorageService
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.time.Instant
import java.time.ZoneOffset

class StorageAndDevelopmentTest {
    @get:Rule
    val tempFolder = TemporaryFolder()

    @Test
    fun photoStoragePreservesOriginalAndClearsOnlyExportCache() = runTest {
        val service = PhotoStorageService(
            rootDir = tempFolder.newFolder("luminous_photos"),
            thumbnailGenerator = { bytes -> byteArrayOf(9, 8, 7, bytes.size.toByte()) },
        )

        val original = byteArrayOf(1, 2, 3, 4, 5)
        val saved = service.save(original)
        assertArrayEquals(original, service.readOriginal(saved.originalName))
        assertArrayEquals(byteArrayOf(9, 8, 7, 5), service.readThumbnail(saved.thumbnailName))

        service.saveExport(byteArrayOf(10, 20, 30), "jpg")
        assertTrue(service.exportCacheBytes() > 0)

        service.clearExportCache()
        assertEquals(0L, service.exportCacheBytes())
        assertArrayEquals(original, service.readOriginal(saved.originalName))

        service.delete(saved)
        assertEquals(0L, service.usageBytes())
    }

    @Test
    fun revealScheduleRespectsInstantDelayedAndLateCapture() {
        val morning = Instant.parse("2026-12-11T09:00:00Z")
        val evening = Instant.parse("2026-12-11T21:00:00Z")

        val instantMode = RevealScheduleCalculator.calculate(
            capturedAt = morning,
            mode = DevelopmentMode.INSTANT,
            revealHour = 20,
            revealMinute = 0,
            zoneId = ZoneOffset.UTC,
        )
        assertFalse(instantMode.isPendingReveal)
        assertEquals(morning, instantMode.revealAt)

        val delayedMorning = RevealScheduleCalculator.calculate(
            capturedAt = morning,
            mode = DevelopmentMode.DELAYED,
            revealHour = 20,
            revealMinute = 0,
            zoneId = ZoneOffset.UTC,
        )
        assertTrue(delayedMorning.isPendingReveal)
        assertEquals(Instant.parse("2026-12-11T20:00:00Z"), delayedMorning.revealAt)

        val delayedLate = RevealScheduleCalculator.calculate(
            capturedAt = evening,
            mode = DevelopmentMode.DELAYED,
            revealHour = 20,
            revealMinute = 0,
            zoneId = ZoneOffset.UTC,
        )
        assertFalse(delayedLate.isPendingReveal)
        assertEquals(evening, delayedLate.revealAt)
    }
}
