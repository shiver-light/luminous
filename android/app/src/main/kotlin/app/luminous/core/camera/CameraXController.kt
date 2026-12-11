package app.luminous.core.camera

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.util.Rational
import android.view.Surface
import androidx.camera.core.Camera
import androidx.camera.core.CameraSelector
import androidx.camera.core.DisplayOrientedMeteringPointFactory
import androidx.camera.core.ImageCapture
import androidx.camera.core.ImageCaptureException
import androidx.camera.core.Preview
import androidx.camera.core.SurfaceOrientedMeteringPointFactory
import androidx.camera.core.UseCaseGroup
import androidx.camera.core.ViewPort
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleOwner
import app.luminous.core.shutter.CameraCapturing
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

class CameraXController(private val context: Context) : CameraCapturing {
    private val captureExecutor = Executors.newSingleThreadExecutor()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    private val interopController = Camera2InteropController()
    private val zoomController = ZoomController()
    private val focusController = FocusController(interopController)
    private val exposureController = ExposureController()
    private val flashController = FlashController()

    private val sessionGeneration = AtomicInteger(0)
    private var focusAutoHideJob: Job? = null

    private var cameraProvider: ProcessCameraProvider? = null
    private var camera: Camera? = null
    private var imageCapture: ImageCapture? = null
    private var previewView: FilmPreviewView? = null
    private var lifecycleOwner: LifecycleOwner? = null
    private var isFrontCamera: Boolean = false
    private var targetSurfaceRotation: Int = Surface.ROTATION_0

    private val _cameraState = MutableStateFlow(CameraState())
    val cameraState: StateFlow<CameraState> = _cameraState.asStateFlow()

