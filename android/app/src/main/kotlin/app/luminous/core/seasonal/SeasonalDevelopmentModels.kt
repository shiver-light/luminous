package app.luminous.core.seasonal

import kotlinx.serialization.Serializable

@Serializable
enum class SeasonalDevelopmentMode(
    val id: String,
    val titleZh: String,
    val subtitleZh: String,
) {
    NATURAL(
        id = "natural",
        titleZh = "自然显影",
        subtitleZh = "根据拍摄时的气温显影。",
    ),
    SEASONAL(
        id = "seasonal",
        titleZh = "季节显影",
        subtitleZh = "让四季改变照片的颜色。",
    ),
    STANDARD(
        id = "standard",
        titleZh = "标准显影",
        subtitleZh = "保留相纸原本的色彩。",
    );

    companion object {
        fun fromId(raw: String?): SeasonalDevelopmentMode =
            entries.firstOrNull { it.id == raw } ?: NATURAL
    }
}

@Serializable
enum class TemperatureSource(val id: String) {
    ACTUAL("actual"),
    SIMULATED("simulated"),
    STANDARD("standard");

    companion object {
        fun fromId(raw: String?): TemperatureSource =
            entries.firstOrNull { it.id == raw } ?: SIMULATED
    }
}

@Serializable
enum class DevelopmentState(
    val id: String,
    val titleZh: String,
    val titleEn: String,
    val archiveTagEn: String,
) {
    EXTREME_COLD("extremeCold", "极寒", "Extreme Cold", "COLD DEVELOPED"),
    COLD("cold", "寒冷", "Cold", "COLD DEVELOPED"),
    COOL("cool", "微冷", "Cool", "COOL DEVELOPED"),
    MILD("mild", "清凉", "Mild", "COOL DEVELOPED"),
    NORMAL("normal", "正常", "Normal", "STANDARD DEVELOPMENT"),
    WARM("warm", "温暖", "Warm", "WARM DEVELOPED"),
    HOT("hot", "炎热", "Hot", "HEAT DEVELOPED"),
    VERY_HOT("veryHot", "高温", "Very Hot", "HEAT DEVELOPED"),
    EXTREME_HOT("extremeHot", "极热", "Extreme Heat", "HEAT DEVELOPED");

    companion object {
        fun fromId(raw: String?): DevelopmentState =
            entries.firstOrNull { it.id == raw } ?: NORMAL
    }
}

@Serializable
data class TemperatureResponseProfile(
    val enabled: Boolean = true,
    val coldSensitivity: Double = 1.0,
    val heatSensitivity: Double = 1.0,
    val grainSensitivity: Double = 1.0,
    val contrastSensitivity: Double = 1.0,
    val unevennessSensitivity: Double = 1.0,
    val defectSensitivity: Double = 1.0,
    val supportsColorShift: Boolean = true,
) {
    companion object {
        private val BUILTIN = mapOf(
            "polaroid_600" to TemperatureResponseProfile(
                enabled = true,
                coldSensitivity = 1.00,
                heatSensitivity = 1.00,
                grainSensitivity = 1.00,
                contrastSensitivity = 1.00,
                unevennessSensitivity = 1.00,
                defectSensitivity = 1.00,
                supportsColorShift = true,
            ),
            "polaroid_sx70" to TemperatureResponseProfile(
                enabled = true,
                coldSensitivity = 1.20,
                heatSensitivity = 0.90,
                grainSensitivity = 1.10,
                contrastSensitivity = 1.05,
                unevennessSensitivity = 1.15,
                defectSensitivity = 1.10,
                supportsColorShift = true,
            ),
            "polaroid_spectra" to TemperatureResponseProfile(
                enabled = true,
                coldSensitivity = 1.10,
                heatSensitivity = 1.15,
                grainSensitivity = 1.05,
                contrastSensitivity = 1.05,
                unevennessSensitivity = 1.10,
                defectSensitivity = 1.05,
                supportsColorShift = true,
            ),
            "polaroid_type669" to TemperatureResponseProfile(
                enabled = true,
                coldSensitivity = 1.15,
                heatSensitivity = 1.05,
                grainSensitivity = 1.05,
                contrastSensitivity = 1.05,
                unevennessSensitivity = 1.20,
                defectSensitivity = 1.15,
                supportsColorShift = true,
            ),
        )

        fun forFilmStock(filmStockId: String?): TemperatureResponseProfile? =
            filmStockId?.let { BUILTIN[it] }

        fun isSupportedPolaroid(filmStockId: String?): Boolean =
            forFilmStock(filmStockId)?.enabled == true
    }
}

