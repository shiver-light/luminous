package app.luminous.core.imaging

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.Paint
import android.graphics.Rect
import app.luminous.core.seasonal.ResolvedSeasonalRenderParameters
import app.luminous.core.storage.SharedAssetLoader
import app.luminous.models.FilmProfile
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import kotlin.math.max
import kotlin.math.roundToInt

sealed interface FilmRenderQuality {
    data class Preview(val maxDimension: Int = 720, val includePaper: Boolean = true) : FilmRenderQuality
    data class FullResolution(val includePaper: Boolean = true) : FilmRenderQuality
}

object FilmEngine {
    suspend fun renderBitmap(
        imageBytes: ByteArray,
        profile: FilmProfile,
        seed: Long,
        adjustments: ImageAdjustments = ImageAdjustments(),
        quality: FilmRenderQuality = FilmRenderQuality.Preview(),
        seasonalParams: ResolvedSeasonalRenderParameters? = null,
    ): Bitmap? = withContext(Dispatchers.Default) {
        val decoded = ImageOrientationHelper.decodeOrientedBitmap(imageBytes) ?: return@withContext null
        if (profile.id == SharedAssetLoader.ORIGINAL_FILM_ID && adjustments == ImageAdjustments()) {
            if (quality is FilmRenderQuality.Preview && max(decoded.width, decoded.height) > quality.maxDimension) {
                val scale = quality.maxDimension.toFloat() / max(decoded.width, decoded.height).toFloat()
                val w = (decoded.width * scale).roundToInt().coerceAtLeast(1)
                val h = (decoded.height * scale).roundToInt().coerceAtLeast(1)
                val scaled = Bitmap.createScaledBitmap(decoded, w, h, true)
                if (scaled !== decoded) decoded.recycle()
                return@withContext scaled
            }
            return@withContext decoded
        }
        try {
            val (targetWidth, targetHeight, includePaper, isFullRes) = when (quality) {
                is FilmRenderQuality.Preview -> {
                    val template = profile.paperTemplate
                    if (template != null) {
                        val aspect = template.imageWidth.toFloat() / max(template.imageHeight, 1).toFloat()
                        val w = if (aspect >= 1f) quality.maxDimension else (quality.maxDimension * aspect).roundToInt()
                        val h = if (aspect >= 1f) (quality.maxDimension / aspect).roundToInt() else quality.maxDimension
                        Quad(w, h, quality.includePaper, false)
                    } else {
                        Quad(decoded.width, decoded.height, quality.includePaper, false)
                    }
                }
                is FilmRenderQuality.FullResolution -> {
                    val template = profile.paperTemplate
                    if (template != null) {
                        Quad(template.imageWidth, template.imageHeight, quality.includePaper, true)
                    } else {
                        Quad(decoded.width, decoded.height, quality.includePaper, true)
                    }
                }
            }

            val cropped = aspectFillCrop(decoded, targetWidth, targetHeight)
            val glRendered = FilmGlRenderer.render(
                input = cropped,
                profile = profile,
                seed = seed,
                adjustments = adjustments,
                isFullResolution = isFullRes,
                seasonalParams = seasonalParams,
            ) ?: fallbackColorMatrixRender(cropped, profile, adjustments)

            if (glRendered !== cropped) cropped.recycle()

            val template = profile.paperTemplate
            if (includePaper && template != null) {
                val paperResult = PaperRenderer.composite(glRendered, template, seed)
                glRendered.recycle()
                paperResult
            } else if (includePaper && adjustments.autoPaperEnabled) {
                val autoTemplate = AutoPaperCatalog.template(adjustments.autoPaperTemplateId)
                val paperResult = PaperRenderer.compositeAutoPaper(glRendered, autoTemplate, seed)
                glRendered.recycle()
                paperResult
            } else {
                glRendered
            }
        } finally {
            decoded.recycle()
        }
    }

    suspend fun renderJpeg(
        imageBytes: ByteArray,
        profile: FilmProfile,
        seed: Long,
        adjustments: ImageAdjustments = ImageAdjustments(),
        quality: FilmRenderQuality = FilmRenderQuality.FullResolution(),
        seasonalParams: ResolvedSeasonalRenderParameters? = null,
    ): ByteArray? = withContext(Dispatchers.Default) {
        val bitmap = renderBitmap(imageBytes, profile, seed, adjustments, quality, seasonalParams) ?: return@withContext null
        try {
            ByteArrayOutputStream().use { out ->
                bitmap.compress(Bitmap.CompressFormat.JPEG, 92, out)
                out.toByteArray()
            }
        } finally {
            bitmap.recycle()
        }
    }

    internal fun aspectFillCrop(source: Bitmap, targetWidth: Int, targetHeight: Int): Bitmap {
        val srcW = source.width.toFloat()
        val srcH = source.height.toFloat()
        val scale = max(targetWidth / srcW, targetHeight / srcH)
        val scaledW = (srcW * scale).roundToInt().coerceAtLeast(targetWidth)
        val scaledH = (srcH * scale).roundToInt().coerceAtLeast(targetHeight)
        val left = (scaledW - targetWidth) / 2
        val top = (scaledH - targetHeight) / 2

        val out = Bitmap.createBitmap(targetWidth, targetHeight, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(out)
        val dst = Rect(-left, -top, scaledW - left, scaledH - top)
        canvas.drawBitmap(source, null, dst, Paint(Paint.FILTER_BITMAP_FLAG))
        return out
    }

    private fun fallbackColorMatrixRender(
        source: Bitmap,
        profile: FilmProfile,
        adjustments: ImageAdjustments,
    ): Bitmap {
        val out = Bitmap.createBitmap(source.width, source.height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(out)
        val cm = ColorMatrix().apply {
            setSaturation((profile.saturation * adjustments.saturation).toFloat())
        }
        val paint = Paint(Paint.FILTER_BITMAP_FLAG).apply {
            colorFilter = ColorMatrixColorFilter(cm)
        }
        canvas.drawBitmap(source, 0f, 0f, paint)
        return out
    }

    private data class Quad<A, B, C, D>(val first: A, val second: B, val third: C, val fourth: D)
}
