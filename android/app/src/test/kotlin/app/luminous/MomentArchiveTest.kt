package app.luminous

import app.luminous.core.archive.LunarPhaseCalculator
import app.luminous.models.CameraOrientationMetadata
import app.luminous.models.DirectionReferenceFrame
import app.luminous.models.LunarPhaseType
import app.luminous.models.MomentMetadata
import app.luminous.models.PerspectiveCategory
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.Instant

class MomentArchiveTest {
    private val json = Json { ignoreUnknownKeys = true }

    @Test
    fun lunarPhaseCalculatorMatchesNewAndFullMoon() {
        val refNewMoon = Instant.ofEpochSecond(947182440L)
        val newLunar = LunarPhaseCalculator.calculate(refNewMoon)
        assertEquals(LunarPhaseType.NEW_MOON, newLunar.phase)

        val fullMoonInstant = Instant.ofEpochSecond(947182440L + (14.765 * 86400.0).toLong())
        val fullLunar = LunarPhaseCalculator.calculate(fullMoonInstant)
        assertEquals(LunarPhaseType.FULL_MOON, fullLunar.phase)
    }

    @Test
    fun orientationDirectionClockHourAndPerspectiveClassifyCorrectly() {
        val north = CameraOrientationMetadata(
            azimuthDegrees = 5.0,
            elevationDegrees = 0.0,
            rollDegrees = 0.0,
            referenceFrame = DirectionReferenceFrame.TRUE_NORTH,
            sampledAtEpochMillis = 1_700_000_000_000L,
            isValid = true,
        )
        assertEquals("北", north.chineseDirection)
        assertEquals("N", north.englishAbbreviation)
        assertEquals(12, north.clockHour)
        assertEquals("12点钟方向", north.clockLabel)
        assertEquals(PerspectiveCategory.EYE_LEVEL, north.perspectiveCategory)

        assertEquals(PerspectiveCategory.LOOKING_DOWN, PerspectiveCategory.classify(-25.0))
        assertEquals(PerspectiveCategory.LOOKING_UP, PerspectiveCategory.classify(25.0))
    }

    @Test
    fun momentMetadataRoundTripSerialization() {
        val meta = MomentMetadata(
            captureTimestampEpochMillis = 1_700_000_000_000L,
            timeZoneIdentifier = "Asia/Shanghai",
            lunar = LunarPhaseCalculator.calculate(Instant.ofEpochMilli(1_700_000_000_000L)),
        )
        val encoded = json.encodeToString(meta)
        val decoded = json.decodeFromString<MomentMetadata>(encoded)
        assertEquals(meta, decoded)
    }
}
