import Foundation

enum TemperatureDevelopmentEngine {
    private static let maxIntensity = 1.25

    static func smoothstep(edge0: Double, edge1: Double, x: Double) -> Double {
        guard x.isFinite, edge0.isFinite, edge1.isFinite, edge1 != edge0 else { return 0.0 }
        let t = min(1.0, max(0.0, (x - edge0) / (edge1 - edge0)))
        return t * t * (3.0 - 2.0 * t)
    }

    static func computeFactors(temperatureCelsius: Double) -> (coldFactor: Double, heatFactor: Double) {
        guard temperatureCelsius.isFinite else { return (0.0, 0.0) }
        let cold = min(1.0, max(0.0, 1.0 - smoothstep(edge0: -10.0, edge1: 18.0, x: temperatureCelsius)))
        let heat = min(1.0, max(0.0, smoothstep(edge0: 25.0, edge1: 42.0, x: temperatureCelsius)))
        return (cold, heat)
    }

    static func classifyState(temperatureCelsius: Double) -> DevelopmentState {
        guard temperatureCelsius.isFinite else { return .normal }
        if temperatureCelsius <= -5.0 { return .extremeCold }
        if temperatureCelsius <= 5.0 { return .cold }
        if temperatureCelsius <= 13.0 { return .cool }
        if temperatureCelsius < 18.0 { return .mild }
        if temperatureCelsius <= 25.0 { return .normal }
        if temperatureCelsius <= 30.0 { return .warm }
        if temperatureCelsius <= 35.0 { return .hot }
        if temperatureCelsius < 40.0 { return .veryHot }
        return .extremeHot
    }

    static func defectProbability(temperatureCelsius: Double) -> Double {
        guard temperatureCelsius.isFinite else { return 0.0 }
        if temperatureCelsius >= 13.0 && temperatureCelsius <= 30.0 {
            return 0.0
        }
        if temperatureCelsius < 13.0 {
            let anchors: [(Double, Double)] = [(13.0, 0.0), (5.0, 0.02), (-5.0, 0.06), (-15.0, 0.12)]
            return interpolateDescending(value: temperatureCelsius, anchors: anchors)
        } else {
            let anchors: [(Double, Double)] = [(30.0, 0.0), (35.0, 0.03), (40.0, 0.08), (45.0, 0.15)]
            return interpolateAscending(value: temperatureCelsius, anchors: anchors)
        }
    }

