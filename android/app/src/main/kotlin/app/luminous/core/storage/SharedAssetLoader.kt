package app.luminous.core.storage

import android.content.Context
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
            filmPresets = profiles,
            paperTemplateCount = paperCatalog.templates.size,
        )
    }

    private fun readAsset(path: String): String =
        context.assets.open(path).bufferedReader(Charsets.UTF_8).use { it.readText() }
}