    fun hasCameraPermission(): Boolean =
        ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) ==
            PackageManager.PERMISSION_GRANTED

    fun bind(owner: LifecycleOwner, targetPreviewView: FilmPreviewView) {
        if (lifecycleOwner === owner && previewView === targetPreviewView && camera != null) {
            return
        }
        lifecycleOwner = owner
        previewView = targetPreviewView

        if (!hasCameraPermission()) {
            _cameraState.update { it.copy(sessionStatus = CameraSessionStatus.PERMISSION_DENIED) }
            return
        }

        _cameraState.update { it.copy(sessionStatus = CameraSessionStatus.BINDING, lastError = null) }
        val gen = sessionGeneration.incrementAndGet()
        val future = ProcessCameraProvider.getInstance(context)
        future.addListener({
            if (gen != sessionGeneration.get()) return@addListener
            runCatching {
                cameraProvider = future.get()
                rebindInternal(gen)
            }.onFailure { err ->
                _cameraState.update {
                    it.copy(
                        sessionStatus = CameraSessionStatus.IN_USE_OR_ERROR,
                        lastError = err.message ?: "CameraProvider init failed",
                    )
                }
            }
        }, ContextCompat.getMainExecutor(context))
    }

    private fun rebindInternal(gen: Int) {
        if (gen != sessionGeneration.get()) return
        val provider = cameraProvider ?: return
        val owner = lifecycleOwner ?: return
        val view = previewView ?: return

        focusAutoHideJob?.cancel()
        zoomController.reset()
        interopController.resetObservedStates()

        val selector = if (isFrontCamera) {
            CameraSelector.DEFAULT_FRONT_CAMERA
        } else {
            CameraSelector.DEFAULT_BACK_CAMERA
        }

        val previewBuilder = Preview.Builder()
        interopController.attachCaptureCallback(previewBuilder)
        val preview = previewBuilder.build().also {
            it.surfaceProvider = view.surfaceProvider
        }

        val capture = ImageCapture.Builder()
            .setCaptureMode(ImageCapture.CAPTURE_MODE_MAXIMIZE_QUALITY)
            .setTargetRotation(targetSurfaceRotation)
            .build()

        val useCaseGroupBuilder = UseCaseGroup.Builder()
            .addUseCase(preview)
            .addUseCase(capture)

        runCatching {
            provider.unbindAll()
            val boundCamera = provider.bindToLifecycle(owner, selector, useCaseGroupBuilder.build())
            camera = boundCamera
            imageCapture = capture

            val capabilities = CameraCapabilityDetector.detect(boundCamera.cameraInfo)
            val effectiveFlash = flashController.applyMode(
                mode = _cameraState.value.flashMode,
                hasFlash = capabilities.hasFlash,
                cameraControl = boundCamera.cameraControl,
                imageCapture = capture,
            )

            val initialZoom = boundCamera.cameraInfo.zoomState.value?.zoomRatio ?: 1f
            val initialEvIdx = boundCamera.cameraInfo.exposureState.exposureCompensationIndex
            val initialEv = exposureController.evForIndex(initialEvIdx, capabilities)

            _cameraState.value = CameraState(
                sessionStatus = CameraSessionStatus.READY,
                capabilities = capabilities,
                zoomRatio = initialZoom,
                isZooming = false,
                focusState = FocusState.IDLE,
                lockState = LockState.NONE,
                focusReticleX = null,
                focusReticleY = null,
                exposureIndex = initialEvIdx,
                exposureEv = initialEv,
                flashMode = effectiveFlash,
                lastFocusResult = "session_ready",
                lastExposureResult = "index=$initialEvIdx",
                lastError = null,
            )

            boundCamera.cameraInfo.zoomState.observe(owner) { zState ->
                if (gen != sessionGeneration.get() || zState == null) return@observe
                if (!_cameraState.value.isZooming) {
                    _cameraState.update { it.copy(zoomRatio = zState.zoomRatio) }
                }
            }
        }.onFailure { err ->
            _cameraState.update {
                it.copy(
                    sessionStatus = CameraSessionStatus.IN_USE_OR_ERROR,
                    lastError = err.message ?: "bindToLifecycle failed",
                )
            }
        }
    }

    fun setTargetRotation(surfaceRotation: Int) {
        targetSurfaceRotation = surfaceRotation
        imageCapture?.targetRotation = surfaceRotation
    }

    fun switchCamera() {
        isFrontCamera = !isFrontCamera
        val gen = sessionGeneration.incrementAndGet()
        rebindInternal(gen)
    }

    fun cycleFlashMode() {
        val state = _cameraState.value
        val next = state.flashMode.next(state.capabilities.hasFlash)
        val effective = flashController.applyMode(
            mode = next,
            hasFlash = state.capabilities.hasFlash,
            cameraControl = camera?.cameraControl,
            imageCapture = imageCapture,
        )
        _cameraState.update { it.copy(flashMode = effective) }
    }

    fun setZoom(ratio: Float, fromPinch: Boolean = false) {
        val state = _cameraState.value
        if (!state.capabilities.supportsPinchZoom && !state.capabilities.supportsZoomPresets) return
        val clamped = zoomController.applyZoom(
            cameraControl = camera?.cameraControl,
            requestedRatio = ratio,
            capabilities = state.capabilities,
            forceImmediate = !fromPinch,
        )
        _cameraState.update { it.copy(zoomRatio = clamped, isZooming = fromPinch) }
    }

    fun endPinchZoom() {
        val state = _cameraState.value
        zoomController.applyZoom(
            cameraControl = camera?.cameraControl,
            requestedRatio = state.zoomRatio,
            capabilities = state.capabilities,
            forceImmediate = true,
        )
        _cameraState.update { it.copy(isZooming = false) }
    }

    fun tapToFocus(localX: Float, localY: Float, lock: Boolean) {
        val cam = camera ?: return
        val view = previewView ?: return
        val state = _cameraState.value
        val caps = state.capabilities
        if (!caps.supportsTapFocus) return

        val gen = sessionGeneration.get()
        focusAutoHideJob?.cancel()

        val w = view.width.toFloat().coerceAtLeast(1f)
        val h = view.height.toFloat().coerceAtLeast(1f)
        val display = view.display
        val factory = if (display != null) {
            DisplayOrientedMeteringPointFactory(display, cam.cameraInfo, w, h)
        } else {
            SurfaceOrientedMeteringPointFactory(w, h)
        }
        val point = factory.createPoint(localX, localY)
        _cameraState.update {
            it.copy(
                focusReticleX = localX,
                focusReticleY = localY,
                focusState = FocusState.FOCUSING,
                lockState = if (lock) LockState.NONE else it.lockState,
            )
        }

        scope.launch {
            val outcome = focusController.focusAndMeter(
                cameraControl = cam.cameraControl,
                point = point,
                capabilities = caps,
                lock = lock,
            )
            if (gen != sessionGeneration.get()) return@launch
            _cameraState.update {
                it.copy(
                    focusState = outcome.focusState,
                    lockState = outcome.lockState,
                    lastFocusResult = outcome.detail,
                )
            }
            if (!lock && outcome.focusState != FocusState.FOCUS_LOCKED) {
                scheduleFocusAutoHide(gen)
            }
        }
    }

    fun unlockFocusAndExposure() {
        val cam = camera ?: return
        val caps = _cameraState.value.capabilities
        val gen = sessionGeneration.get()
        focusAutoHideJob?.cancel()
        scope.launch {
            focusController.unlock(cam.cameraControl, caps)
            if (gen != sessionGeneration.get()) return@launch
            _cameraState.update {
                it.copy(
                    focusState = FocusState.IDLE,
                    lockState = LockState.NONE,
                    focusReticleX = null,
                    focusReticleY = null,
                    lastFocusResult = "unlocked",
                )
            }
        }
    }

    fun setExposureIndex(requestedIndex: Int) {
        val cam = camera ?: return
        val caps = _cameraState.value.capabilities
        if (!caps.isExposureCompensationSupported) return
        val gen = sessionGeneration.get()
        val clamped = exposureController.clampIndex(requestedIndex, caps)
        val ev = exposureController.evForIndex(clamped, caps)
        _cameraState.update { it.copy(exposureIndex = clamped, exposureEv = ev) }

        if (_cameraState.value.lockState == LockState.NONE) {
            scheduleFocusAutoHide(gen)
        }

        scope.launch {
            val res = exposureController.setExposureIndex(cam.cameraControl, clamped, caps)
            if (gen != sessionGeneration.get()) return@launch
            res.onSuccess { actualIdx ->
                _cameraState.update {
                    it.copy(
                        exposureIndex = actualIdx,
                        exposureEv = exposureController.evForIndex(actualIdx, caps),
                        lastExposureResult = "index=$actualIdx",
                    )
                }
            }.onFailure { err ->
                val cause = (err as? java.util.concurrent.ExecutionException)?.cause ?: err
                if (cause is androidx.camera.core.CameraControl.OperationCanceledException) {
                    return@onFailure
                }
                _cameraState.update {
                    it.copy(
                        lastExposureResult = "failed:${cause.message}",
                        lastError = cause.message,
                    )
                }
            }
        }
    }

    private fun scheduleFocusAutoHide(gen: Int) {
        focusAutoHideJob?.cancel()
        focusAutoHideJob = scope.launch {
            delay(3_000L)
            if (gen != sessionGeneration.get()) return@launch
            if (_cameraState.value.lockState == LockState.NONE) {
                _cameraState.update {
                    it.copy(
                        focusState = FocusState.IDLE,
                        focusReticleX = null,
                        focusReticleY = null,
                    )
                }
            }
        }
    }

    fun unbind() {
        sessionGeneration.incrementAndGet()
        focusAutoHideJob?.cancel()
        zoomController.reset()
        interopController.resetObservedStates()
        cameraProvider?.unbindAll()
        camera = null
        imageCapture = null
        lifecycleOwner = null
        previewView = null
        _cameraState.update {
            it.copy(
                sessionStatus = CameraSessionStatus.IDLE,
                focusState = FocusState.IDLE,
                lockState = LockState.NONE,
                focusReticleX = null,
                focusReticleY = null,
            )
        }
    }

    override suspend fun preflight() {
        if (!hasCameraPermission()) {
            throw IllegalStateException("Camera permission not granted")
        }
        if (_cameraState.value.sessionStatus != CameraSessionStatus.READY || imageCapture == null) {
            throw IllegalStateException("Camera not ready")
        }
    }

    override suspend fun capture(): ByteArray = suspendCancellableCoroutine { cont ->
        val capture = imageCapture
        if (capture == null) {
            cont.resumeWithException(IllegalStateException("ImageCapture not bound"))
            return@suspendCancellableCoroutine
        }

        val outputStream = ByteArrayOutputStream()
        val metadata = ImageCapture.Metadata().apply {
            isReversedHorizontal = isFrontCamera
        }
        val outputOptions = ImageCapture.OutputFileOptions.Builder(outputStream)
            .setMetadata(metadata)
            .build()

        capture.takePicture(
            outputOptions,
            captureExecutor,
            object : ImageCapture.OnImageSavedCallback {
                override fun onImageSaved(outputFileResults: ImageCapture.OutputFileResults) {
                    try {
                        cont.resume(outputStream.toByteArray())
                    } catch (t: Throwable) {
                        cont.resumeWithException(t)
                    }
                }

                override fun onError(exception: ImageCaptureException) {
                    cont.resumeWithException(exception)
                }
            },
        )
    }
}
