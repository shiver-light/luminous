package app.luminous.core.storage

import android.graphics.Bitmap
import app.luminous.core.imaging.ImageOrientationHelper
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.util.UUID
import kotlin.math.max
import kotlin.math.roundToInt

data class SavedPhotoFiles(
    val originalName: String,
    val thumbnailName: String,
)

class PhotoStorageService(
    private val rootDir: File,
    private val thumbnailGenerator: (ByteArray) -> ByteArray = ::defaultThumbnailGenerator,
) {
    private val originalsDir = File(rootDir, "originals")
    private val thumbnailsDir = File(rootDir, "thumbnails")
    private val exportsDir = File(rootDir, "exports")

    init {
        originalsDir.mkdirs()
        thumbnailsDir.mkdirs()
        exportsDir.mkdirs()
    }

    suspend fun save(imageBytes: ByteArray): SavedPhotoFiles = withContext(Dispatchers.IO) {
        if (imageBytes.isEmpty()) throw IOException("Empty image bytes")
        val thumbBytes = thumbnailGenerator(imageBytes)
        if (thumbBytes.isEmpty()) throw IOException("Failed to generate thumbnail")

        val id = UUID.randomUUID().toString()
        val originalName = "$id.jpg"
        val thumbnailName = "$id.jpg"
        val originalFile = File(originalsDir, originalName)
        val thumbnailFile = File(thumbnailsDir, thumbnailName)

        try {
            atomicWrite(imageBytes, originalFile)
            atomicWrite(thumbBytes, thumbnailFile)
            SavedPhotoFiles(originalName = originalName, thumbnailName = thumbnailName)
        } catch (t: Throwable) {
            originalFile.delete()
            thumbnailFile.delete()
            throw t
        }
    }

    suspend fun readOriginal(name: String): ByteArray = withContext(Dispatchers.IO) {
        File(originalsDir, name).readBytes()
    }

    suspend fun readThumbnail(name: String): ByteArray = withContext(Dispatchers.IO) {
        File(thumbnailsDir, name).readBytes()
    }

    suspend fun delete(files: SavedPhotoFiles) = withContext(Dispatchers.IO) {
        File(originalsDir, files.originalName).delete()
        File(thumbnailsDir, files.thumbnailName).delete()
    }

    suspend fun saveExport(data: ByteArray, extension: String = "jpg", fileName: String? = null): File = withContext(Dispatchers.IO) {
        val baseName = fileName ?: UUID.randomUUID().toString()
        val target = File(exportsDir, "$baseName.$extension")
        atomicWrite(data, target)
        target
    }

    suspend fun usageBytes(): Long = withContext(Dispatchers.IO) {
        directorySize(originalsDir) + directorySize(thumbnailsDir) + directorySize(exportsDir)
    }

    suspend fun exportCacheBytes(): Long = withContext(Dispatchers.IO) {
        directorySize(exportsDir)
    }

    suspend fun clearExportCache() = withContext(Dispatchers.IO) {
        exportsDir.listFiles()?.forEach { it.deleteRecursively() }
        Unit
    }

    private fun atomicWrite(data: ByteArray, destination: File) {
        destination.parentFile?.mkdirs()
        val temp = File(destination.parentFile, ".tmp-${UUID.randomUUID()}")
        try {
            temp.writeBytes(data)
            if (!temp.renameTo(destination)) {
                throw IOException("Failed atomic rename to ${destination.name}")
            }
        } finally {
            if (temp.exists()) temp.delete()
        }
    }

    private fun directorySize(dir: File): Long {
        if (!dir.exists()) return 0L
        return dir.walkTopDown().filter { it.isFile }.sumOf { it.length() }
    }

    companion object {
        fun defaultThumbnailGenerator(imageBytes: ByteArray): ByteArray {
            val decoded = ImageOrientationHelper.decodeOrientedBitmap(imageBytes)
                ?: throw IOException("Invalid image data")
            val maxDim = max(decoded.width, decoded.height)
            val scaled = if (maxDim > 480) {
                val ratio = 480f / maxDim.toFloat()
                val w = max(1, (decoded.width * ratio).roundToInt())
                val h = max(1, (decoded.height * ratio).roundToInt())
                Bitmap.createScaledBitmap(decoded, w, h, true).also {
                    if (it !== decoded) decoded.recycle()
                }
            } else {
                decoded
            }
            return ByteArrayOutputStream().use { out ->
                scaled.compress(Bitmap.CompressFormat.JPEG, 82, out)
                scaled.recycle()
                out.toByteArray()
            }
        }
    }
}
