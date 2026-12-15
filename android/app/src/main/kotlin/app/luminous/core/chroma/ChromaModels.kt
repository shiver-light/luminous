package app.luminous.core.chroma

import androidx.compose.ui.graphics.Color
import kotlinx.serialization.Serializable
import kotlin.math.cbrt
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sqrt

@Serializable
enum class ChromaAnalysisStatus(val raw: String) {
    PENDING("pending"),
    PROCESSING("processing"),
    COMPLETED("completed"),
    FAILED("failed"),
}

@Serializable
data class ChromaSignature(
    val schemaVersion: Int = 1,
    val algorithmVersion: Int = 1,
    val paletteVersion: Int = 1,
    val sourceImageID: String? = null,
    val sourceFingerprint: String? = null,
    val sourceRenderVersion: Int = 1,
    val representativeHex: String,
    val red: Int,
    val green: Int,
    val blue: Int,
    val colorNameID: String,
    val colorNameZh: String,
    val colorNameEn: String,
    val referenceHex: String,
    val matchDistance: Double,
    val analyzedAtEpochMillis: Long,
    val analysisStatus: ChromaAnalysisStatus = ChromaAnalysisStatus.COMPLETED,
) {
    val composeColor: Color
        get() = Color(red = red.coerceIn(0, 255), green = green.coerceIn(0, 255), blue = blue.coerceIn(0, 255))

    val prefersDarkForeground: Boolean
        get() {
            val rl = ChromaOKLab.srgbToLinear(red / 255.0)
            val gl = ChromaOKLab.srgbToLinear(green / 255.0)
            val bl = ChromaOKLab.srgbToLinear(blue / 255.0)
            val luminance = 0.2126 * rl + 0.7152 * gl + 0.0722 * bl
            val contrastWithDark = (luminance + 0.05) / 0.055
            val contrastWithLight = 1.05 / (luminance + 0.05)
            return contrastWithDark >= contrastWithLight
        }
}

@Serializable
data class ChromaPaletteColor(
    val id: String,
    val hex: String,
    val nameZh: String,
    val nameEn: String,
    val family: String,
    val paletteVersion: Int = 1,
)

@Serializable
data class ChromaScoringWeights(
    val area: Double = 0.45,
    val chroma: Double = 0.25,
    val saliency: Double = 0.20,
    val lightness: Double = 0.10,
)

@Serializable
data class ChromaAnalysisConfig(
    val schemaVersion: Int = 1,
    val algorithmVersion: Int = 1,
    val paletteVersion: Int = 1,
    val maxAnalysisDimension: Int = 256,
    val initialClusterCount: Int = 8,
    val maximumIterations: Int = 16,
    val convergenceThreshold: Double = 0.001,
    val mergeDistance: Double = 0.035,
    val minimumClusterRatio: Double = 0.008,
    val scoringWeights: ChromaScoringWeights = ChromaScoringWeights(),
    val chromaReference: Double = 0.18,
    val lowChromaImageThreshold: Double = 0.028,
    val neutralMatchChromaThreshold: Double = 0.018,
    val aggregationClusterCount: Int = 4,
    val dissolveAnimationMs: Int = 350,
)

data class ChromaOKLab(
    val l: Double,
    val a: Double,
    val b: Double,
) {
    val chroma: Double
        get() = sqrt(a * a + b * b)

    fun distanceTo(other: ChromaOKLab): Double {
        val dl = l - other.l
        val da = a - other.a
        val db = b - other.b
        return sqrt(dl * dl + da * da + db * db)
    }

    companion object {
        fun srgbToLinear(c: Double): Double {
            val clamped = min(max(c, 0.0), 1.0)
            return if (clamped <= 0.04045) clamped / 12.92 else ((clamped + 0.055) / 1.055).pow(2.4)
        }

        fun fromSRGB(r: Double, g: Double, b: Double): ChromaOKLab {
            val rl = srgbToLinear(r)
            val gl = srgbToLinear(g)
            val bl = srgbToLinear(b)

            val l = 0.4122214708 * rl + 0.5363325363 * gl + 0.0514459929 * bl
            val m = 0.2119034982 * rl + 0.6806995451 * gl + 0.1073969566 * bl
            val s = 0.0883024619 * rl + 0.2817188376 * gl + 0.6299787005 * bl

            val lPrime = cbrt(max(l, 0.0))
            val mPrime = cbrt(max(m, 0.0))
            val sPrime = cbrt(max(s, 0.0))

            return ChromaOKLab(
                l = 0.2104542553 * lPrime + 0.7936177850 * mPrime - 0.0040720468 * sPrime,
                a = 1.9779984951 * lPrime - 2.4285922050 * mPrime + 0.4505937099 * sPrime,
                b = 0.0259040371 * lPrime + 0.7827717662 * mPrime - 0.8086757660 * sPrime,
            )
        }

        fun fromHex(hex: String): ChromaOKLab? {
            val cleaned = hex.trim().removePrefix("#")
            if (cleaned.length != 6) return null
            val rgb = cleaned.toLongOrNull(16) ?: return null
            val r = ((rgb shr 16) and 0xFF).toDouble() / 255.0
            val g = ((rgb shr 8) and 0xFF).toDouble() / 255.0
            val b = (rgb and 0xFF).toDouble() / 255.0
            return fromSRGB(r, g, b)
        }
    }
}

data class ChromaCandidateDebug(
    val hex: String,
    val red: Int,
    val green: Int,
    val blue: Int,
    val pixelRatio: Double,
    val areaScore: Double,
    val chromaScore: Double,
    val saliencyScore: Double,
    val lightnessScore: Double,
    val totalScore: Double,
)

data class ChromaAnalysisDebugResult(
    val signature: ChromaSignature,
    val initialClusterCount: Int,
    val mergedCandidates: List<ChromaCandidateDebug>,
    val sampleCount: Int,
    val durationMs: Double,
)
