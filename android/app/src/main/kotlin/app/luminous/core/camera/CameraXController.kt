package app.luminous.core.camera

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import androidx.camera.core.Camera
import androidx.camera.core.CameraSelector
import androidx.camera.core.FocusMeteringAction
import androidx.camera.core.ImageCapture
import androidx.camera.core.ImageCaptureException
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleOwner
import app.luminous.core.shutter.CameraCapturing
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.suspendCancellableCoroutine
import java.util.concurrent.Executors
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

data class CameraCapabilities(
    val minZoom: Float = 1f,
    val maxZoom: Float = 1f,
    val hasFlash: Boolean = false,
    val minExposureIndex: Int = 0,
    val maxExposureIndex: Int = 0,
)

class CameraXController(private val context: Context) : CameraCapturing {
    private val captureExecutor = Executors.newSingleThreadExecutor()

    private var cameraProvider: ProcessCameraProvider? = null
    private var camera: Camera? = null
    private var imageCapture: ImageCapture? = null
    private var previewView: PreviewView? = null
    private var lifecycleOwner: LifecycleOwner? = null

    private val _isFrontCamera = MutableStateFlow(false)
    val isFrontCamera: StateFlow<Boolean> = _isFrontCamera.asStateFlow()

    private val _flashEnabled = MutableStateFlow(false)
    val flashEnabled: StateFlow<Boolean> = _flashEnabled.asStateFlow()

    private val _zoomRatio = MutableStateFlow(1f)
    val zoomRatio: StateFlow<Float> = _zoomRatio.asStateFlow()

    private val _capabilities = MutableStateFlow(CameraCapabilities())
    val capabilities: StateFlow<CameraCapabilities> = _capabilities.asStateFlow()

    private val _isReady = MutableStateFlow(false)
    val isReady: StateFlow<Boolean> = _isReady.asStateFlow()

    fun hasCameraPermission(): Boolean =
        ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) ==
            PackageManager.PERMISSION_GRANTED

    fun bind(owner: LifecycleOwner, targetPreviewView: PreviewView) {
        lifecycleOwner = owner
        previewView = targetPreviewView
        if (!hasCameraPermission()) {
            _isReady.value = false
            return
        }

        val future = ProcessCameraProvider.getInstance(context)
        future.addListener({
            runCatching {
                cameraProvider = future.get()
                rebindInternal()
            }.onFailure {
                _isReady.value = false
            }
        }, ContextCompat.getMainExecutor(context))
    }

    private fun rebindInternal() {
        val provider = cameraProvider ?: return
        val owner = lifecycleOwner ?: return
        val view = previewView ?: return

        val selector = if (_isFrontCamera.value) {
            CameraSelector.DEFAULT_FRONT_CAMERA
        } else {
            CameraSelector.DEFAULT_BACK_CAMERA
        }

        val preview = Preview.Builder().build().also {
            it.surfaceProvider = view.surfaceProvider
        }
        val capture = ImageCapture.Builder()
            .setCaptureMode(ImageCapture.CAPTURE_MODE_MAXIMIZE_QUALITY)
            .setFlashMode(
                if (_flashEnabled.value && !_isFrontCamera.value) {
                    ImageCapture.FLASH_MODE_ON
                } else {
                    ImageCapture.FLASH_MODE_OFF
                },
            )
            .build()

        provider.unbindAll()
        val boundCamera = provider.bindToLifecycle(owner, selector, preview, capture)
        camera = boundCamera
        imageCapture = capture

        val zoomState = boundCamera.cameraInfo.zoomState.value
        val exposureState = boundCamera.cameraInfo.exposureState
        _capabilities.value = CameraCapabilities(
            minZoom = zoomState?.minZoomRatio ?: 1f,
            maxZoom = zoomState?.maxZoomRatio ?: 1f,
            hasFlash = boundCamera.cameraInfo.hasFlashUnit(),
            minExposureIndex = exposureState.exposureCompensationRange.lower,
            maxExposureIndex = exposureState.exposureCompensationRange.upper,
        )
        _zoomRatio.value = 1f
        _isReady.value = true
    }

    fun switchCamera() {
        _isFrontCamera.value = !_isFrontCamera.value
        rebindInternal()
    }

    fun toggleFlash() {
        _flashEnabled.value = !_flashEnabled.value
        imageCapture?.flashMode = if (_flashEnabled.value && !_isFrontCamera.value) {
            ImageCapture.FLASH_MODE_ON
        } else {
            ImageCapture.FLASH_MODE_OFF
        }
    }

    fun setZoom(ratio: Float) {
        val cap = _capabilities.value
        val clamped = ratio.coerceIn(cap.minZoom, cap.maxZoom)
        _zoomRatio.value = clamped
        camera?.cameraControl?.setZoomRatio(clamped)
    }

    fun setExposureIndex(index: Int) {
        val cap = _capabilities.value
        val clamped = index.coerceIn(cap.minExposureIndex, cap.maxExposureIndex)
        camera?.cameraControl?.setExposureCompensationIndex(clamped)
    }

    fun focusAt(x: Float, y: Float) {
        val view = previewView ?: return
        val factory = view.meteringPointFactory
        val point = factory.createPoint(x, y)
        val action = FocusMeteringAction.Builder(point).build()
        camera?.cameraControl?.startFocusAndMetering(action)
    }

    fun unbind() {
        cameraProvider?.unbindAll()
        camera = null
        imageCapture = null
        _isReady.value = false
    }

    override suspend fun preflight() {
        if (!hasCameraPermission()) {
            throw IllegalStateException("Camera permission not granted")
        }
        if (!_isReady.value || imageCapture == null) {
            throw IllegalStateException("Camera not ready")
        }
    }

    override suspend fun capture(): ByteArray = suspendCancellableCoroutine { cont ->
        val capture = imageCapture
        if (capture == null) {
            cont.resumeWithException(IllegalStateException("ImageCapture not bound"))
            return@suspendCancellableCoroutine
        }

        capture.takePicture(
            captureExecutor,
            object : ImageCapture.OnImageCapturedCallback() {
                override fun onCaptureSuccess(image: ImageProxy) {
                    try {
                        val buffer = image.planes[0].buffer
                        val bytes = ByteArray(buffer.remaining())
                        buffer.get(bytes)
                        cont.resume(bytes)
                    } catch (t: Throwable) {
                        cont.resumeWithException(t)
                    } finally {
                        image.close()
                    }
                }

                override fun onError(exception: ImageCaptureException) {
                    cont.resumeWithException(exception)
                }
            },
        )
    }
}
