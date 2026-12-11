package app.luminous.models

import kotlinx.serialization.Serializable

@Serializable
enum class PerspectiveCategory(val chineseTitle: String, val descriptionText: String) {
    LOOKING_DOWN("俯视", "今天，你低头寻找细节。"),
    EYE_LEVEL("平视", "今天，你平视着眼前的生活。"),
    LOOKING_UP("仰望", "今天，你抬头看了世界。");

    companion object {
        fun classify(elevationDegrees: Double): PerspectiveCategory = when {
            elevationDegrees < -10.0 -> LOOKING_DOWN
            elevationDegrees > 10.0 -> LOOKING_UP
            else -> EYE_LEVEL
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
}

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
    val exif: ExifMetadata? = null,
)
