package app.luminous.models

import app.luminous.core.seasonal.DevelopmentSnapshot
import kotlinx.serialization.Serializable
import kotlin.math.abs
import kotlin.math.acos
import kotlin.math.cos
import kotlin.math.sin

object PerspectiveThresholds {
    const val LOOKING_DOWN_MAX_DEGREES = -10.0
    const val LOOKING_UP_MIN_DEGREES = 10.0
    const val GROUNDWARD_MAX_DEGREES = -60.0
    const val SKYWARD_MIN_DEGREES = 60.0
    const val VERTICAL_AZIMUTH_CUTOFF_DEGREES = 78.0
    const val MIN_HORIZONTAL_PROJECTION = 0.2
}

@Serializable
enum class PerspectiveCategory(val chineseTitle: String, val descriptionText: String) {
    LOOKING_DOWN("俯视", "今天，你低头寻找细节。"),
    EYE_LEVEL("平视", "今天，你平视着眼前的生活。"),
    LOOKING_UP("仰望", "今天，你抬头看了世界。");

    companion object {
        fun classify(elevationDegrees: Double): PerspectiveCategory = when {
            elevationDegrees < PerspectiveThresholds.LOOKING_DOWN_MAX_DEGREES -> LOOKING_DOWN
            elevationDegrees > PerspectiveThresholds.LOOKING_UP_MIN_DEGREES -> LOOKING_UP
            else -> EYE_LEVEL
        }

        fun detailedTitle(elevationDegrees: Double): String = when {
            elevationDegrees < PerspectiveThresholds.GROUNDWARD_MAX_DEGREES -> "朝向地面"
            elevationDegrees < PerspectiveThresholds.LOOKING_DOWN_MAX_DEGREES -> "俯拍"
            elevationDegrees > PerspectiveThresholds.SKYWARD_MIN_DEGREES -> "朝向天空"
            elevationDegrees > PerspectiveThresholds.LOOKING_UP_MIN_DEGREES -> "仰拍"
            else -> "平视"
        }
    }
}

@Serializable
enum class DirectionReferenceFrame {
    TRUE_NORTH,
    MAGNETIC_NORTH,
    UNAVAILABLE,
}

@Serializable
data class CameraOrientationMetadata(
    val azimuthDegrees: Double? = null,
    val elevationDegrees: Double,
    val rollDegrees: Double,
    val headingAccuracy: Double? = null,
    val referenceFrame: DirectionReferenceFrame = DirectionReferenceFrame.UNAVAILABLE,
    val sampledAtEpochMillis: Long,
    val isValid: Boolean,
    val rollReliable: Boolean = true,
    val cameraFacing: String? = null,
    val sensorSource: String? = null,
    val timeDeltaMillis: Long? = null,
) {
    val normalizedAzimuth: Double?
        get() {
            val az = azimuthDegrees ?: return null
            if (!isValid || referenceFrame == DirectionReferenceFrame.UNAVAILABLE) return null
            val mod = az % 360.0
            return if (mod < 0.0) mod + 360.0 else mod
        }

    val chineseDirection: String?
        get() {
            val az = normalizedAzimuth ?: return null
            val names = listOf("北", "东北", "东", "东南", "南", "西南", "西", "西北")
            val index = (((az + 22.5) % 360.0) / 45.0).toInt()
            return names[index % 8]
        }

    val englishAbbreviation: String?
        get() {
            val az = normalizedAzimuth ?: return null
            val codes = listOf("N", "NE", "E", "SE", "S", "SW", "W", "NW")
            val index = (((az + 22.5) % 360.0) / 45.0).toInt()
            return codes[index % 8]
        }

    val clockHour: Int?
        get() {
            val az = normalizedAzimuth ?: return null
            val shifted = (az + 15.0) % 360.0
            val hour = (shifted / 30.0).toInt()
            return if (hour == 0) 12 else hour
        }

    val clockLabel: String?
        get() = clockHour?.let { "${it}点钟方向" }

    val perspectiveCategory: PerspectiveCategory
        get() = PerspectiveCategory.classify(elevationDegrees)

    val detailedPerspectiveTitle: String
        get() = PerspectiveCategory.detailedTitle(elevationDegrees)

    fun sunRelativeAngle(
        solarAzimuthDegrees: Double,
        solarElevationDegrees: Double,
    ): SunRelativeDirection? {
        if (solarElevationDegrees <= 0.0) return null
        val camAz = normalizedAzimuth ?: return null
        var diff = abs(camAz - solarAzimuthDegrees) % 360.0
        if (diff > 180.0) diff = 360.0 - diff
        val camElevRad = Math.toRadians(elevationDegrees)
        val camAzRad = Math.toRadians(camAz)
        val sunElevRad = Math.toRadians(solarElevationDegrees)
        val sunAzRad = Math.toRadians(solarAzimuthDegrees)
        val dot = (
            cos(camElevRad) * sin(camAzRad) * cos(sunElevRad) * sin(sunAzRad) +
                cos(camElevRad) * cos(camAzRad) * cos(sunElevRad) * cos(sunAzRad) +
                sin(camElevRad) * sin(sunElevRad)
            ).coerceIn(-1.0, 1.0)
        val angle3D = Math.toDegrees(acos(dot))
        val relation = when {
            diff <= 45.0 -> SunRelativeCategory.TOWARD
            diff <= 135.0 -> SunRelativeCategory.SIDE
            else -> SunRelativeCategory.AWAY
        }
        return SunRelativeDirection(
            category = relation,
            horizontalAngleDegrees = diff,
            angle3DDegrees = angle3D,
        )
    }
}

