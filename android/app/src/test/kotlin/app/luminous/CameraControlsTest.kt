package app.luminous

import app.luminous.core.camera.CameraCapabilities
import app.luminous.core.camera.CameraDiagnosticReport
import app.luminous.core.camera.CameraLensFacing
import app.luminous.core.camera.CameraState
import app.luminous.core.camera.ExposureController
import app.luminous.core.camera.FlashController
import app.luminous.core.camera.FlashMode
import app.luminous.core.camera.ZoomController
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class CameraControlsTest {
    @Test
    fun zoomPresetsFilterDynamicallyAndHideFixedLens() {
        assertEquals(emptyList<Float>(), CameraCapabilities.filterZoomPresets(1.0f, 1.0f))
        assertEquals(listOf(1f, 2f, 3f, 5f), CameraCapabilities.filterZoomPresets(1.0f, 8.0f))
        assertEquals(listOf(0.5f, 0.6f, 1f, 2f), CameraCapabilities.filterZoomPresets(0.5f, 2.5f))

        val fixedCaps = CameraCapabilities(minZoom = 1f, maxZoom = 1f, zoomPresets = emptyList())
        assertFalse(fixedCaps.supportsZoomPresets)
        assertFalse(fixedCaps.supportsPinchZoom)
    }

    @Test
    fun zoomControllerClampsToDeviceRange() {
        val controller = ZoomController()
        val caps = CameraCapabilities(minZoom = 0.6f, maxZoom = 5.0f)
        assertEquals(0.6f, controller.clampZoom(0.2f, caps), 0.001f)
        assertEquals(5.0f, controller.clampZoom(10.0f, caps), 0.001f)
        assertEquals(2.5f, controller.clampZoom(2.5f, caps), 0.001f)
    }

    @Test
    fun exposureControllerComputesEvIndexAndClampsToCapabilities() {
        val controller = ExposureController()
        val caps = CameraCapabilities(
            isExposureCompensationSupported = true,
            minExposureIndex = -6,
            maxExposureIndex = 6,
            exposureStepEv = 0.5f,
        )
        assertEquals(3, controller.indexForEv(1.4f, caps))
        assertEquals(6, controller.indexForEv(10.0f, caps))
        assertEquals(-6, controller.indexForEv(-10.0f, caps))
        assertEquals(-1.5f, controller.evForIndex(-3, caps), 0.001f)

        val unsupportedCaps = CameraCapabilities(isExposureCompensationSupported = false)
        assertEquals(0, controller.clampIndex(4, unsupportedCaps))
        assertEquals(0f, controller.evForIndex(4, unsupportedCaps), 0.001f)
    }

    @Test
    fun flashControllerDegradesWhenNoFlashUnit() {
        val flash = FlashController()
        assertEquals(FlashMode.OFF, FlashMode.OFF.next(hasFlash = false))
        assertEquals(FlashMode.ON, FlashMode.OFF.next(hasFlash = true))
        assertEquals(FlashMode.AUTO, FlashMode.ON.next(hasFlash = true))
        assertEquals(FlashMode.TORCH, FlashMode.AUTO.next(hasFlash = true))
        assertEquals(FlashMode.OFF, FlashMode.TORCH.next(hasFlash = true))

        val effective = flash.applyMode(
            mode = FlashMode.TORCH,
            hasFlash = false,
            cameraControl = null,
            imageCapture = null,
        )
        assertEquals(FlashMode.OFF, effective)
    }

    @Test
    fun diagnosticReportFormatsCapabilitiesCleanly() {
        val state = CameraState(
            capabilities = CameraCapabilities(
                cameraId = "0",
                lensFacing = CameraLensFacing.BACK,
                hardwareLevel = "LEVEL_3",
                minZoom = 0.6f,
                maxZoom = 10.0f,
                zoomPresets = listOf(0.6f, 1f, 2f, 3f, 5f),
                isExposureCompensationSupported = true,
                minExposureIndex = -12,
                maxExposureIndex = 12,
                exposureStepEv = 0.1667f,
                hasFlash = true,
            ),
        )
        val report = CameraDiagnosticReport(state = state).formatReport()
        assertTrue(report.contains("Camera ID: 0 (后置)"))
        assertTrue(report.contains("Hardware Level: LEVEL_3"))
        assertTrue(report.contains("Zoom Range: 0.6x .. 10.0x"))
    }
}
