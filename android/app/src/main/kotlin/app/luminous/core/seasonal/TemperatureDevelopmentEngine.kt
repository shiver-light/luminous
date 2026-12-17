package app.luminous.core.seasonal

import kotlin.math.abs
import kotlin.math.PI
import kotlin.math.roundToInt

/**
 * Core temperature-to-development-parameter engine shared across capture, preview, and debug tools.
 */
object TemperatureDevelopmentEngine {
    private const val MAX_INTENSITY = 1.25

    fun smoothstep(edge0: Double, edge1: Double, x: Double): Double {
        if (!x.isFinite() || !edge0.isFinite() || !edge1.isFinite() || edge1 == edge0) return 0.0
        val t = ((x - edge0) / (edge1 - edge0)).coerceIn(0.0, 1.0)
        return t * t * (3.0 - 2.0 * t)
    }

    fun computeFactors(temperatureCelsius: Double): Pair<Double, Double> {
        if (!temperatureCelsius.isFinite()) return 0.0 to 0.0
        val coldFactor = (1.0 - smoothstep(-10.0, 18.0, temperatureCelsius)).coerceIn(0.0, 1.0)
        val heatFactor = smoothstep(25.0, 42.0, temperatureCelsius).coerceIn(0.0, 1.0)
        return coldFactor to heatFactor
    }

    fun classifyState(temperatureCelsius: Double): DevelopmentState {
        if (!temperatureCelsius.isFinite()) return DevelopmentState.NORMAL
        return when {
            temperatureCelsius <= -5.0 -> DevelopmentState.EXTREME_COLD
            temperatureCelsius <= 5.0 -> DevelopmentState.COLD
            temperatureCelsius <= 13.0 -> DevelopmentState.COOL
            temperatureCelsius < 18.0 -> DevelopmentState.MILD
            temperatureCelsius <= 25.0 -> DevelopmentState.NORMAL
            temperatureCelsius <= 30.0 -> DevelopmentState.WARM
            temperatureCelsius <= 35.0 -> DevelopmentState.HOT
            temperatureCelsius < 40.0 -> DevelopmentState.VERY_HOT
            else -> DevelopmentState.EXTREME_HOT
        }
    }

    fun defectProbability(temperatureCelsius: Double): Double {
        if (!temperatureCelsius.isFinite()) return 0.0
        return when {
            temperatureCelsius in 13.0..30.0 -> 0.0
            temperatureCelsius < 13.0 -> {
                val anchors = listOf(13.0 to 0.0, 5.0 to 0.02, -5.0 to 0.06, -15.0 to 0.12)
                interpolateDescending(temperatureCelsius, anchors)
            }
            else -> {
                val anchors = listOf(30.0 to 0.0, 35.0 to 0.03, 40.0 to 0.08, 45.0 to 0.15)
                interpolateAscending(temperatureCelsius, anchors)
            }
        }
    }

