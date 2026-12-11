package app.luminous.core.archive

import androidx.exifinterface.media.ExifInterface
import app.luminous.models.ExifMetadata
import java.io.ByteArrayInputStream
import kotlin.math.roundToInt

object ExifExtractor {
    fun extract(jpegBytes: ByteArray): ExifMetadata? = runCatching {
        ByteArrayInputStream(jpegBytes).use { stream ->
            val exif = ExifInterface(stream)
            val focal = exif.getAttributeDouble(ExifInterface.TAG_FOCAL_LENGTH, -1.0)
                .takeIf { it > 0.0 }
                ?.let { "${it.roundToInt()}mm" }

            val aperture = exif.getAttributeDouble(ExifInterface.TAG_F_NUMBER, -1.0)
                .takeIf { it > 0.0 }
                ?.let { String.format("f/%.1f", it) }

            val exposureRaw = exif.getAttributeDouble(ExifInterface.TAG_EXPOSURE_TIME, -1.0)
                .takeIf { it > 0.0 }
                ?.let { sec ->
                    if (sec >= 1.0) String.format("%.1fs", sec)
                    else "1/${(1.0 / sec).roundToInt().coerceAtLeast(1)}s"
                }

            val iso = exif.getAttributeInt(ExifInterface.TAG_PHOTOGRAPHIC_SENSITIVITY, -1)
                .takeIf { it > 0 }

            val model = exif.getAttribute(ExifInterface.TAG_MODEL)?.trim()?.takeIf { it.isNotEmpty() }

            if (focal == null && aperture == null && exposureRaw == null && iso == null && model == null) {
                null
            } else {
                ExifMetadata(
                    focalLengthMm = focal,
                    aperture = aperture,
                    exposureTime = exposureRaw,
                    iso = iso,
                    deviceModel = model,
                )
            }
        }
    }.getOrNull()
}
