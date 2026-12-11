package app.luminous.features.momentarchive

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.Typeface
import app.luminous.models.MomentMetadata
import java.io.ByteArrayOutputStream
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

object MomentShareCardRenderer {
    fun renderLongCardJpeg(
        dayKey: String,
        archiveNumber: Int?,
        promptTitle: String,
        filmName: String?,
        photo: Bitmap?,
        moment: MomentMetadata?,
    ): ByteArray {
        val width = 1080
        val height = 1640
        val out = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(out)
        canvas.drawColor(Color.rgb(248, 247, 244))

        val eyebrowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.rgb(133, 142, 128)
            textSize = 28f
            typeface = Typeface.create(Typeface.SANS_SERIF, Typeface.NORMAL)
        }
        val titlePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.rgb(34, 40, 34)
            textSize = 54f
            typeface = Typeface.create(Typeface.SERIF, Typeface.NORMAL)
        }
        val bodyPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.rgb(34, 40, 34)
            textSize = 34f
            typeface = Typeface.create(Typeface.SANS_SERIF, Typeface.NORMAL)
        }
        val dividerPaint = Paint().apply {
            color = Color.rgb(218, 221, 212)
            strokeWidth = 2f
        }

        val archiveLabel = archiveNumber?.let { String.format("ARCHIVE NO. %03d", it) } ?: "MOMENT ARCHIVE"
        canvas.drawText("$archiveLabel · ${dayKey.replace("-", ".")}", 80f, 110f, eyebrowPaint)
        canvas.drawText(promptTitle, 80f, 185f, titlePaint)
        canvas.drawLine(80f, 225f, width - 80f, 225f, dividerPaint)

        var yCursor = 270f
        if (photo != null) {
            val targetW = width - 160
            val targetH = (targetW.toFloat() * photo.height / photo.width.coerceAtLeast(1)).toInt().coerceAtMost(920)
            val dst = Rect(80, yCursor.toInt(), 80 + targetW, yCursor.toInt() + targetH)
            canvas.drawBitmap(photo, null, dst, Paint(Paint.FILTER_BITMAP_FLAG))
            yCursor += targetH + 64f
        }

        val lines = buildList {
            filmName?.let { add("胶片：$it") }
            moment?.let { m ->
                val timeStr = Instant.ofEpochMilli(m.captureTimestampEpochMillis)
                    .atZone(ZoneId.of(m.timeZoneIdentifier))
                    .toLocalTime()
                    .format(DateTimeFormatter.ofPattern("HH:mm"))
                add("拍摄时间：$timeStr (${m.timeZoneIdentifier})")
                m.lightPeriod?.let { add("光照时段：${it.chineseName} (${it.englishName})") }
                m.lunar?.let { add("月相：${it.phase.chineseName} · ${it.illuminationPercent.toInt()}%") }
                m.orientation?.let { o ->
                    val dir = listOfNotNull(o.chineseDirection, o.clockLabel).joinToString(" · ")
                    if (dir.isNotEmpty()) add("方向：$dir")
                    add("视角：${o.perspectiveCategory.chineseTitle}")
                }
                m.exif?.let { ex ->
                    val exifSummary = listOfNotNull(
                        ex.focalLengthMm,
                        ex.aperture,
                        ex.exposureTime,
                        ex.iso?.let { "ISO $it" },
                    ).joinToString(" · ")
                    if (exifSummary.isNotEmpty()) add("参数：$exifSummary")
                }
            }
        }

        for (line in lines) {
            canvas.drawText(line, 80f, yCursor, bodyPaint)
            yCursor += 52f
        }

        canvas.drawLine(80f, height - 120f, width - 80f, height - 120f, dividerPaint)
        canvas.drawText("Luminous. 灵光摄影", 80f, height - 70f, eyebrowPaint)

        return ByteArrayOutputStream().use { stream ->
            out.compress(Bitmap.CompressFormat.JPEG, 92, stream)
            out.recycle()
            stream.toByteArray()
        }
    }
}
