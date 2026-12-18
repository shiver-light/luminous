package app.luminous.core.acrosstime

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.Typeface
import app.luminous.core.imaging.FilmEngine
import app.luminous.core.imaging.FilmRenderQuality
import app.luminous.core.imaging.ImageOrientationHelper
import app.luminous.core.seasonal.ResolvedSeasonalRenderParameters
import app.luminous.models.FilmProfile
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Classic Half Frame renderer (3:4 x 2 -> 3:2 landscape contact frame #171816).
 */
object HalfFrameRenderer {
    suspend fun renderBitmap(
        firstBytes: ByteArray,
        secondBytes: ByteArray?,
        profile: FilmProfile?,
        secondProfile: FilmProfile? = null,
        firstSeed: Long,
        secondSeed: Long,
        firstAdjustments: app.luminous.core.imaging.ImageAdjustments = app.luminous.core.imaging.ImageAdjustments(),
        secondAdjustments: app.luminous.core.imaging.ImageAdjustments = app.luminous.core.imaging.ImageAdjustments(),
        firstSeasonalParams: ResolvedSeasonalRenderParameters? = null,
        secondSeasonalParams: ResolvedSeasonalRenderParameters? = null,
        firstDateLabel: String,
        secondDateLabel: String?,
        isFullResolution: Boolean,
    ): Bitmap? = withContext(Dispatchers.Default) {
        val resolvedSecondProfile = secondProfile ?: profile
        val frameW = if (isFullResolution) 1500 else 540
        val frameH = (frameW * 4f / 3f).roundToInt()
        val gap = (frameW * 0.008f).roundToInt().coerceAtLeast(2)
        val sidePad = (frameW * 0.016f).roundToInt().coerceAtLeast(6)
        val topPad = (frameW * 0.036f).roundToInt().coerceAtLeast(16)
        val bottomPad = (frameW * 0.072f).roundToInt().coerceAtLeast(28)

        val totalW = sidePad * 2 + frameW * 2 + gap
        val totalH = topPad + frameH + bottomPad

        val firstBmp = renderSingleHalf(
            bytes = firstBytes,
            targetW = frameW,
            targetH = frameH,
            profile = profile,
            adjustments = firstAdjustments,
            seed = firstSeed,
            seasonalParams = firstSeasonalParams,
            isFullResolution = isFullResolution,
        ) ?: return@withContext null

        val secondBmp = secondBytes?.let {
            renderSingleHalf(
                bytes = it,
                targetW = frameW,
                targetH = frameH,
                profile = resolvedSecondProfile,
                adjustments = secondAdjustments,
                seed = secondSeed,
                seasonalParams = secondSeasonalParams,
                isFullResolution = isFullResolution,
            )
        }

        val out = Bitmap.createBitmap(totalW, totalH, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(out)
        // #171816 classic film frame
        canvas.drawColor(Color.rgb(0x17, 0x18, 0x16))

        val leftRect = Rect(sidePad, topPad, sidePad + frameW, topPad + frameH)
        val rightRect = Rect(sidePad + frameW + gap, topPad, sidePad + frameW * 2 + gap, topPad + frameH)

        drawAspectFill(canvas, firstBmp, leftRect)
        firstBmp.recycle()

        if (secondBmp != null) {
            drawAspectFill(canvas, secondBmp, rightRect)
            secondBmp.recycle()
        } else {
            val emptyPaint = Paint().apply { color = Color.rgb(0x1E, 0x20, 0x1D) }
            canvas.drawRect(rightRect, emptyPaint)
            val numPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.argb(115, 0xB8, 0xA8, 0x90)
                textSize = frameW * 0.055f
                textAlign = Paint.Align.CENTER
                typeface = Typeface.MONOSPACE
            }
            val subPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.argb(95, 0xB8, 0xA8, 0x90)
                textSize = frameW * 0.020f
                textAlign = Paint.Align.CENTER
                letterSpacing = 0.14f
            }
            canvas.drawText("02", rightRect.exactCenterX(), rightRect.exactCenterY() - frameW * 0.012f, numPaint)
            canvas.drawText("NEXT FRAME", rightRect.exactCenterX(), rightRect.exactCenterY() + frameW * 0.032f, subPaint)
        }

        val markPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.argb(200, 0xB8, 0xA8, 0x90)
            textSize = max(11f, frameW * 0.022f)
            typeface = Typeface.MONOSPACE
            letterSpacing = 0.08f
        }
        val topY = topPad * 0.65f
        canvas.drawText("01A", leftRect.left.toFloat(), topY, markPaint)
        canvas.drawText("01B", rightRect.left.toFloat(), topY, markPaint)

        val bottomY = topPad + frameH + bottomPad * 0.62f
        canvas.drawText(firstDateLabel, leftRect.left.toFloat(), bottomY, markPaint)
        if (!secondDateLabel.isNullOrBlank()) {
            markPaint.textAlign = Paint.Align.RIGHT
            canvas.drawText(secondDateLabel, rightRect.right.toFloat(), bottomY, markPaint)
        }

        out
    }

    suspend fun renderJpeg(
        firstBytes: ByteArray,
        secondBytes: ByteArray?,
        profile: FilmProfile?,
        secondProfile: FilmProfile? = null,
        firstSeed: Long,
        secondSeed: Long,
        firstAdjustments: app.luminous.core.imaging.ImageAdjustments = app.luminous.core.imaging.ImageAdjustments(),
        secondAdjustments: app.luminous.core.imaging.ImageAdjustments = app.luminous.core.imaging.ImageAdjustments(),
        firstSeasonalParams: ResolvedSeasonalRenderParameters? = null,
        secondSeasonalParams: ResolvedSeasonalRenderParameters? = null,
        firstDateLabel: String,
        secondDateLabel: String?,
        isFullResolution: Boolean,
    ): ByteArray? = withContext(Dispatchers.Default) {
        val bmp = renderBitmap(
            firstBytes = firstBytes,
            secondBytes = secondBytes,
            profile = profile,
            secondProfile = secondProfile,
            firstSeed = firstSeed,
            secondSeed = secondSeed,
            firstAdjustments = firstAdjustments,
            secondAdjustments = secondAdjustments,
            firstSeasonalParams = firstSeasonalParams,
            secondSeasonalParams = secondSeasonalParams,
            firstDateLabel = firstDateLabel,
            secondDateLabel = secondDateLabel,
            isFullResolution = isFullResolution,
        ) ?: return@withContext null
        try {
            ByteArrayOutputStream().use { out ->
                bmp.compress(Bitmap.CompressFormat.JPEG, 92, out)
                out.toByteArray()
            }
        } finally {
            bmp.recycle()
        }
    }

    private suspend fun renderSingleHalf(
        bytes: ByteArray,
        targetW: Int,
        targetH: Int,
        profile: FilmProfile?,
        adjustments: app.luminous.core.imaging.ImageAdjustments,
        seed: Long,
        seasonalParams: ResolvedSeasonalRenderParameters?,
        isFullResolution: Boolean,
    ): Bitmap? {
        val effectiveProfile = profile ?: if (!adjustments.isIdentity) {
            app.luminous.core.storage.SharedAssetLoader.createOriginalFilmProfile()
        } else {
            null
        }
        if (effectiveProfile != null) {
            val borderless = effectiveProfile.copy(paperTemplate = null)
            val quality = if (isFullResolution) {
                FilmRenderQuality.FullResolution(includePaper = false)
            } else {
                FilmRenderQuality.Preview(maxDimension = max(targetW, targetH), includePaper = false)
            }
            FilmEngine.renderBitmap(
                imageBytes = bytes,
                profile = borderless,
                seed = seed,
                adjustments = adjustments,
                quality = quality,
                seasonalParams = seasonalParams,
            )?.let { return it }
        }
        return ImageOrientationHelper.decodeOrientedBitmap(bytes)
    }

    private fun drawAspectFill(canvas: Canvas, src: Bitmap, dst: Rect) {
        val srcRatio = src.width.toFloat() / max(src.height, 1).toFloat()
        val dstRatio = dst.width().toFloat() / max(dst.height(), 1).toFloat()
        val srcRect = if (srcRatio > dstRatio) {
            val cropW = (src.height * dstRatio).roundToInt().coerceAtMost(src.width)
            val left = (src.width - cropW) / 2
            Rect(left, 0, left + cropW, src.height)
        } else {
            val cropH = (src.width / dstRatio).roundToInt().coerceAtMost(src.height)
            val top = (src.height - cropH) / 2
            Rect(0, top, src.width, top + cropH)
        }
        canvas.drawBitmap(src, srcRect, dst, Paint(Paint.FILTER_BITMAP_FLAG))
    }
}