    static func resolve(
        filmStockID: String,
        mode: SeasonalDevelopmentMode,
        temperatureCelsius: Double?,
        temperatureSource: TemperatureSource,
        capturedAt: Date,
        timezoneIdentifier: String,
        developmentSeed: Int64,
        forcedDefectType: ChemicalDefectType? = nil,
        includeDefects: Bool = true
    ) -> DevelopmentSnapshot {
        let profile = TemperatureResponseProfile.forFilmStock(filmStockID)
        let validTemp: Double? = temperatureCelsius.flatMap { $0.isFinite ? ($0 * 10.0).rounded() / 10.0 : nil }

        guard mode != .standard, let profile, profile.enabled, let validTemp else {
            return DevelopmentSnapshot(
                filmStockID: filmStockID,
                mode: mode.rawValue,
                temperatureCelsius: mode == .standard ? nil : validTemp,
                temperatureSource: mode == .standard ? TemperatureSource.standard.rawValue : temperatureSource.rawValue,
                developmentState: DevelopmentState.normal.rawValue,
                capturedAt: capturedAt,
                timezoneIdentifier: timezoneIdentifier,
                developmentSeed: developmentSeed,
                resolvedRenderParameters: ResolvedSeasonalRenderParameters(isApplied: false)
            )
        }

        let (coldFactor, heatFactor) = computeFactors(temperatureCelsius: validTemp)
        let state = classifyState(temperatureCelsius: validTemp)

        if coldFactor == 0.0 && heatFactor == 0.0 && forcedDefectType == nil {
            return DevelopmentSnapshot(
                filmStockID: filmStockID,
                mode: mode.rawValue,
                temperatureCelsius: validTemp,
                temperatureSource: temperatureSource.rawValue,
                developmentState: state.rawValue,
                capturedAt: capturedAt,
                timezoneIdentifier: timezoneIdentifier,
                coldFactor: 0.0,
                heatFactor: 0.0,
                coldSensitivity: profile.coldSensitivity,
                heatSensitivity: profile.heatSensitivity,
                developmentSeed: developmentSeed,
                resolvedRenderParameters: ResolvedSeasonalRenderParameters(isApplied: false)
            )
        }

        var prng = SeasonalSplitMix64(seed: developmentSeed)
        let tempResponseVar = prng.nextInRange(0.88, 1.12)
        let grainVar = prng.nextInRange(0.90, 1.10)
        let spreadVar = prng.nextInRange(0.85, 1.15)
        let edgeVar = prng.nextInRange(0.85, 1.15)
        let exposureVar = prng.nextInRange(-0.08, 0.08)
        let tintVar = prng.nextInRange(0.95, 1.05)
        let defectRoll = prng.nextDouble()
        let defectKindRoll = prng.nextDouble()
        let defectEdgeSide = prng.nextDouble()
        let defectEdgeOffset = prng.nextDouble()
        let defectRadiusRoll = prng.nextDouble()
        let defectAngleRoll = prng.nextDouble()
        let defectStrengthRoll = prng.nextDouble()

        let coldIntensity = min(maxIntensity, max(0.0, coldFactor * profile.coldSensitivity * tempResponseVar))
        let heatIntensity = min(maxIntensity, max(0.0, heatFactor * profile.heatSensitivity * tempResponseVar))
        let activeSeverity = min(1.0, max(0.0, max(coldIntensity, heatIntensity)))

        let colorScale = profile.supportsColorShift ? tintVar : 0.0
        let redGain = 1.0 + (-0.10 * coldIntensity + 0.10 * heatIntensity) * colorScale
        let greenGain = 1.0 + (0.08 * coldIntensity - 0.09 * heatIntensity) * colorScale
        let blueGain = 1.0 + (0.03 * coldIntensity + 0.08 * heatIntensity) * colorScale

        let saturationDelta = profile.supportsColorShift ? (-0.18 * coldIntensity + 0.04 * heatIntensity) * tintVar : 0.0
        let contrastDelta = (-0.14 * coldIntensity - 0.10 * heatIntensity) * profile.contrastSensitivity
        let blackPointLift = (0.045 * coldIntensity + 0.025 * heatIntensity) * profile.contrastSensitivity
        let highlightCompression = 0.08 * coldIntensity
        let highlightBloomDelta = 0.10 * heatIntensity
        let grainDelta = (0.16 * coldIntensity + 0.08 * heatIntensity) * profile.grainSensitivity * grainVar
        let softnessDelta = (0.08 * coldIntensity + 0.06 * heatIntensity) * spreadVar
        let unevennessDelta = (0.12 * coldIntensity + 0.10 * heatIntensity) * profile.unevennessSensitivity * spreadVar
        let scaledExposureVar = exposureVar * activeSeverity

        let defectParams: DefectParameters? = includeDefects ? resolveDefect(
            temperatureCelsius: validTemp,
            coldIntensity: coldIntensity,
            heatIntensity: heatIntensity,
            defectSensitivity: profile.defectSensitivity,
            forcedDefectType: forcedDefectType,
            roll: defectRoll,
            kindRoll: defectKindRoll,
            sideRoll: defectEdgeSide,
            offsetRoll: defectEdgeOffset,
            radiusRoll: defectRadiusRoll,
            angleRoll: defectAngleRoll,
            strengthRoll: defectStrengthRoll,
            seed: developmentSeed
        ) : nil

        let tendencyZh: String
        let tendencyEn: String
        if !profile.supportsColorShift {
            tendencyZh = "黑白"; tendencyEn = "Neutral"
        } else if coldIntensity >= 0.45 {
            tendencyZh = "青绿"; tendencyEn = "Cyan Green"
        } else if coldIntensity > 0.05 {
            tendencyZh = "微绿"; tendencyEn = "Green"
        } else if heatIntensity >= 0.45 {
            tendencyZh = "紫红"; tendencyEn = "Purple"
        } else if heatIntensity > 0.20 {
            tendencyZh = "洋红"; tendencyEn = "Magenta"
        } else if heatIntensity > 0.05 {
            tendencyZh = "暖粉"; tendencyEn = "Warm"
        } else {
            tendencyZh = "自然"; tendencyEn = "Neutral"
        }

        let resolved = ResolvedSeasonalRenderParameters(
            isApplied: coldIntensity > 0.0 || heatIntensity > 0.0 || defectParams != nil,
            coldIntensity: coldIntensity,
            heatIntensity: heatIntensity,
            redGain: redGain,
            greenGain: greenGain,
            blueGain: blueGain,
            saturationDelta: saturationDelta,
            contrastDelta: contrastDelta,
            blackPointLift: blackPointLift,
            highlightCompression: highlightCompression,
            highlightBloomDelta: highlightBloomDelta,
            grainDelta: grainDelta,
            softnessDelta: softnessDelta,
            unevennessDelta: unevennessDelta,
            exposureVariationEV: scaledExposureVar,
            edgeDevelopmentFactor: edgeVar,
            colorTendencyZh: tendencyZh,
            colorTendencyEn: tendencyEn,
            defect: defectParams
        )

        return DevelopmentSnapshot(
            filmStockID: filmStockID,
            mode: mode.rawValue,
            temperatureCelsius: validTemp,
            temperatureSource: temperatureSource.rawValue,
            developmentState: state.rawValue,
            capturedAt: capturedAt,
            timezoneIdentifier: timezoneIdentifier,
            coldFactor: coldFactor,
            heatFactor: heatFactor,
            coldSensitivity: profile.coldSensitivity,
            heatSensitivity: profile.heatSensitivity,
            developmentSeed: developmentSeed,
            tintVariation: tintVar,
            grainVariation: grainVar,
            exposureVariation: scaledExposureVar,
            chemicalSpreadVariation: spreadVar,
            edgeDevelopmentVariation: edgeVar,
            defectType: defectParams?.type ?? ChemicalDefectType.none.rawValue,
            defectParameters: defectParams,
            resolvedRenderParameters: resolved
        )
    }

