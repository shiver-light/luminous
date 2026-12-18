package app.luminous.core.imaging

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import app.luminous.models.PaperTemplate
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

enum class PaperMode(val wireValue: String) {
    BUILT_IN("builtIn"),
    AUTO("auto"),
    NONE("none"),
}

enum class AutoPaperTemplateId(val id: String, val title: String, val subtitle: String) {
    CLASSIC("classic", "Classic", "经典留白"),
    MINIMAL("minimal", "Minimal", "极简细边"),
    GALLERY("gallery", "Gallery", "画廊宽幅");

    companion object {
        fun fromId(id: String?): AutoPaperTemplateId =
            entries.firstOrNull { it.id == id } ?: CLASSIC
    }
}

data class AutoPaperTemplate(
    val id: String,
    val title: String,
    val subtitle: String,
    val topRatio: Float,
    val sideRatio: Float,
    val bottomRatio: Float,
    val paperHex: String,
    val embossOpacity: Double,
    val textureOpacity: Double,
)

object AutoPaperCatalog {
    val classic = AutoPaperTemplate(
        id = "classic",
        title = "Classic",
        subtitle = "经典留白",
        topRatio = 0.04f,
        sideRatio = 0.04f,
        bottomRatio = 0.14f,
        paperHex = "#F7F4ED",
        embossOpacity = 0.030,
        textureOpacity = 0.020,
    )
    val minimal = AutoPaperTemplate(
        id = "minimal",
        title = "Minimal",
        subtitle = "极简细边",
        topRatio = 0.025f,
        sideRatio = 0.025f,
        bottomRatio = 0.025f,
        paperHex = "#F9F8F3",
        embossOpacity = 0.020,
        textureOpacity = 0.015,
    )
    val gallery = AutoPaperTemplate(
        id = "gallery",
        title = "Gallery",
        subtitle = "画廊宽幅",
        topRatio = 0.08f,
        sideRatio = 0.08f,
        bottomRatio = 0.10f,
        paperHex = "#FAF9F5",
        embossOpacity = 0.025,
        textureOpacity = 0.018,
    )

    val allTemplates: List<AutoPaperTemplate> = listOf(classic, minimal, gallery)

    fun template(id: String?): AutoPaperTemplate = when (AutoPaperTemplateId.fromId(id)) {
        AutoPaperTemplateId.CLASSIC -> classic
        AutoPaperTemplateId.MINIMAL -> minimal
        AutoPaperTemplateId.GALLERY -> gallery
    }
}

object PaperRenderer {
    fun composite(
        photo: Bitmap,
        template: PaperTemplate,
        seed: Long,
    ): Bitmap {
        val outWidth = max(template.outputWidth, 1)
        val outHeight = max(template.outputHeight, 1)
        val result = Bitmap.createBitmap(outWidth, outHeight, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(result)

        // 1. Warm off-white instant paper base
        val baseColor = parseHexColor(template.paperHex)
        canvas.drawColor(baseColor)

        // 2. Fine emulsion & paper fiber micro-texture via deterministic SplitMix64
        val rng = SplitMix64(seed.toULong() xor 0x13572468uL)
        val grainCount = (outWidth.toDouble() * outHeight.toDouble() * 0.0008).toInt()
        val texAlpha = min(max(template.emulsionTextureOpacity, 0.01), 0.08).toFloat()
        val darkPaint = Paint().apply {
            color = Color.argb((texAlpha * 0.85f * 255f).toInt().coerceIn(0, 255), 0, 0, 0)
            style = Paint.Style.FILL
        }
        val lightPaint = Paint().apply {
            color = Color.argb((texAlpha * 1.10f * 255f).toInt().coerceIn(0, 255), 255, 255, 255)
            style = Paint.Style.FILL
        }

        for (i in 0 until grainCount) {
            val x = (rng.next() % outWidth.toULong()).toFloat()
            val y = (rng.next() % outHeight.toULong()).toFloat()
            val isDark = (rng.next() % 2uL) == 0uL
            canvas.drawRect(x, y, x + 2f, y + 2f, if (isDark) darkPaint else lightPaint)
        }

        // 3. Draw rendered film image into top-down imaging window
        val dstRect = Rect(
            template.leftInset,
            template.topInset,
            template.leftInset + template.imageWidth,
            template.topInset + template.imageHeight,
        )
        val imagePaint = Paint(Paint.FILTER_BITMAP_FLAG or Paint.DITHER_FLAG)
        canvas.drawBitmap(photo, null, dstRect, imagePaint)

        // 4. Subtle encapsulation / border emboss
        val borderAlpha = min(max(template.embossOpacity, 0.02), 0.12).toFloat()
        val embossPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.argb((borderAlpha * 255f).toInt().coerceIn(0, 255), 0, 0, 0)
            style = Paint.Style.STROKE
            strokeWidth = 2f
        }
        canvas.drawRect(
            (dstRect.left - 1).toFloat(),
            (dstRect.top - 1).toFloat(),
            (dstRect.right + 1).toFloat(),
            (dstRect.bottom + 1).toFloat(),
            embossPaint,
        )

        if (template.templateKind == "classic" || template.templateKind == "spectra") {
            val bevelPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.argb((borderAlpha * 1.4f * 255f).toInt().coerceIn(0, 255), 255, 255, 255)
                style = Paint.Style.STROKE
                strokeWidth = 1.5f
            }
            val y = dstRect.bottom + 1.5f
            canvas.drawLine(dstRect.left.toFloat(), y, dstRect.right.toFloat(), y, bevelPaint)
        } else if (template.templateKind == "peelApart") {
            val outerPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.argb((borderAlpha * 0.45f * 255f).toInt().coerceIn(0, 255), 0, 0, 0)
                style = Paint.Style.STROKE
                strokeWidth = 1f
            }
            canvas.drawRect(12f, 12f, (outWidth - 12).toFloat(), (outHeight - 12).toFloat(), outerPaint)
        }

        return result
    }

    /**
     * Computes non-cropping canvas expansion parameters from the image's short edge.
     */
    fun dynamicTemplate(imageWidth: Int, imageHeight: Int, template: AutoPaperTemplate): PaperTemplate {
        val w = max(imageWidth, 1)
        val h = max(imageHeight, 1)
        val shortEdge = min(w, h).toFloat()
        val side = max(1, (shortEdge * template.sideRatio).roundToInt())
        val top = max(1, (shortEdge * template.topRatio).roundToInt())
        val bottom = max(1, (shortEdge * template.bottomRatio).roundToInt())
        return PaperTemplate(
            id = template.id,
            templateKind = "classic",
            outputWidth = w + side * 2,
            outputHeight = h + top + bottom,
            imageWidth = w,
            imageHeight = h,
            leftInset = side,
            topInset = top,
            bottomInset = bottom,
            paperHex = template.paperHex,
            embossOpacity = template.embossOpacity,
            emulsionTextureOpacity = template.textureOpacity,
            simulatedDevelopmentSeconds = 0,
        )
    }

    fun compositeAutoPaper(photo: Bitmap, template: AutoPaperTemplate, seed: Long = 1L): Bitmap {
        val dynamic = dynamicTemplate(photo.width, photo.height, template)
        return composite(photo, dynamic, seed)
    }

    internal fun parseHexColor(hex: String): Int =
        runCatching { Color.parseColor(if (hex.startsWith("#")) hex else "#$hex") }
            .getOrDefault(Color.rgb(246, 243, 235))
}
