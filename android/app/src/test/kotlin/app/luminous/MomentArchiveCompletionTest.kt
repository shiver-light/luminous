package app.luminous

import android.hardware.SensorManager
import android.view.Surface
import app.luminous.core.archive.SolarPositionCalculator
import app.luminous.core.sensors.CameraOrientationMath
import app.luminous.models.DirectionReferenceFrame
import app.luminous.models.LightPeriod
import app.luminous.models.MomentMetadata
import app.luminous.models.PerspectiveCategory
import app.luminous.models.SunRelativeCategory
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.ZoneId
import java.time.ZonedDateTime

class MomentArchiveCompletionTest {

    @Test
    fun `rear camera azimuth maps north east south west accurately`() {
        // Device upright facing North: device +X=East(world X), +Y=Up(world Z), +Z=South(world -Y)
        // Rear camera (-Z) points North (world +Y)
        val facingNorth = floatArrayOf(
            1f, 0f, 0f,
            0f, 0f, -1f,
            0f, 1f, 0f,
        )
        val north = CameraOrientationMath.compute(
            rotationMatrix = facingNorth,
            sensorAccuracy = SensorManager.SENSOR_STATUS_ACCURACY_HIGH,
            isFrontCamera = false,
            displayRotation = Surface.ROTATION_0,
            declinationDegrees = null,
            sampledAtEpochMillis = 1000L,
            sensorSource = "rotation_vector",
        )
        assertEquals(0.0, north.normalizedAzimuth!!, 0.5)
        assertEquals("北", north.chineseDirection)
        assertEquals("N", north.englishAbbreviation)
        assertEquals(DirectionReferenceFrame.MAGNETIC_NORTH, north.referenceFrame)
        assertEquals(0.0, north.elevationDegrees, 0.5)
        assertEquals(PerspectiveCategory.EYE_LEVEL, north.perspectiveCategory)

        // Front camera with same phone pose looks South (+Z -> world -Y -> 180 deg)
        val frontSouth = CameraOrientationMath.compute(
            rotationMatrix = facingNorth,
            sensorAccuracy = SensorManager.SENSOR_STATUS_ACCURACY_HIGH,
            isFrontCamera = true,
            displayRotation = Surface.ROTATION_0,
            declinationDegrees = null,
            sampledAtEpochMillis = 1000L,
            sensorSource = "rotation_vector",
        )
        assertEquals(180.0, frontSouth.normalizedAzimuth!!, 0.5)
        assertEquals("南", frontSouth.chineseDirection)

        // Rear camera pointing East: device -Z -> world +X
        val facingEast = floatArrayOf(
            0f, 0f, -1f,
            1f, 0f, 0f,
            0f, 1f, 0f,
        )
        val east = CameraOrientationMath.compute(
            rotationMatrix = facingEast,
            sensorAccuracy = SensorManager.SENSOR_STATUS_ACCURACY_HIGH,
            isFrontCamera = false,
            displayRotation = Surface.ROTATION_0,
            declinationDegrees = -6.5f,
            sampledAtEpochMillis = 1000L,
            sensorSource = "rotation_vector",
        )
        assertEquals(83.5, east.normalizedAzimuth!!, 0.5)
        assertEquals(DirectionReferenceFrame.TRUE_NORTH, east.referenceFrame)
    }

    @Test
    fun `near vertical lens or unreliable magnetic accuracy omits azimuth`() {
        // Rear camera pointing straight up (+Z_world = -Z_device)
        val lookingStraightUp = floatArrayOf(
            1f, 0f, 0f,
            0f, 1f, 0f,
            0f, 0f, -1f,
        )
        val skyward = CameraOrientationMath.compute(
            rotationMatrix = lookingStraightUp,
            sensorAccuracy = SensorManager.SENSOR_STATUS_ACCURACY_HIGH,
            isFrontCamera = false,
            displayRotation = Surface.ROTATION_0,
            declinationDegrees = null,
            sampledAtEpochMillis = 1000L,
            sensorSource = "rotation_vector",
        )
        assertNull(skyward.normalizedAzimuth)
        assertEquals(90.0, skyward.elevationDegrees, 0.5)
        assertEquals("朝向天空", skyward.detailedPerspectiveTitle)
        assertFalse(skyward.rollReliable)

        // Unreliable magnetometer suppresses azimuth even at eye level
        val facingNorth = floatArrayOf(
            1f, 0f, 0f,
            0f, 0f, -1f,
            0f, 1f, 0f,
        )
        val unreliable = CameraOrientationMath.compute(
            rotationMatrix = facingNorth,
            sensorAccuracy = SensorManager.SENSOR_STATUS_UNRELIABLE,
            isFrontCamera = false,
            displayRotation = Surface.ROTATION_0,
            declinationDegrees = null,
            sampledAtEpochMillis = 1000L,
            sensorSource = "accel_magnet",
        )
        assertNull(unreliable.normalizedAzimuth)
        assertEquals(DirectionReferenceFrame.UNAVAILABLE, unreliable.referenceFrame)
    }

