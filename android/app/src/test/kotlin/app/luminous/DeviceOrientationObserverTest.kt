package app.luminous

import android.view.Surface
import app.luminous.core.sensors.DeviceOrientationObserver
import org.junit.Assert.assertEquals
import org.junit.Test

class DeviceOrientationObserverTest {
    @Test
    fun `portrait transitions to expected surface rotations`() {
        assertEquals(
            Surface.ROTATION_0,
            DeviceOrientationObserver.classifyWithHysteresis(0, Surface.ROTATION_0),
        )
        assertEquals(
            Surface.ROTATION_270,
            DeviceOrientationObserver.classifyWithHysteresis(90, Surface.ROTATION_0),
        )
        assertEquals(
            Surface.ROTATION_180,
            DeviceOrientationObserver.classifyWithHysteresis(180, Surface.ROTATION_0),
        )
        assertEquals(
            Surface.ROTATION_90,
            DeviceOrientationObserver.classifyWithHysteresis(270, Surface.ROTATION_0),
        )
    }

    @Test
    fun `hysteresis prevents jitter around boundaries`() {
        // From ROTATION_0: 45 and 59 remain ROTATION_0; 60 switches to ROTATION_270
        assertEquals(
            Surface.ROTATION_0,
            DeviceOrientationObserver.classifyWithHysteresis(45, Surface.ROTATION_0),
        )
        assertEquals(
            Surface.ROTATION_0,
            DeviceOrientationObserver.classifyWithHysteresis(59, Surface.ROTATION_0),
        )
        assertEquals(
            Surface.ROTATION_270,
            DeviceOrientationObserver.classifyWithHysteresis(60, Surface.ROTATION_0),
        )

        // From ROTATION_90: 315 and 329 remain ROTATION_90; 330 switches back to ROTATION_0
        assertEquals(
            Surface.ROTATION_90,
            DeviceOrientationObserver.classifyWithHysteresis(315, Surface.ROTATION_90),
        )
        assertEquals(
            Surface.ROTATION_90,
            DeviceOrientationObserver.classifyWithHysteresis(329, Surface.ROTATION_90),
        )
        assertEquals(
            Surface.ROTATION_0,
            DeviceOrientationObserver.classifyWithHysteresis(330, Surface.ROTATION_90),
        )
    }

    @Test
    fun `normalizes negative and overflow angles`() {
        assertEquals(
            Surface.ROTATION_90,
            DeviceOrientationObserver.classifyWithHysteresis(-90, Surface.ROTATION_0),
        )
        assertEquals(
            Surface.ROTATION_270,
            DeviceOrientationObserver.classifyWithHysteresis(450, Surface.ROTATION_0),
        )
    }
}
