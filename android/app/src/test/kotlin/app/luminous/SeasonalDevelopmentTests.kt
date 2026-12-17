package app.luminous

import app.luminous.core.seasonal.ChemicalDefectType
import app.luminous.core.seasonal.DevelopmentState
import app.luminous.core.seasonal.SeasonalDevelopmentMode
import app.luminous.core.seasonal.SeasonalSplitMix64
import app.luminous.core.seasonal.SeasonalTemperatureSimulator
import app.luminous.core.seasonal.TemperatureDevelopmentEngine
import app.luminous.core.seasonal.TemperatureProvider
import app.luminous.core.seasonal.TemperatureSource
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime

class SeasonalDevelopmentTests {
    @Test
    fun `splitmix64 matches cross-platform reference vector`() {
        val prng = SeasonalSplitMix64(12345678901234567L)
        assertEquals(0.7298339782042161, prng.nextDouble(), 1e-12)
        assertEquals(0.39798211001947403, prng.nextDouble(), 1e-12)
    }

    @Test
    fun `temperature curve covers full range safely and continuously`() {
        val temps = listOf(-20.0, -10.0, -5.0, 0.0, 5.0, 13.0, 18.0, 22.0, 25.0, 30.0, 35.0, 40.0, 45.0)
        var prevCold = Double.MAX_VALUE
        var prevHeat = -1.0
        for (t in temps) {
            val (cold, heat) = TemperatureDevelopmentEngine.computeFactors(t)
            assertTrue(cold.isFinite() && cold in 0.0..1.0)
            assertTrue(heat.isFinite() && heat in 0.0..1.0)
            if (t <= 18.0) {
                assertTrue("cold should decrease monotonically", cold <= prevCold + 1e-9)
                prevCold = cold
            }
            if (t >= 25.0) {
                assertTrue("heat should increase monotonically", heat >= prevHeat - 1e-9)
                prevHeat = heat
            }
        }

        // Normal range 18..25 yields zero factors
        for (t in listOf(18.0, 22.0, 25.0)) {
            val (c, h) = TemperatureDevelopmentEngine.computeFactors(t)
            assertEquals(0.0, c, 0.0)
            assertEquals(0.0, h, 0.0)
        }

        // NaN and Infinity never enter pipeline
        assertEquals(0.0 to 0.0, TemperatureDevelopmentEngine.computeFactors(Double.NaN))
        assertEquals(0.0 to 0.0, TemperatureDevelopmentEngine.computeFactors(Double.POSITIVE_INFINITY))
        assertEquals(DevelopmentState.NORMAL, TemperatureDevelopmentEngine.classifyState(Double.NaN))
    }

    @Test
    fun `standard mode bypasses seasonal effects completely`() {
        val snap = TemperatureDevelopmentEngine.resolve(
            filmStockId = "polaroid_600",
            mode = SeasonalDevelopmentMode.STANDARD,
            temperatureCelsius = -12.0,
            temperatureSource = TemperatureSource.SIMULATED,
            capturedAtEpochMillis = 1765700000000L,
            timezoneIdentifier = "Asia/Shanghai",
            developmentSeed = 42L,
        )
        assertFalse(snap.resolvedRenderParameters.isApplied)
        assertNull(snap.temperatureCelsius)
        assertEquals(ChemicalDefectType.NONE.id, snap.defectType)
    }

    @Test
    fun `identical seed and inputs produce identical snapshot`() {
        val a = TemperatureDevelopmentEngine.resolve(
            filmStockId = "polaroid_sx70",
            mode = SeasonalDevelopmentMode.SEASONAL,
            temperatureCelsius = -5.0,
            temperatureSource = TemperatureSource.SIMULATED,
            capturedAtEpochMillis = 1765700000000L,
            timezoneIdentifier = "Asia/Shanghai",
            developmentSeed = 99887766L,
        )
        val b = TemperatureDevelopmentEngine.resolve(
            filmStockId = "polaroid_sx70",
            mode = SeasonalDevelopmentMode.SEASONAL,
            temperatureCelsius = -5.0,
            temperatureSource = TemperatureSource.SIMULATED,
            capturedAtEpochMillis = 1765700000000L,
            timezoneIdentifier = "Asia/Shanghai",
            developmentSeed = 99887766L,
        )
        assertEquals(a, b)

        val c = TemperatureDevelopmentEngine.resolve(
            filmStockId = "polaroid_sx70",
            mode = SeasonalDevelopmentMode.SEASONAL,
            temperatureCelsius = -5.0,
            temperatureSource = TemperatureSource.SIMULATED,
            capturedAtEpochMillis = 1765700000000L,
            timezoneIdentifier = "Asia/Shanghai",
            developmentSeed = 11223344L,
        )
        assertNotEquals(a.resolvedRenderParameters.redGain, c.resolvedRenderParameters.redGain)
    }

    @Test
    fun `offline simulator handles leap year, year boundary, midnight, and southern hemisphere`() {
        val zone = ZoneId.of("Asia/Shanghai")
        val dec31 = ZonedDateTime.of(2025, 12, 31, 23, 55, 0, 0, zone).toInstant().toEpochMilli()
        val jan01 = ZonedDateTime.of(2026, 1, 1, 0, 5, 0, 0, zone).toInstant().toEpochMilli()
        val tDec = SeasonalTemperatureSimulator.simulateCelsius(dec31, zone)
        val tJan = SeasonalTemperatureSimulator.simulateCelsius(jan01, zone)
        assertTrue(kotlin.math.abs(tDec - tJan) < 1.5)

        // Leap day 2024-02-29
        val leapBase = SeasonalTemperatureSimulator.seasonalBaseTemperature(LocalDate.of(2024, 2, 29), false)
        assertTrue(leapBase in 2.0..10.0)

        // Southern hemisphere flips July (winter) vs Northern July (summer)
        val julyNoon = ZonedDateTime.of(2026, 7, 15, 14, 0, 0, 0, zone).toInstant().toEpochMilli()
        val northJuly = SeasonalTemperatureSimulator.simulateCelsius(julyNoon, zone, isSouthernHemisphere = false)
        val southJuly = SeasonalTemperatureSimulator.simulateCelsius(julyNoon, zone, isSouthernHemisphere = true)
        assertTrue(northJuly > 25.0)
        assertTrue(southJuly < 10.0)

        // Repeated calls same day return identical temperature
        assertEquals(
            TemperatureProvider.resolveTemperature(SeasonalDevelopmentMode.SEASONAL, julyNoon, zone),
            TemperatureProvider.resolveTemperature(SeasonalDevelopmentMode.SEASONAL, julyNoon, zone),
        )
    }
}
