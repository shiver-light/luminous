package app.luminous.core.camera

import android.hardware.camera2.CameraCharacteristics
import android.os.Build
import app.luminous.core.sensors.SensorDiagnosticsSnapshot
import app.luminous.models.CameraOrientationMetadata

enum class CameraLensFacing(val label: String) {
    BACK("后置"),
    FRONT("前置"),
    UNKNOWN("未知");
}

enum class FocusState {
    IDLE,
    FOCUSING,
    FOCUSED,
    FOCUS_FAILED,
    FOCUS_LOCKED,
}

enum class LockState(val badgeText: String?) {
    NONE(null),
    AF_LOCK("AF LOCK"),
    AE_LOCK("AE LOCK"),
    AE_AF_LOCK("AE / AF LOCK"),
    LOCK_FAILED("LOCK FAILED"),
    UNSUPPORTED(null),
}

enum class FlashMode(val title: String) {
    OFF("关闭"),
    ON("开启"),
    AUTO("自动"),
    TORCH("常亮");

    fun next(hasFlash: Boolean): FlashMode = if (!hasFlash) {
        OFF
    } else {
        when (this) {
            OFF -> ON
            ON -> AUTO
            AUTO -> TORCH
            TORCH -> OFF
        }
    }
}

enum class CameraSessionStatus {
    IDLE,
    BINDING,
    READY,
    PERMISSION_DENIED,
    IN_USE_OR_ERROR,
}

data class CameraCapabilities(
    val cameraId: String = "",
    val lensFacing: CameraLensFacing = CameraLensFacing.BACK,
    val hardwareLevel: String = "UNKNOWN",
    val isLogicalMultiCamera: Boolean = false,
    val physicalCameraIds: List<String> = emptyList(),
    val minZoom: Float = 1f,
    val maxZoom: Float = 1f,
    val zoomPresets: List<Float> = emptyList(),
    val afModes: List<Int> = emptyList(),
    val maxAfRegions: Int = 0,
    val maxAeRegions: Int = 0,
    val maxAwbRegions: Int = 0,
    val hasAutoFocus: Boolean = false,
    val supportsTapFocus: Boolean = false,
    val supportsManualFocus: Boolean = false,
    val supportsAeLock: Boolean = false,
    val supportsAwbLock: Boolean = false,
    val minimumFocusDistance: Float? = null,
    val isExposureCompensationSupported: Boolean = false,
    val minExposureIndex: Int = 0,
    val maxExposureIndex: Int = 0,
    val exposureStepEv: Float = 0f,
    val hasFlash: Boolean = false,
) {
    val supportsFocusLock: Boolean
        get() = hasAutoFocus && maxAfRegions > 0

    val supportsZoomPresets: Boolean
        get() = zoomPresets.size > 1

    val supportsPinchZoom: Boolean
        get() = maxZoom > minZoom + 0.05f

    companion object {
        val CANDIDATE_ZOOM_PRESETS: List<Float> = listOf(0.5f, 0.6f, 1f, 2f, 3f, 5f)

        fun filterZoomPresets(minZoom: Float, maxZoom: Float): List<Float> {
            val usable = CANDIDATE_ZOOM_PRESETS.filter { ratio ->
                ratio >= minZoom - 0.05f && ratio <= maxZoom + 0.05f
            }
            return if (usable.size <= 1) emptyList() else usable
        }

        fun hardwareLevelName(level: Int?): String = when (level) {
            CameraCharacteristics.INFO_SUPPORTED_HARDWARE_LEVEL_LEGACY -> "LEGACY"
            CameraCharacteristics.INFO_SUPPORTED_HARDWARE_LEVEL_LIMITED -> "LIMITED"
            CameraCharacteristics.INFO_SUPPORTED_HARDWARE_LEVEL_FULL -> "FULL"
            CameraCharacteristics.INFO_SUPPORTED_HARDWARE_LEVEL_3 -> "LEVEL_3"
            CameraCharacteristics.INFO_SUPPORTED_HARDWARE_LEVEL_EXTERNAL -> "EXTERNAL"
            else -> "UNKNOWN"
        }
    }
}

data class CameraState(
    val sessionStatus: CameraSessionStatus = CameraSessionStatus.IDLE,
    val capabilities: CameraCapabilities = CameraCapabilities(),
    val zoomRatio: Float = 1f,
    val isZooming: Boolean = false,
    val focusState: FocusState = FocusState.IDLE,
    val lockState: LockState = LockState.NONE,
    val focusReticleX: Float? = null,
    val focusReticleY: Float? = null,
    val exposureIndex: Int = 0,
    val exposureEv: Float = 0f,
    val flashMode: FlashMode = FlashMode.OFF,
    val lastFocusResult: String = "none",
    val lastExposureResult: String = "none",
    val lastError: String? = null,
)

