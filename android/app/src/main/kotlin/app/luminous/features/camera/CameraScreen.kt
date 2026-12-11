package app.luminous.features.camera

import android.Manifest
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import app.luminous.core.camera.FilmPreviewView
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.outlined.BugReport
import androidx.compose.material.icons.rounded.Cameraswitch
import androidx.compose.material.icons.rounded.FlashAuto
import androidx.compose.material.icons.rounded.FlashOff
import androidx.compose.material.icons.rounded.FlashOn
import androidx.compose.material.icons.rounded.FlashlightOn
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.luminous.BuildConfig
import app.luminous.core.camera.CameraLensFacing
import app.luminous.core.camera.CameraSessionStatus
import app.luminous.core.camera.CameraXController
import app.luminous.core.camera.FlashMode
import app.luminous.core.camera.FocusState
import app.luminous.core.sensors.CameraOrientationMonitor
import app.luminous.core.sensors.DeviceOrientationObserver
import app.luminous.core.sensors.MomentLocationProvider
import app.luminous.core.sensors.MotionLevelMonitor
import app.luminous.designsystem.LuminousCameraColors
import app.luminous.designsystem.LuminousMotion
import app.luminous.designsystem.LuminousRadius
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTypography
import app.luminous.models.InspirationMode
import kotlin.math.abs
import kotlin.math.roundToInt

