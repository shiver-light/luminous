package app.luminous.core.imaging

import kotlinx.serialization.Serializable

@Serializable
data class ImageAdjustments(
    val exposure: Float = 0f,
    val contrast: Float = 1f,
    val saturation: Float = 1f,
    val warmth: Float = 0f,
    val sharpness: Float = 0f,
    val highlights: Float = 1f,
    val shadows: Float = 0f,
    val paperMode: String? = null,
    val autoPaperEnabled: Boolean = false,
    val autoPaperTemplateId: String? = null,
) {
    val isIdentity: Boolean
        get() = exposure == 0f &&
            contrast == 1f &&
            saturation == 1f &&
            warmth == 0f &&
            sharpness == 0f &&
            highlights == 1f &&
            shadows == 0f &&
            !autoPaperEnabled
}
