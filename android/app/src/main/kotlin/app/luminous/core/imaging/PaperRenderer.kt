package app.luminous.core.imaging

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import app.luminous.models.PaperTemplate
import kotlin.math.max
import kotlin.math.min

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

    internal fun parseHexColor(hex: String): Int =
        runCatching { Color.parseColor(if (hex.startsWith("#")) hex else "#$hex") }
            .getOrDefault(Color.rgb(246, 243, 235))
}