data class CameraDiagnosticReport(
    val brand: String = Build.BRAND ?: "Unknown",
    val model: String = Build.MODEL ?: "Unknown",
    val apiLevel: Int = Build.VERSION.SDK_INT,
    val cameraXVersion: String = "1.4.2",
    val state: CameraState,
    val sensorDiagnostics: SensorDiagnosticsSnapshot? = null,
    val orientationSnapshot: CameraOrientationMetadata? = null,
    val locationPermissionGranted: Boolean = false,
) {
    fun formatReport(): String {
        val c = state.capabilities
        return buildString {
            appendLine("=== Luminous Android Camera Diagnostics ===")
            appendLine("Device: $brand $model (API $apiLevel)")
            appendLine("CameraX: $cameraXVersion")
            appendLine("Camera ID: ${c.cameraId.ifEmpty { "none" }} (${c.lensFacing.label})")
            appendLine("Hardware Level: ${c.hardwareLevel}")
            appendLine("Logical Multi-Camera: ${c.isLogicalMultiCamera}")
            appendLine("Physical IDs: ${if (c.physicalCameraIds.isEmpty()) "none" else c.physicalCameraIds.joinToString()}")
            appendLine("AF Modes: ${c.afModes.joinToString()}")
            appendLine("Regions (AF/AE/AWB): ${c.maxAfRegions}/${c.maxAeRegions}/${c.maxAwbRegions}")
            appendLine("Min Focus Distance: ${c.minimumFocusDistance ?: "n/a"}")
            appendLine("AE Lock Available: ${c.supportsAeLock}, AWB Lock Available: ${c.supportsAwbLock}")
            appendLine("Zoom Range: ${c.minZoom}x .. ${c.maxZoom}x (current=${state.zoomRatio}x, presets=${c.zoomPresets})")
            appendLine("EV Supported: ${c.isExposureCompensationSupported} (range=${c.minExposureIndex}..${c.maxExposureIndex}, step=${c.exposureStepEv}, index=${state.exposureIndex}, ev=${state.exposureEv})")
            appendLine("Flash Available: ${c.hasFlash} (mode=${state.flashMode})")
            appendLine("Session Status: ${state.sessionStatus}")
            appendLine("Focus/Lock: ${state.focusState} / ${state.lockState}")
            appendLine("Last Focus Result: ${state.lastFocusResult}")
            appendLine("Last Exposure Result: ${state.lastExposureResult}")
            appendLine("Last Error: ${state.lastError ?: "none"}")
            if (sensorDiagnostics != null) {
                appendLine("--- Archive Sensors ---")
                appendLine("RotationVector: ${sensorDiagnostics.hasRotationVector}, GeomagneticRV: ${sensorDiagnostics.hasGeomagneticRotationVector}")
                appendLine("Magnetometer: ${sensorDiagnostics.hasMagnetometer}, Accelerometer: ${sensorDiagnostics.hasAccelerometer}, Light: ${sensorDiagnostics.hasLightSensor}")
                appendLine("Active Source: ${sensorDiagnostics.activeSensorSource} (accuracy=${sensorDiagnostics.accuracyLabel})")
                appendLine("Sample Age: ${sensorDiagnostics.lastSampleAgeMillis?.let { "${it}ms" } ?: "none"}")
                appendLine("Ambient Light: ${sensorDiagnostics.latestLux?.let { String.format("%.1f lux", it) } ?: "unavailable"}")
                appendLine("Location Permission: $locationPermissionGranted (${if (locationPermissionGranted) "solar+trueNorth" else "localTime+magneticNorth"})")
                if (orientationSnapshot != null) {
                    val azStr = orientationSnapshot.normalizedAzimuth?.let { String.format("%.1f°", it) } ?: "omitted"
                    appendLine("Heading: $azStr (${orientationSnapshot.referenceFrame.name})")
                    appendLine("Pitch/Elevation: ${String.format("%.1f°", orientationSnapshot.elevationDegrees)} (${orientationSnapshot.detailedPerspectiveTitle})")
                    appendLine("Roll: ${if (orientationSnapshot.rollReliable) String.format("%.1f°", orientationSnapshot.rollDegrees) else "unreliable"}")
                }
                appendLine("Sensor Unavailable Reason: ${sensorDiagnostics.unavailableReason ?: "none"}")
            }
        }
    }
}