    @Test
    fun `solar calculator handles mid latitude polar extremes and sun relative direction`() {
        val beijingZone = ZoneId.of("Asia/Shanghai")
        val noonBeijing = ZonedDateTime.of(2026, 6, 21, 12, 15, 0, 0, beijingZone).toInstant()
        val beijingSolar = SolarPositionCalculator.calculate(
            instant = noonBeijing,
            latitude = 39.9042,
            longitude = 116.4074,
            zoneId = beijingZone,
        )
        assertTrue(beijingSolar.elevationDegrees > 65.0)
        assertNotNull(beijingSolar.sunriseEpochMillis)
        assertNotNull(beijingSolar.sunsetEpochMillis)
        assertEquals(LightPeriod.NOON, beijingSolar.lightPeriod)

        // Polar summer (Svalbard, June 21): no sunrise/sunset
        val arcticZone = ZoneId.of("Arctic/Longyearbyen")
        val arcticSummer = ZonedDateTime.of(2026, 6, 21, 12, 0, 0, 0, arcticZone).toInstant()
        val polarDay = SolarPositionCalculator.calculate(
            instant = arcticSummer,
            latitude = 78.2232,
            longitude = 15.6267,
            zoneId = arcticZone,
        )
        assertTrue(polarDay.elevationDegrees > 0.0)
        assertNull(polarDay.sunriseEpochMillis)
        assertNull(polarDay.sunsetEpochMillis)

        // Polar winter (Svalbard, Dec 21): sun below horizon -> sunRelativeAngle returns null
        val arcticWinter = ZonedDateTime.of(2026, 12, 21, 12, 0, 0, 0, arcticZone).toInstant()
        val polarNight = SolarPositionCalculator.calculate(
            instant = arcticWinter,
            latitude = 78.2232,
            longitude = 15.6267,
            zoneId = arcticZone,
        )
        assertTrue(polarNight.elevationDegrees < 0.0)
        assertNull(polarNight.sunriseEpochMillis)

        // Sun relative angle classification when sun is up
        val facingNorth = floatArrayOf(
            1f, 0f, 0f,
            0f, 0f, -1f,
            0f, 1f, 0f,
        )
        val northOrientation = CameraOrientationMath.compute(
            rotationMatrix = facingNorth,
            sensorAccuracy = SensorManager.SENSOR_STATUS_ACCURACY_HIGH,
            isFrontCamera = false,
            displayRotation = Surface.ROTATION_0,
            declinationDegrees = 0f,
            sampledAtEpochMillis = 1000L,
            sensorSource = "rotation_vector",
        )
        val toward = northOrientation.sunRelativeAngle(solarAzimuthDegrees = 20.0, solarElevationDegrees = 25.0)
        val side = northOrientation.sunRelativeAngle(solarAzimuthDegrees = 90.0, solarElevationDegrees = 25.0)
        val away = northOrientation.sunRelativeAngle(solarAzimuthDegrees = 175.0, solarElevationDegrees = 25.0)
        val belowHorizon = northOrientation.sunRelativeAngle(solarAzimuthDegrees = 20.0, solarElevationDegrees = -5.0)

        assertEquals(SunRelativeCategory.TOWARD, toward?.category)
        assertEquals(SunRelativeCategory.SIDE, side?.category)
        assertEquals(SunRelativeCategory.AWAY, away?.category)
        assertNull(belowHorizon)
    }

    @Test
    fun `legacy moment metadata json decodes cleanly without new fields`() {
        val legacyJson = """
            {
              "version": 1,
              "captureTimestampEpochMillis": 1700000000000,
              "timeZoneIdentifier": "Asia/Shanghai",
              "lightPeriod": "DAYLIGHT"
            }
        """.trimIndent()
        val parsed = Json { ignoreUnknownKeys = true }.decodeFromString<MomentMetadata>(legacyJson)
        assertEquals(1, parsed.version)
        assertEquals(LightPeriod.DAYLIGHT, parsed.lightPeriod)
        assertNull(parsed.solar)
        assertNull(parsed.ambientLight)
        assertNull(parsed.location)
        assertNull(parsed.lightPeriodSource)
    }
}