enum class SunRelativeCategory(val chineseLabel: String) {
    TOWARD("朝向太阳"),
    SIDE("侧向太阳"),
    AWAY("背向太阳"),
}

data class SunRelativeDirection(
    val category: SunRelativeCategory,
    val horizontalAngleDegrees: Double,
    val angle3DDegrees: Double,
)

@Serializable
enum class LunarPhaseType(val chineseName: String) {
    NEW_MOON("新月"),
    WAXING_CRESCENT("蛾眉月"),
    FIRST_QUARTER("上弦月"),
    WAXING_GIBBOUS("盈凸月"),
    FULL_MOON("满月"),
    WANING_GIBBOUS("亏凸月"),
    LAST_QUARTER("下弦月"),
    WANING_CRESCENT("残月"),
}

@Serializable
data class LunarMetadata(
    val phase: LunarPhaseType,
    val illuminationPercent: Double,
    val lunarAgeDays: Double,
    val calculationVersion: Int = 1,
)

@Serializable
enum class LightPeriod(val chineseName: String, val englishName: String) {
    NIGHT("深夜", "NIGHT"),
    DAWN("黎明", "DAWN"),
    BLUE_HOUR("蓝调时刻", "BLUE HOUR"),
    GOLDEN_HOUR("黄金时刻", "GOLDEN HOUR"),
    MORNING("清晨", "MORNING"),
    DAYLIGHT("日间", "DAYLIGHT"),
    NOON("正午", "NOON"),
    DUSK("黄昏", "DUSK"),
}

@Serializable
enum class LightPeriodSource {
    SOLAR_ELEVATION,
    LOCAL_TIME_ESTIMATE,
}

@Serializable
data class SolarMetadata(
    val azimuthDegrees: Double,
    val elevationDegrees: Double,
    val sunriseEpochMillis: Long? = null,
    val sunsetEpochMillis: Long? = null,
    val solarNoonEpochMillis: Long? = null,
    val lightPeriod: LightPeriod,
    val minutesToSunriseOrSunset: Int? = null,
    val calculationVersion: Int = 1,
    val isCalculatedOnly: Boolean = true,
)

@Serializable
data class AmbientLightMetadata(
    val lux: Float,
    val sampledAtEpochMillis: Long,
    val source: String = "TYPE_LIGHT",
)

@Serializable
data class LocationMetadata(
    val latitude: Double? = null,
    val longitude: Double? = null,
    val altitudeMeters: Double? = null,
    val horizontalAccuracyMeters: Double? = null,
    val sampledAtEpochMillis: Long? = null,
)

@Serializable
data class ExifMetadata(
    val focalLengthMm: String? = null,
    val aperture: String? = null,
    val exposureTime: String? = null,
    val iso: Int? = null,
    val deviceModel: String? = null,
)

@Serializable
data class MomentMetadata(
    val version: Int = 1,
    val captureTimestampEpochMillis: Long,
    val timeZoneIdentifier: String,
    val orientation: CameraOrientationMetadata? = null,
    val lunar: LunarMetadata? = null,
    val lightPeriod: LightPeriod? = null,
    val lightPeriodSource: LightPeriodSource? = null,
    val solar: SolarMetadata? = null,
    val ambientLight: AmbientLightMetadata? = null,
    val location: LocationMetadata? = null,
    val exif: ExifMetadata? = null,
    val developmentSnapshot: DevelopmentSnapshot? = null,
)
