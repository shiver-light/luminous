package app.luminous.models

import kotlinx.serialization.Serializable

@Serializable
data class ThemeVisual(
    val colors: List<String>? = null,
    val colorNames: List<String>? = null,
    val geometry: String? = null,
    val glyph: String? = null,
    val style: String? = null,
    val `object`: String? = null,
    val kind: String? = null,
    val subtype: String? = null,
    val variant: String? = null,
    val direction: String? = null,
    val turnCount: Int? = null,
    val distanceLevel: Int? = null,
    val durationMinutes: Int? = null,
    val targetSymbol: String? = null,
    val visualSeed: Int? = null,
)

@Serializable
data class PhotoPrompt(
    val id: String,
    val title: String,
    val hint: String,
    val type: String? = null,
    val subtype: String? = null,
    val englishTitle: String? = null,
    val group: String? = null,
    val visual: ThemeVisual? = null,
    val isSpecial: Boolean? = null,
    val contentVersion: Int? = null,
)

@Serializable
data class FilmCurvePoint(
    val x: Double,
    val y: Double,
)

@Serializable
data class PaperTemplate(
    val id: String,
    val templateKind: String,
    val outputWidth: Int,
    val outputHeight: Int,
    val imageWidth: Int,
    val imageHeight: Int,
    val leftInset: Int,
    val topInset: Int,
    val bottomInset: Int,
    val paperHex: String,
    val embossOpacity: Double,
    val emulsionTextureOpacity: Double,
    val simulatedDevelopmentSeconds: Int,
)

@Serializable
data class FilmProfile(
    val id: String,
    val version: Int,
    val name: String,
    val eraLabel: String,
    val subtitle: String,
    val virtualISO: Int,
    val saturation: Double,
    val contrast: Double,
    val warmthOffsetKelvin: Double,
    val blackPoint: Double,
    val whitePoint: Double,
    val softnessRadius: Double,
    val referenceWidth: Double,
    val grainAmount: Double,
    val vignetteAmount: Double,
    val bloomAmount: Double,
    val developmentVariation: Double,
    val edgeIrregularity: Double,
    val halationEnabled: Boolean,
    val lightLeakEnabled: Boolean,
    val agingEnabled: Boolean,
    val shadowTintRGB: List<Double>,
    val highlightTintRGB: List<Double>,
    val toneCurvePoints: List<FilmCurvePoint>,
    val lutFileName: String? = null,
    val paperTemplate: PaperTemplate? = null,
)

@Serializable
data class FilmPresetEntry(
    val id: String,
    val profilePath: String,
    val filmType: String,
    val paperTemplateId: String,
    val defaultOrder: Int,
)

@Serializable
data class FilmPresetsCatalog(
    val version: Int,
    val defaultPresetId: String,
    val pipelineOrder: List<String>,
    val presets: List<FilmPresetEntry>,
)

@Serializable
data class PaperTemplatesCatalog(
    val version: Int,
    val templates: List<PaperTemplate>,
)