@Serializable
enum class ChemicalDefectType(val id: String) {
    NONE("none"),
    EDGE_UNDERDEVELOPMENT("edgeUnderdevelopment"),
    MILKY_PATCH("milkyPatch"),
    GREEN_CHEMICAL_STAIN("greenChemicalStain"),
    UNEVEN_DEVELOPMENT("unevenDevelopment"),
    MAGENTA_CHEMICAL_BLEED("magentaChemicalBleed"),
    WARM_EDGE_FOG("warmEdgeFog"),
    COLOR_FADING("colorFading"),
    PURPLE_CHEMICAL_STAIN("purpleChemicalStain");

    companion object {
        val coldTypes = listOf(
            EDGE_UNDERDEVELOPMENT,
            MILKY_PATCH,
            GREEN_CHEMICAL_STAIN,
            UNEVEN_DEVELOPMENT,
        )
        val heatTypes = listOf(
            MAGENTA_CHEMICAL_BLEED,
            WARM_EDGE_FOG,
            COLOR_FADING,
            PURPLE_CHEMICAL_STAIN,
        )

        fun fromId(raw: String?): ChemicalDefectType =
            entries.firstOrNull { it.id == raw } ?: NONE
    }
}

@Serializable
data class DefectParameters(
    val type: String = ChemicalDefectType.NONE.id,
    val centerX: Double = 0.0,
    val centerY: Double = 0.0,
    val radius: Double = 0.0,
    val angleRadians: Double = 0.0,
    val strength: Double = 0.0,
    val softness: Double = 0.5,
    val seed: Long = 0L,
)

@Serializable
data class ResolvedSeasonalRenderParameters(
    val isApplied: Boolean = false,
    val coldIntensity: Double = 0.0,
    val heatIntensity: Double = 0.0,
    val redGain: Double = 1.0,
    val greenGain: Double = 1.0,
    val blueGain: Double = 1.0,
    val saturationDelta: Double = 0.0,
    val contrastDelta: Double = 0.0,
    val blackPointLift: Double = 0.0,
    val highlightCompression: Double = 0.0,
    val highlightBloomDelta: Double = 0.0,
    val grainDelta: Double = 0.0,
    val softnessDelta: Double = 0.0,
    val unevennessDelta: Double = 0.0,
    val exposureVariationEV: Double = 0.0,
    val edgeDevelopmentFactor: Double = 1.0,
    val colorTendencyZh: String = "自然",
    val colorTendencyEn: String = "Neutral",
    val defect: DefectParameters? = null,
)

@Serializable
data class DevelopmentSnapshot(
    val schemaVersion: Int = 1,
    val algorithmVersion: Int = 1,
    val filmStockId: String,
    val mode: String,
    val temperatureCelsius: Double? = null,
    val temperatureSource: String = TemperatureSource.STANDARD.id,
    val developmentState: String = DevelopmentState.NORMAL.id,
    val capturedAtEpochMillis: Long,
    val timezoneIdentifier: String,
    val coldFactor: Double = 0.0,
    val heatFactor: Double = 0.0,
    val coldSensitivity: Double = 1.0,
    val heatSensitivity: Double = 1.0,
    val developmentSeed: Long = 0L,
    val tintVariation: Double = 1.0,
    val grainVariation: Double = 1.0,
    val exposureVariation: Double = 0.0,
    val chemicalSpreadVariation: Double = 1.0,
    val edgeDevelopmentVariation: Double = 1.0,
    val defectType: String = ChemicalDefectType.NONE.id,
    val defectParameters: DefectParameters? = null,
    val resolvedRenderParameters: ResolvedSeasonalRenderParameters = ResolvedSeasonalRenderParameters(),
)