    fun resolve(
        filmStockId: String,
        mode: SeasonalDevelopmentMode,
        temperatureCelsius: Double?,
        temperatureSource: TemperatureSource,
        capturedAtEpochMillis: Long,
        timezoneIdentifier: String,
        developmentSeed: Long,
        forcedDefectType: ChemicalDefectType? = null,
        includeDefects: Boolean = true,
    ): DevelopmentSnapshot {
        val profile = TemperatureResponseProfile.forFilmStock(filmStockId)
        val validTemp = temperatureCelsius?.takeIf { it.isFinite() }?.let {
            (it * 10.0).roundToInt() / 10.0
        }

        if (mode == SeasonalDevelopmentMode.STANDARD || profile == null || !profile.enabled || validTemp == null) {
            return DevelopmentSnapshot(
                filmStockId = filmStockId,
                mode = mode.id,
                temperatureCelsius = if (mode == SeasonalDevelopmentMode.STANDARD) null else validTemp,
                temperatureSource = if (mode == SeasonalDevelopmentMode.STANDARD) TemperatureSource.STANDARD.id else temperatureSource.id,
                developmentState = DevelopmentState.NORMAL.id,
                capturedAtEpochMillis = capturedAtEpochMillis,
                timezoneIdentifier = timezoneIdentifier,
                developmentSeed = developmentSeed,
                resolvedRenderParameters = ResolvedSeasonalRenderParameters(isApplied = false),
            )
        }

        val (coldFactor, heatFactor) = computeFactors(validTemp)
        val state = classifyState(validTemp)

        // Normal zone (18..25C): zero additional seasonal variation so original stock stays pure.
        if (coldFactor == 0.0 && heatFactor == 0.0 && forcedDefectType == null) {
            return DevelopmentSnapshot(
                filmStockId = filmStockId,
                mode = mode.id,
                temperatureCelsius = validTemp,
                temperatureSource = temperatureSource.id,
                developmentState = state.id,
                capturedAtEpochMillis = capturedAtEpochMillis,
                timezoneIdentifier = timezoneIdentifier,
                coldFactor = 0.0,
                heatFactor = 0.0,
                coldSensitivity = profile.coldSensitivity,
                heatSensitivity = profile.heatSensitivity,
                developmentSeed = developmentSeed,
                resolvedRenderParameters = ResolvedSeasonalRenderParameters(isApplied = false),
            )
        }

        val prng = SeasonalSplitMix64(developmentSeed)
        val tempResponseVar = prng.nextInRange(0.88, 1.12)
        val grainVar = prng.nextInRange(0.90, 1.10)
        val spreadVar = prng.nextInRange(0.85, 1.15)
        val edgeVar = prng.nextInRange(0.85, 1.15)
        val exposureVar = prng.nextInRange(-0.08, 0.08)
        val tintVar = prng.nextInRange(0.95, 1.05)
        val defectRoll = prng.nextDouble()
        val defectKindRoll = prng.nextDouble()
        val defectEdgeSide = prng.nextDouble()
        val defectEdgeOffset = prng.nextDouble()
        val defectRadiusRoll = prng.nextDouble()
        val defectAngleRoll = prng.nextDouble()
        val defectStrengthRoll = prng.nextDouble()

        val coldIntensity = (coldFactor * profile.coldSensitivity * tempResponseVar).coerceIn(0.0, MAX_INTENSITY)
        val heatIntensity = (heatFactor * profile.heatSensitivity * tempResponseVar).coerceIn(0.0, MAX_INTENSITY)
        val activeSeverity = maxOf(coldIntensity, heatIntensity)

        val colorScale = if (profile.supportsColorShift) tintVar else 0.0

        val redGain = 1.0 + (-0.10 * coldIntensity + 0.10 * heatIntensity) * colorScale
        val greenGain = 1.0 + (0.08 * coldIntensity - 0.09 * heatIntensity) * colorScale
        val blueGain = 1.0 + (0.03 * coldIntensity + 0.08 * heatIntensity) * colorScale

        val saturationDelta = if (profile.supportsColorShift) {
            (-0.18 * coldIntensity + 0.04 * heatIntensity) * tintVar
        } else 0.0
        val contrastDelta = (-0.14 * coldIntensity - 0.10 * heatIntensity) * profile.contrastSensitivity
        val blackPointLift = (0.045 * coldIntensity + 0.025 * heatIntensity) * profile.contrastSensitivity
        val highlightCompression = 0.08 * coldIntensity
        val highlightBloomDelta = 0.10 * heatIntensity
        val grainDelta = (0.16 * coldIntensity + 0.08 * heatIntensity) * profile.grainSensitivity * grainVar
        val softnessDelta = (0.08 * coldIntensity + 0.06 * heatIntensity) * spreadVar
        val unevennessDelta = (0.12 * coldIntensity + 0.10 * heatIntensity) * profile.unevennessSensitivity * spreadVar
        val scaledExposureVar = exposureVar * activeSeverity.coerceIn(0.0, 1.0)

        val defectParams: DefectParameters? = if (includeDefects) {
            resolveDefect(
                temperatureCelsius = validTemp,
                coldIntensity = coldIntensity,
                heatIntensity = heatIntensity,
                defectSensitivity = profile.defectSensitivity,
                forcedDefectType = forcedDefectType,
                roll = defectRoll,
                kindRoll = defectKindRoll,
                sideRoll = defectEdgeSide,
                offsetRoll = defectEdgeOffset,
                radiusRoll = defectRadiusRoll,
                angleRoll = defectAngleRoll,
                strengthRoll = defectStrengthRoll,
                seed = developmentSeed,
            )
        } else null

        val (tendencyZh, tendencyEn) = when {
            !profile.supportsColorShift -> "黑白" to "Neutral"
            coldIntensity >= 0.45 -> "青绿" to "Cyan Green"
            coldIntensity > 0.05 -> "微绿" to "Green"
            heatIntensity >= 0.45 -> "紫红" to "Purple"
            heatIntensity > 0.20 -> "洋红" to "Magenta"
            heatIntensity > 0.05 -> "暖粉" to "Warm"
            else -> "自然" to "Neutral"
        }

        val resolved = ResolvedSeasonalRenderParameters(
            isApplied = coldIntensity > 0.0 || heatIntensity > 0.0 || defectParams != null,
            coldIntensity = coldIntensity,
            heatIntensity = heatIntensity,
            redGain = redGain,
            greenGain = greenGain,
            blueGain = blueGain,
            saturationDelta = saturationDelta,
            contrastDelta = contrastDelta,
            blackPointLift = blackPointLift,
            highlightCompression = highlightCompression,
            highlightBloomDelta = highlightBloomDelta,
            grainDelta = grainDelta,
            softnessDelta = softnessDelta,
            unevennessDelta = unevennessDelta,
            exposureVariationEV = scaledExposureVar,
            edgeDevelopmentFactor = edgeVar,
            colorTendencyZh = tendencyZh,
            colorTendencyEn = tendencyEn,
            defect = defectParams,
        )

        return DevelopmentSnapshot(
            filmStockId = filmStockId,
            mode = mode.id,
            temperatureCelsius = validTemp,
            temperatureSource = temperatureSource.id,
            developmentState = state.id,
            capturedAtEpochMillis = capturedAtEpochMillis,
            timezoneIdentifier = timezoneIdentifier,
            coldFactor = coldFactor,
            heatFactor = heatFactor,
            coldSensitivity = profile.coldSensitivity,
            heatSensitivity = profile.heatSensitivity,
            developmentSeed = developmentSeed,
            tintVariation = tintVar,
            grainVariation = grainVar,
            exposureVariation = scaledExposureVar,
            chemicalSpreadVariation = spreadVar,
            edgeDevelopmentVariation = edgeVar,
            defectType = defectParams?.type ?: ChemicalDefectType.NONE.id,
            defectParameters = defectParams,
            resolvedRenderParameters = resolved,
        )
    }

