package app.luminous.core.camera

import android.hardware.camera2.CameraCharacteristics
import android.os.Build
import androidx.annotation.OptIn
import androidx.camera.camera2.interop.Camera2CameraInfo
import androidx.camera.camera2.interop.ExperimentalCamera2Interop
import androidx.camera.core.CameraInfo
import androidx.camera.core.CameraSelector

object CameraCapabilityDetector {
    @OptIn(ExperimentalCamera2Interop::class)
    fun detect(cameraInfo: CameraInfo): CameraCapabilities {
        val c2Info = runCatching { Camera2CameraInfo.from(cameraInfo) }.getOrNull()
        val cameraId = c2Info?.cameraId.orEmpty()

        val lensFacing = when (cameraInfo.lensFacing) {
            CameraSelector.LENS_FACING_BACK -> CameraLensFacing.BACK
            CameraSelector.LENS_FACING_FRONT -> CameraLensFacing.FRONT
            else -> CameraLensFacing.UNKNOWN
        }

        val zoomState = cameraInfo.zoomState.value
        val minZoom = zoomState?.minZoomRatio ?: 1f
        val maxZoom = zoomState?.maxZoomRatio ?: 1f
        val zoomPresets = CameraCapabilities.filterZoomPresets(minZoom, maxZoom)

        val exposureState = cameraInfo.exposureState
        val evSupported = exposureState.isExposureCompensationSupported
        val evRange = exposureState.exposureCompensationRange
        val evStep = if (evSupported) exposureState.exposureCompensationStep.toFloat() else 0f

        val hwLevelInt = c2Info?.getCameraCharacteristic(CameraCharacteristics.INFO_SUPPORTED_HARDWARE_LEVEL)
        val afModes = c2Info?.getCameraCharacteristic(CameraCharacteristics.CONTROL_AF_AVAILABLE_MODES)
            ?.toList()
            ?: emptyList()

        val maxAfRegions = c2Info?.getCameraCharacteristic(CameraCharacteristics.CONTROL_MAX_REGIONS_AF) ?: 0
        val maxAeRegions = c2Info?.getCameraCharacteristic(CameraCharacteristics.CONTROL_MAX_REGIONS_AE) ?: 0
        val maxAwbRegions = c2Info?.getCameraCharacteristic(CameraCharacteristics.CONTROL_MAX_REGIONS_AWB) ?: 0

        val minFocusDist = c2Info?.getCameraCharacteristic(CameraCharacteristics.LENS_INFO_MINIMUM_FOCUS_DISTANCE)
        val hasAutoFocus = afModes.any {
            it == CameraCharacteristics.CONTROL_AF_MODE_AUTO ||
                it == CameraCharacteristics.CONTROL_AF_MODE_CONTINUOUS_PICTURE ||
                it == CameraCharacteristics.CONTROL_AF_MODE_MACRO
        } && (minFocusDist == null || minFocusDist > 0f)

        val supportsManualFocus = afModes.contains(CameraCharacteristics.CONTROL_AF_MODE_OFF) &&
            (minFocusDist ?: 0f) > 0f

        val supportsAeLock = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            c2Info?.getCameraCharacteristic(CameraCharacteristics.CONTROL_AE_LOCK_AVAILABLE) ?: false
        } else {
            false
        }
        val supportsAwbLock = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            c2Info?.getCameraCharacteristic(CameraCharacteristics.CONTROL_AWB_LOCK_AVAILABLE) ?: false
        } else {
            false
        }

        val capabilitiesList = c2Info?.getCameraCharacteristic(
            CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES,
        )?.toList() ?: emptyList()

        val isLogicalMultiCamera = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            capabilitiesList.contains(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES_LOGICAL_MULTI_CAMERA)
        } else {
            false
        }

        val physicalIds = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            runCatching {
                c2Info?.getCameraCharacteristic(CameraCharacteristics.LOGICAL_MULTI_CAMERA_SENSOR_SYNC_TYPE)
                // Camera2CameraInfo does not expose getPhysicalCameraIds() directly across all APIs;
                // rely on cameraInfo.physicalCameraInfos when available on CameraX 1.4+
                cameraInfo.physicalCameraInfos.mapNotNull { phys ->
                    runCatching { Camera2CameraInfo.from(phys).cameraId }.getOrNull()
                }
            }.getOrDefault(emptyList())
        } else {
            emptyList()
        }

        return CameraCapabilities(
            cameraId = cameraId,
            lensFacing = lensFacing,
            hardwareLevel = CameraCapabilities.hardwareLevelName(hwLevelInt),
            isLogicalMultiCamera = isLogicalMultiCamera,
            physicalCameraIds = physicalIds,
            minZoom = minZoom,
            maxZoom = maxZoom,
            zoomPresets = zoomPresets,
            afModes = afModes,
            maxAfRegions = maxAfRegions,
            maxAeRegions = maxAeRegions,
            maxAwbRegions = maxAwbRegions,
            hasAutoFocus = hasAutoFocus,
            supportsTapFocus = (hasAutoFocus && maxAfRegions > 0) || maxAeRegions > 0,
            supportsManualFocus = supportsManualFocus,
            supportsAeLock = supportsAeLock,
            supportsAwbLock = supportsAwbLock,
            minimumFocusDistance = minFocusDist,
            isExposureCompensationSupported = evSupported,
            minExposureIndex = evRange.lower,
            maxExposureIndex = evRange.upper,
            exposureStepEv = evStep,
            hasFlash = cameraInfo.hasFlashUnit(),
        )
    }
}
