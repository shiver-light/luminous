package app.luminous.core.camera

import androidx.camera.core.CameraControl
import androidx.camera.core.ImageCapture

class FlashController {
    fun applyMode(
        mode: FlashMode,
        hasFlash: Boolean,
        cameraControl: CameraControl?,
        imageCapture: ImageCapture?,
    ): FlashMode {
        val effective = if (hasFlash) mode else FlashMode.OFF
        when (effective) {
            FlashMode.OFF -> {
                cameraControl?.enableTorch(false)
                imageCapture?.flashMode = ImageCapture.FLASH_MODE_OFF
            }
            FlashMode.ON -> {
                cameraControl?.enableTorch(false)
                imageCapture?.flashMode = ImageCapture.FLASH_MODE_ON
            }
            FlashMode.AUTO -> {
                cameraControl?.enableTorch(false)
                imageCapture?.flashMode = ImageCapture.FLASH_MODE_AUTO
            }
            FlashMode.TORCH -> {
                imageCapture?.flashMode = ImageCapture.FLASH_MODE_OFF
                cameraControl?.enableTorch(true)
            }
        }
        return effective
    }
}