    private static func resolveDefect(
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
        seed: Int64
    ) -> DefectParameters? {
        let baseProb = defectProbability(temperatureCelsius: temperatureCelsius) * defectSensitivity
        let chosenType: ChemicalDefectType
        if let forcedDefectType, forcedDefectType != .none {
            chosenType = forcedDefectType
        } else if roll < baseProb {
            let pool = coldIntensity >= heatIntensity ? ChemicalDefectType.coldTypes : ChemicalDefectType.heatTypes
            let idx = min(pool.count - 1, max(0, Int(kindRoll * Double(pool.count))))
            chosenType = pool[idx]
        } else {
            return nil
        }

        let edgeBand = 0.08 + offsetRoll * 0.14
        let along = min(0.92, max(0.08, 0.12 + abs(offsetRoll - 0.5) * 1.52))
        let side = min(3, max(0, Int(sideRoll * 4.0)))
        let cx: Double
        let cy: Double
        switch side {
        case 0: cx = along; cy = edgeBand
        case 1: cx = along; cy = 1.0 - edgeBand
        case 2: cx = edgeBand; cy = along
        default: cx = 1.0 - edgeBand; cy = along
        }

        let radius = 0.09 + radiusRoll * 0.06
        let strength = min(0.18, 0.09 + strengthRoll * 0.09)

        return DefectParameters(
            type: chosenType.rawValue,
            centerX: cx,
            centerY: cy,
            radius: radius,
            angleRadians: angleRoll * 2.0 * .pi,
            strength: strength,
            softness: 0.55,
            seed: seed
        )
    }

    private static func interpolateDescending(value: Double, anchors: [(Double, Double)]) -> Double {
        if value >= anchors.first!.0 { return anchors.first!.1 }
        if value <= anchors.last!.0 { return anchors.last!.1 }
        for i in 0..<(anchors.count - 1) {
            let (t0, p0) = anchors[i]
            let (t1, p1) = anchors[i + 1]
            if value >= t1 {
                let frac = (t0 - value) / (t0 - t1)
                return p0 + (p1 - p0) * frac
            }
        }
        return anchors.last!.1
    }

    private static func interpolateAscending(value: Double, anchors: [(Double, Double)]) -> Double {
        if value <= anchors.first!.0 { return anchors.first!.1 }
        if value >= anchors.last!.0 { return anchors.last!.1 }
        for i in 0..<(anchors.count - 1) {
            let (t0, p0) = anchors[i]
            let (t1, p1) = anchors[i + 1]
            if value <= t1 {
                let frac = (value - t0) / (t1 - t0)
                return p0 + (p1 - p0) * frac
            }
        }
        return anchors.last!.1
    }
}
