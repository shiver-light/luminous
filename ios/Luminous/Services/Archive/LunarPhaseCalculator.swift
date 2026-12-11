import Foundation

enum LunarPhaseCalculator {
    // Reference New Moon: 2000-01-06 18:14 UTC
    private static let referenceNewMoonUnix: TimeInterval = 947182440.0
    private static let synodicMonthDays: Double = 29.53058867

    static func calculate(date: Date) -> LunarMetadata {
        let daysSinceRef = (date.timeIntervalSince1970 - referenceNewMoonUnix) / 86400.0
        var age = daysSinceRef.truncatingRemainder(dividingBy: synodicMonthDays)
        if age < 0 { age += synodicMonthDays }

        let phaseRatio = age / synodicMonthDays
        let illumination = (1.0 - cos(2.0 * Double.pi * phaseRatio)) / 2.0 * 100.0
        let phase = classifyPhase(ratio: phaseRatio)

        return LunarMetadata(
            phase: phase,
            illuminationPercent: illumination,
            lunarAgeDays: age,
            calculationVersion: 1
        )
    }

    static func classifyPhase(ratio: Double) -> LunarPhaseType {
        let r = ratio.truncatingRemainder(dividingBy: 1.0)
        switch r {
        case 0.0..<0.035, 0.965...1.0: return .newMoon
        case 0.035..<0.215: return .waxingCrescent
        case 0.215..<0.285: return .firstQuarter
        case 0.285..<0.465: return .waxingGibbous
        case 0.465..<0.535: return .fullMoon
        case 0.535..<0.715: return .waningGibbous
        case 0.715..<0.785: return .lastQuarter
        default: return .waningCrescent
        }
    }
}
