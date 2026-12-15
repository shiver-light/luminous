package app.luminous.core.chroma

import android.content.Context
import kotlinx.serialization.json.Json
import kotlin.math.abs

class ChromaPalette(
    val colors: List<ChromaPaletteColor>,
) {
    data class Entry(
        val color: ChromaPaletteColor,
        val lab: ChromaOKLab,
        val isNeutralFamily: Boolean,
    )

    private val neutralFamilies = setOf("paperWhite", "mistGrey", "darkroom")

    val entries: List<Entry> = colors.mapNotNull { color ->
        val lab = ChromaOKLab.fromHex(color.hex) ?: return@mapNotNull null
        Entry(
            color = color,
            lab = lab,
            isNeutralFamily = color.family in neutralFamilies,
        )
    }

    fun match(r: Int, g: Int, b: Int, neutralChromaThreshold: Double = 0.018): Pair<ChromaPaletteColor, Double> {
        val lab = ChromaOKLab.fromSRGB(r / 255.0, g / 255.0, b / 255.0)
        return match(lab, neutralChromaThreshold)
    }

    fun match(hex: String, neutralChromaThreshold: Double = 0.018): Pair<ChromaPaletteColor, Double>? {
        val lab = ChromaOKLab.fromHex(hex) ?: return null
        return match(lab, neutralChromaThreshold)
    }

    fun match(lab: ChromaOKLab, neutralChromaThreshold: Double = 0.018): Pair<ChromaPaletteColor, Double> {
        val isNeutral = lab.chroma < neutralChromaThreshold
        val pool = if (isNeutral) {
            entries.filter { it.isNeutralFamily }.ifEmpty { entries }
        } else {
            entries
        }
        var best = pool[0]
        var bestDist = lab.distanceTo(best.lab)
        for (i in 1 until pool.size) {
            val candidate = pool[i]
            val d = lab.distanceTo(candidate.lab)
            if (d < bestDist - 1e-12 || (abs(d - bestDist) <= 1e-12 && candidate.color.id < best.color.id)) {
                best = candidate
                bestDist = d
            }
        }
        return best.color to bestDist
    }

    companion object {
        private val json = Json { ignoreUnknownKeys = true }

        fun fromAssets(context: Context): ChromaPalette {
            val loaded = runCatching {
                context.assets.open("shared/colors/chroma_palette.json").bufferedReader().use { reader ->
                    json.decodeFromString<List<ChromaPaletteColor>>(reader.readText())
                }
            }.getOrNull().orEmpty()
            return ChromaPalette(
                loaded.ifEmpty {
                    listOf(
                        ChromaPaletteColor("chroma_paper_white", "#E8E3D8", "相纸白", "Paper White", "paperWhite", 1),
                        ChromaPaletteColor("chroma_ink", "#181A1B", "墨色", "Ink", "darkroom", 1),
                    )
                },
            )
        }

        fun loadConfig(context: Context): ChromaAnalysisConfig = runCatching {
            context.assets.open("shared/config/chroma_analysis.json").bufferedReader().use { reader ->
                json.decodeFromString<ChromaAnalysisConfig>(reader.readText())
            }
        }.getOrDefault(ChromaAnalysisConfig())
    }
}