    private fun resolveDefect(
        temperatureCelsius: Double,
        coldIntensity: Double,
        heatIntensity: Double,
        defectSensitivity: Double,
        forcedDefectType: ChemicalDefectType?,
        roll: Double,
        kindRoll: Double,
        sideRoll: Double,
        offsetRoll: Double,
        radiusRoll: Double,
        angleRoll: Double,
        strengthRoll: Double,
        seed: Long,
    ): DefectParameters? {
        val baseProb = defectProbability(temperatureCelsius) * defectSensitivity
        val chosenType: ChemicalDefectType = when {
            forcedDefectType != null && forcedDefectType != ChemicalDefectType.NONE -> forcedDefectType
            roll < baseProb -> {
                val pool = if (coldIntensity >= heatIntensity) {
                    ChemicalDefectType.coldTypes
                } else {
                    ChemicalDefectType.heatTypes
                }
                val idx = (kindRoll * pool.size).toInt().coerceIn(0, pool.lastIndex)
                pool[idx]
            }
            else -> return null
        }

        // Place defects along edges/corners (normalized 0..1), keeping the center clear.
        val edgeBand = 0.08 + offsetRoll * 0.14
        val along = 0.12 + abs(offsetRoll - 0.5) * 1.52
        val clampedAlong = along.coerceIn(0.08, 0.92)
        val (cx, cy) = when ((sideRoll * 4.0).toInt().coerceIn(0, 3)) {
            0 -> clampedAlong to edgeBand          // Top edge
            1 -> clampedAlong to (1.0 - edgeBand)  // Bottom edge
            2 -> edgeBand to clampedAlong          // Left edge
            else -> (1.0 - edgeBand) to clampedAlong // Right edge
        }

        // Area <= 8% -> pi * r^2 <= 0.08 -> r <= ~0.16; keep within [0.09, 0.15].
        val radius = 0.09 + radiusRoll * 0.06
        val strength = (0.09 + strengthRoll * 0.09).coerceAtMost(0.18)

        return DefectParameters(
            type = chosenType.id,
            centerX = cx,
            centerY = cy,
            radius = radius,
            angleRadians = angleRoll * 2.0 * PI,
            strength = strength,
            softness = 0.55,
            seed = seed,
        )
    }

    private fun interpolateDescending(value: Double, anchors: List<Pair<Double, Double>>): Double {
        if (value >= anchors.first().first) return anchors.first().second
        if (value <= anchors.last().first) return anchors.last().second
        for (i in 0 until anchors.lastIndex) {
            val (t0, p0) = anchors[i]
            val (t1, p1) = anchors[i + 1]
            if (value >= t1) {
                val frac = (t0 - value) / (t0 - t1)
                return p0 + (p1 - p0) * frac
            }
        }
        return anchors.last().second
    }

    private fun interpolateAscending(value: Double, anchors: List<Pair<Double, Double>>): Double {
        if (value <= anchors.first().first) return anchors.first().second
        if (value >= anchors.last().first) return anchors.last().second
        for (i in 0 until anchors.lastIndex) {
            val (t0, p0) = anchors[i]
            val (t1, p1) = anchors[i + 1]
            if (value <= t1) {
                val frac = (value - t0) / (t1 - t0)
                return p0 + (p1 - p0) * frac
            }
        }
        return anchors.last().second
    }
}
