package app.luminous.core.storage

import android.content.Context
import app.luminous.models.FilmCurvePoint
import app.luminous.models.FilmPresetsCatalog
import app.luminous.models.FilmProfile
import app.luminous.models.PaperTemplatesCatalog
import app.luminous.models.PhotoPrompt
import kotlinx.serialization.json.Json

data class SharedCatalogSnapshot(
    val promptCount: Int,
    val filmPresets: List<FilmProfile>,
    val paperTemplateCount: Int,
)

class SharedAssetLoader(private val context: Context) {
    private val json = Json { ignoreUnknownKeys = true }

    fun loadPrompts(): List<PhotoPrompt> {
        val text = readAsset("shared/inspiration/prompts.json")
        return json.decodeFromString(text)
    }

    fun loadFilmPresetsCatalog(): FilmPresetsCatalog {
        val text = readAsset("shared/film/presets.json")
        return json.decodeFromString(text)
    }

    fun loadFilmProfile(relativePath: String): FilmProfile {
        val text = readAsset("shared/film/$relativePath")
        return json.decodeFromString(text)
    }

    fun loadPaperTemplatesCatalog(): PaperTemplatesCatalog {
        val text = readAsset("shared/paper/templates.json")
        return json.decodeFromString(text)
    }

    fun loadSnapshot(): SharedCatalogSnapshot {
        val prompts = loadPrompts()
        val presetsCatalog = loadFilmPresetsCatalog()
        val profiles = presetsCatalog.presets.map { loadFilmProfile(it.profilePath) }
        val paperCatalog = loadPaperTemplatesCatalog()
        return SharedCatalogSnapshot(
            promptCount = prompts.size,
            filmPresets = listOf(createOriginalFilmProfile()) + profiles,
            paperTemplateCount = paperCatalog.templates.size,
        )
    }

    private fun readAsset(path: String): String =
        context.assets.open(path).bufferedReader(Charsets.UTF_8).use { it.readText() }

    companion object {
        const val ORIGINAL_FILM_ID = "original"

        fun createOriginalFilmProfile(): FilmProfile = FilmProfile(
            id = ORIGINAL_FILM_ID,
            version = 1,
            name = "原画",
            eraLabel = "RAW",
            subtitle = "无滤镜无裁剪",
            virtualISO = 0,
            saturation = 1.0,
            contrast = 1.0,
            warmthOffsetKelvin = 0.0,
            blackPoint = 0.0,
            whitePoint = 1.0,
            softnessRadius = 0.0,
            referenceWidth = 1080.0,
            grainAmount = 0.0,
            vignetteAmount = 0.0,
            bloomAmount = 0.0,
            developmentVariation = 0.0,
            edgeIrregularity = 0.0,
            halationEnabled = false,
            lightLeakEnabled = false,
            agingEnabled = false,
            shadowTintRGB = listOf(0.0, 0.0, 0.0),
            highlightTintRGB = listOf(0.0, 0.0, 0.0),
            toneCurvePoints = listOf(
                FilmCurvePoint(0.0, 0.0),
                FilmCurvePoint(0.25, 0.25),
                FilmCurvePoint(0.5, 0.5),
                FilmCurvePoint(0.75, 0.75),
                FilmCurvePoint(1.0, 1.0),
            ),
            lutFileName = null,
            paperTemplate = null,
        )
    }
}