@Composable
fun CameraScreen(
    viewModel: CameraViewModel,
    onReturn: () -> Unit,
) {
    val context = LocalContext.current
    val lifecycleOwner = LocalLifecycleOwner.current
    val haptics = LocalHapticFeedback.current
    val state by viewModel.uiState.collectAsStateWithLifecycle()

    val controller = remember { CameraXController(context) }
    val cameraState by controller.cameraState.collectAsStateWithLifecycle()
    val levelMonitor = remember { MotionLevelMonitor(context) }
    val levelReading by levelMonitor.reading.collectAsStateWithLifecycle()
    val orientationMonitor = remember { CameraOrientationMonitor(context) }
    val sensorDiagnostics by orientationMonitor.diagnostics.collectAsStateWithLifecycle()
    val deviceOrientationObserver = remember { DeviceOrientationObserver(context) }
    val deviceOrientation by deviceOrientationObserver.state.collectAsStateWithLifecycle()
    val animatedIconRotation by animateFloatAsState(
        targetValue = deviceOrientation.iconRotationDegrees,
        animationSpec = tween(durationMillis = 220),
        label = "camera_icon_rotation",
    )

    LaunchedEffect(deviceOrientation.surfaceRotation) {
        controller.setTargetRotation(deviceOrientation.surfaceRotation)
    }

    var hasPermission by remember { mutableStateOf(controller.hasCameraPermission()) }
    val permissionLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestPermission(),
    ) { granted ->
        hasPermission = granted
    }

    var showContinuousZoom by remember { mutableStateOf(false) }
    var showDiagnostics by remember { mutableStateOf(false) }
    var confirmShutterDialog by remember { mutableStateOf(false) }
    var evDragAccumulator by remember { mutableFloatStateOf(0f) }

    fun performCapture() {
        val isFront = cameraState.capabilities.lensFacing == CameraLensFacing.FRONT
        val location = MomentLocationProvider.lastKnownFreshLocation(context)
        val orientation = orientationMonitor.snapshotOrientation(
            isFrontCamera = isFront,
            displayRotation = deviceOrientation.surfaceRotation,
            location = location,
        )
        val ambientLight = orientationMonitor.snapshotAmbientLight()
        viewModel.takePhoto(
            cameraController = controller,
            orientationSnapshot = orientation,
            ambientLightSnapshot = ambientLight,
            locationSnapshot = location,
        )
    }

    LaunchedEffect(Unit) {
        viewModel.refresh()
        if (!hasPermission) {
            permissionLauncher.launch(Manifest.permission.CAMERA)
        }
    }

    LaunchedEffect(state.captureCompleted) {
        if (state.captureCompleted) {
            onReturn()
        }
    }

    DisposableEffect(lifecycleOwner) {
        levelMonitor.start()
        orientationMonitor.start()
        deviceOrientationObserver.start()
        onDispose {
            levelMonitor.stop()
            orientationMonitor.stop()
            deviceOrientationObserver.stop()
            controller.unbind()
        }
    }

    val colors = LuminousTheme.colors
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(colors.cameraBackground)
            .padding(horizontal = LuminousSpacing.medium, vertical = LuminousSpacing.medium),
        verticalArrangement = Arrangement.SpaceBetween,
    ) {
        // Top bar
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(onClick = onReturn) {
                Icon(
                    imageVector = Icons.AutoMirrored.Rounded.ArrowBack,
                    contentDescription = "返回",
                    tint = LuminousCameraColors.primaryText,
                    modifier = Modifier.graphicsLayer { rotationZ = animatedIconRotation },
                )
            }

            Text(
                text = if (state.dailyPrompt?.mode == InspirationMode.FREESTYLE) {
                    "自由拍摄"
                } else {
                    state.dailyPrompt?.selectedPrompt?.title ?: "今日命题"
                },
                style = LuminousTypography.control,
                color = LuminousCameraColors.primaryText,
                maxLines = 1,
            )

            Row(verticalAlignment = Alignment.CenterVertically) {
                if (BuildConfig.DEBUG) {
                    IconButton(onClick = { showDiagnostics = true }) {
                        Icon(
                            imageVector = Icons.Outlined.BugReport,
                            contentDescription = "相机诊断",
                            tint = LuminousCameraColors.secondaryText,
                            modifier = Modifier.graphicsLayer { rotationZ = animatedIconRotation },
                        )
                    }
                }
                if (cameraState.capabilities.hasFlash) {
                    IconButton(onClick = { controller.cycleFlashMode() }) {
                        Icon(
                            imageVector = when (cameraState.flashMode) {
                                FlashMode.OFF -> Icons.Rounded.FlashOff
                                FlashMode.ON -> Icons.Rounded.FlashOn
                                FlashMode.AUTO -> Icons.Rounded.FlashAuto
                                FlashMode.TORCH -> Icons.Rounded.FlashlightOn
                            },
                            contentDescription = "闪光灯：${cameraState.flashMode.title}",
                            tint = if (cameraState.flashMode == FlashMode.OFF) {
                                LuminousCameraColors.primaryText
                            } else {
                                LuminousCameraColors.accent
                            },
                            modifier = Modifier.graphicsLayer { rotationZ = animatedIconRotation },
                        )
                    }
                }
                IconButton(onClick = { controller.switchCamera() }) {
                    Icon(
                        imageVector = Icons.Rounded.Cameraswitch,
                        contentDescription = "切换镜头",
                        tint = LuminousCameraColors.primaryText,
                        modifier = Modifier.graphicsLayer { rotationZ = animatedIconRotation },
                    )
                }
            }
        }

        // Viewfinder / Consumed / Permission Denied
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .weight(1f)
                .padding(vertical = LuminousSpacing.small),
            contentAlignment = Alignment.Center,
        ) {
            when {
                state.todayShutterState != null -> {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small),
                        modifier = Modifier.padding(LuminousSpacing.large),
                    ) {
                        Text(
                            text = "今日快门已使用",
                            style = LuminousTypography.section,
                            color = LuminousCameraColors.primaryText,
                        )
                        Text(
                            text = "每个自然日只有一次有效快门机会，请明日再来。",
                            style = LuminousTypography.supporting,
                            color = LuminousCameraColors.secondaryText,
                        )
                    }
                }
                !hasPermission -> {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(LuminousSpacing.medium),
                        modifier = Modifier.padding(LuminousSpacing.large),
                    ) {
                        Text(
                            text = "需要相机权限",
                            style = LuminousTypography.section,
                            color = LuminousCameraColors.primaryText,
                        )
                        Text(
                            text = "权限未开启不会消耗今日快门资格。",
                            style = LuminousTypography.supporting,
                            color = LuminousCameraColors.secondaryText,
                        )
                        Button(
                            onClick = {
                                val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                    data = Uri.fromParts("package", context.packageName, null)
                                }
                                context.startActivity(intent)
                            },
                            colors = ButtonDefaults.buttonColors(
                                containerColor = LuminousCameraColors.shutter,
                                contentColor = LuminousCameraColors.background,
                            ),
                            contentPadding = PaddingValues(horizontal = LuminousSpacing.large, vertical = LuminousSpacing.small),
                        ) {
                            Text("前往系统设置", style = LuminousTypography.control)
                        }
                    }
                }
                else -> {
                    val targetAspect = state.selectedFilm?.paperTemplate?.let {
                        it.imageWidth.toFloat() / it.imageHeight.toFloat().coerceAtLeast(1f)
                    } ?: (3f / 4f)
                    BoxWithConstraints(
                        modifier = Modifier.fillMaxSize(),
                        contentAlignment = Alignment.Center,
                    ) {
                        val availAspect = if (maxHeight > 0.dp) maxWidth / maxHeight else targetAspect
                        val frameModifier = if (availAspect > targetAspect) {
                            Modifier
                                .height(maxHeight)
                                .width(maxHeight * targetAspect)
                        } else {
                            Modifier
                                .width(maxWidth)
                                .height(maxWidth / targetAspect)
                        }
                        Box(
                            modifier = frameModifier
                                .clip(RoundedCornerShape(4.dp)),
                        ) {
                            AndroidView(
                                factory = { ctx ->
                                    FilmPreviewView(ctx).apply {
                                        setFilmProfile(state.selectedFilm)
                                    }
                                },
                                update = { previewView ->
                                    previewView.setFilmProfile(state.selectedFilm)
                                    controller.bind(lifecycleOwner, previewView)
                                },
                                modifier = Modifier.fillMaxSize(),
                            )

                            CameraPreviewGestureOverlay(
                                isFocusReticleVisible = cameraState.focusState != FocusState.IDLE,
                                isExposureSupported = cameraState.capabilities.isExposureCompensationSupported,
                                onTapFocus = { x, y ->
                                    evDragAccumulator = 0f
                                    controller.tapToFocus(x, y, lock = false)
                                },
                                onLongPressLock = { x, y ->
                                    haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                                    evDragAccumulator = 0f
                                    controller.tapToFocus(x, y, lock = true)
                                },
                                onPinchZoomDelta = { scale ->
                                    controller.setZoom(cameraState.zoomRatio * scale, fromPinch = true)
                                },
                                onPinchZoomEnd = {
                                    controller.endPinchZoom()
                                },
                                onExposureDragDelta = { deltaY ->
                                    evDragAccumulator -= deltaY
                                    val stepPx = 36f
                                    val steps = (evDragAccumulator / stepPx).toInt()
                                    if (steps != 0) {
                                        evDragAccumulator -= steps * stepPx
                                        controller.setExposureIndex(cameraState.exposureIndex + steps)
                                    }
                                },
                            )

                            FocusReticleOverlay(
                                cameraState = cameraState,
                                onUnlock = { controller.unlockFocusAndExposure() },
                            )

                            // Lightweight level indicator
                            Text(
                                text = if (levelReading.isLevel) "— 水平 —" else String.format("%.1f°", levelReading.rollDegrees),
                                style = LuminousTypography.eyebrow,
                                color = if (levelReading.isLevel) LuminousCameraColors.accent else LuminousCameraColors.primaryText.copy(alpha = 0.75f),
                                modifier = Modifier
                                    .align(Alignment.TopCenter)
                                    .padding(top = LuminousSpacing.compact),
                            )
                        }
                    }
                }
            }
        }

        // Film stock selector + Capability-driven Zoom + Shutter
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(LuminousSpacing.medium),
            modifier = Modifier.fillMaxWidth(),
        ) {
            (state.statusMessage ?: cameraState.lastError)?.let { msg ->
                Text(
                    text = msg,
                    style = LuminousTypography.supporting,
                    color = LuminousCameraColors.accent,
                )
            }

            if (state.filmPresets.isNotEmpty()) {
                val listState = rememberLazyListState()
                LazyRow(
                    state = listState,
                    horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.large),
                    contentPadding = PaddingValues(horizontal = LuminousSpacing.medium),
                ) {
                    items(state.filmPresets) { preset ->
                        val selected = preset.id == state.selectedFilmId
                        val textColor by animateColorAsState(
                            targetValue = if (selected) LuminousCameraColors.accent else LuminousCameraColors.secondaryText,
                            animationSpec = tween(durationMillis = LuminousMotion.FILM_SWITCH_MS),
                            label = "filmColor",
                        )
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(4.dp),
                            modifier = Modifier
                                .clickable { viewModel.selectFilm(preset.id) }
                                .padding(vertical = 4.dp),
                        ) {
                            Text(
                                text = preset.name,
                                style = LuminousTypography.eyebrow,
                                color = textColor,
                            )
                            Box(
                                modifier = Modifier
                                    .width(20.dp)
                                    .height(1.5.dp)
                                    .background(if (selected) LuminousCameraColors.accent else androidx.compose.ui.graphics.Color.Transparent),
                            )
                        }
                    }
                }
            }

            if (cameraState.capabilities.supportsZoomPresets) {
                val presets = cameraState.capabilities.zoomPresets
                if (showContinuousZoom) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.small),
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = LuminousSpacing.medium),
                    ) {
                        Text(
                            text = String.format("%.1f×", cameraState.zoomRatio),
                            style = LuminousTypography.eyebrow,
                            color = LuminousCameraColors.accent,
                        )
                        Slider(
                            value = cameraState.zoomRatio.coerceIn(
                                cameraState.capabilities.minZoom,
                                cameraState.capabilities.maxZoom,
                            ),
                            onValueChange = { controller.setZoom(it, fromPinch = true) },
                            onValueChangeFinished = { controller.endPinchZoom() },
                            valueRange = cameraState.capabilities.minZoom..cameraState.capabilities.maxZoom,
                            colors = SliderDefaults.colors(
                                thumbColor = LuminousCameraColors.accent,
                                activeTrackColor = LuminousCameraColors.accent,
                            ),
                            modifier = Modifier.weight(1f),
                        )
                        Text(
                            text = "收起",
                            style = LuminousTypography.eyebrow,
                            color = LuminousCameraColors.secondaryText,
                            modifier = Modifier.clickable { showContinuousZoom = false },
                        )
                    }
                } else {
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.large),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        val closestPreset = presets.minByOrNull { abs(it - cameraState.zoomRatio) }
                        presets.forEach { targetZoom ->
                            val active = closestPreset == targetZoom
                            val label = if (targetZoom < 1f || abs(targetZoom - targetZoom.roundToInt()) > 0.05f) {
                                String.format("%.1f×", targetZoom)
                            } else {
                                "${targetZoom.roundToInt()}×"
                            }
                            Text(
                                text = label,
                                style = LuminousTypography.eyebrow,
                                color = if (active) LuminousCameraColors.accent else LuminousCameraColors.unselected,
                                modifier = Modifier
                                    .combinedClickable(
                                        onClick = {
                                            haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                            controller.setZoom(targetZoom, fromPinch = false)
                                        },
                                        onLongClick = {
                                            haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                                            showContinuousZoom = true
                                        },
                                    )
                                    .padding(horizontal = 6.dp, vertical = 6.dp),
                            )
                        }
                    }
                }
            }

            val shutterEnabled = hasPermission &&
                cameraState.sessionStatus == CameraSessionStatus.READY &&
                state.todayShutterState == null &&
                !state.isCapturing

            Box(
                modifier = Modifier
                    .size(72.dp)
                    .clip(CircleShape)
                    .border(2.5.dp, LuminousCameraColors.shutter.copy(alpha = if (shutterEnabled) 1f else 0.35f), CircleShape)
                    .padding(6.dp)
                    .clip(CircleShape)
                    .background(LuminousCameraColors.shutter.copy(alpha = if (shutterEnabled) 1f else 0.35f))
                    .clickable(enabled = shutterEnabled) {
                        if (state.shutterWarningEnabled) {
                            confirmShutterDialog = true
                        } else {
                            performCapture()
                        }
                    },
            )
            Text(
                text = state.shutterHintText,
                style = LuminousTypography.eyebrow,
                color = LuminousCameraColors.secondaryText,
            )
        }
    }

    if (confirmShutterDialog) {
        app.luminous.designsystem.LuminousConfirmationDialog(
            title = "使用今日唯一快门？",
            message = "按下快门后，当天不能再次拍摄。",
            confirmText = "拍摄",
            dismissText = "再看看",
            onConfirm = {
                confirmShutterDialog = false
                performCapture()
            },
            onDismiss = { confirmShutterDialog = false },
        )
    }

    if (showDiagnostics && BuildConfig.DEBUG) {
        val isFront = cameraState.capabilities.lensFacing == CameraLensFacing.FRONT
        val location = MomentLocationProvider.lastKnownFreshLocation(context)
        CameraDiagnosticDialog(
            cameraState = cameraState,
            sensorDiagnostics = sensorDiagnostics,
            orientationSnapshot = orientationMonitor.snapshotOrientation(
                isFrontCamera = isFront,
                displayRotation = deviceOrientation.surfaceRotation,
                location = location,
            ),
            locationPermissionGranted = MomentLocationProvider.hasLocationPermission(context),
            onDismiss = { showDiagnostics = false },
        )
    }
}
