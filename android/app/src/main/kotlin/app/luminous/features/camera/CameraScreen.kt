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
import androidx.compose.foundation.Image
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
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.luminous.BuildConfig
import app.luminous.core.acrosstime.AcrossTimeWorkState
import app.luminous.core.acrosstime.CaptureFormat
import app.luminous.core.acrosstime.DoubleExposurePreviewMode
import app.luminous.core.camera.CameraLensFacing
import app.luminous.core.camera.CameraSessionStatus
import app.luminous.core.camera.CameraXController
import app.luminous.core.camera.FlashMode
import app.luminous.core.camera.FocusState
import app.luminous.core.sensors.CameraOrientationMonitor
import app.luminous.core.seasonal.SeasonalDevelopmentMode
import app.luminous.core.seasonal.TemperatureDevelopmentEngine
import app.luminous.core.seasonal.TemperatureProvider
import app.luminous.core.seasonal.TemperatureResponseProfile
import app.luminous.core.seasonal.TemperatureSource
import app.luminous.core.sensors.DeviceOrientationObserver
import app.luminous.core.sensors.MomentLocationProvider
import app.luminous.core.sensors.MotionLevelMonitor
import app.luminous.core.together.CaptureSchedule
import app.luminous.core.together.TogetherCaptureMode
import app.luminous.core.together.TogetherCoordinator
import app.luminous.designsystem.LuminousCameraColors
import app.luminous.designsystem.LuminousMotion
import app.luminous.designsystem.LuminousRadius
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTypography
import app.luminous.features.home.CaptureFormatIcon
import app.luminous.features.home.CaptureFormatSheet
import app.luminous.models.InspirationMode
import kotlin.math.abs
import kotlin.math.roundToInt

@Composable
fun CameraScreen(
    viewModel: CameraViewModel,
    togetherCoordinator: TogetherCoordinator? = null,
    onReturn: () -> Unit,
    onOpenBetweenUs: () -> Unit = {},
) {
    val context = LocalContext.current
    val lifecycleOwner = LocalLifecycleOwner.current
    val haptics = LocalHapticFeedback.current
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val togetherState = togetherCoordinator?.uiState?.collectAsStateWithLifecycle()?.value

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
    var showFormatSheet by remember { mutableStateOf(false) }
    var showReferencePreview by remember { mutableStateOf(false) }
    var showFinalizeUnfinishedConfirm by remember { mutableStateOf(false) }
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

            val presentation = app.luminous.core.together.CapturePromptResolver.resolve(
                togetherSession = togetherState?.togetherSession,
                isPaired = togetherState?.isPaired == true,
                isTogetherScope = togetherState?.isTogetherScope == true,
                myUserId = togetherState?.currentUserId,
                personalMode = state.dailyPrompt?.mode,
                personalPrompt = state.dailyPrompt?.selectedPrompt,
                acrossTimeWork = state.activeAcrossTimeWork,
                dayKey = togetherState?.togetherSession?.sessionDate ?: state.dailyPrompt?.dayKey.orEmpty(),
            )
            Column(
                modifier = Modifier.weight(1f),
                horizontalAlignment = Alignment.Start,
            ) {
                Text(
                    text = presentation.cameraEyebrow,
                    style = LuminousTypography.eyebrow.copy(fontSize = 10.sp),
                    color = LuminousCameraColors.secondaryText,
                    maxLines = 1,
                )
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    val swatchColor = if (presentation.isColorPair && presentation.myColorHex != null) {
                        runCatching { Color(android.graphics.Color.parseColor(presentation.myColorHex)) }.getOrNull()
                    } else {
                        null
                    }
                    if (swatchColor != null) {
                        Box(
                            modifier = Modifier
                                .size(12.dp)
                                .background(swatchColor, RoundedCornerShape(3.dp)),
                        )
                    }
                    Text(
                        text = presentation.cameraTitle,
                        style = LuminousTypography.control,
                        color = LuminousCameraColors.primaryText,
                        maxLines = 1,
                    )
                }
            }

            Row(verticalAlignment = Alignment.CenterVertically) {
                if (state.captureFormat == CaptureFormat.DOUBLE_EXPOSURE &&
                    state.activeAcrossTimeWork?.state == AcrossTimeWorkState.READY_FOR_SECOND &&
                    state.firstFrameReferenceBitmap != null
                ) {
                    Text(
                        text = state.doubleExposurePreviewMode.label,
                        style = LuminousTypography.eyebrow.copy(fontSize = 11.sp),
                        color = if (state.doubleExposurePreviewMode == DoubleExposurePreviewMode.CLEAR) {
                            LuminousCameraColors.secondaryText
                        } else {
                            LuminousCameraColors.accent
                        },
                        modifier = Modifier
                            .clip(RoundedCornerShape(6.dp))
                            .border(
                                0.8.dp,
                                LuminousCameraColors.secondaryText.copy(alpha = 0.45f),
                                RoundedCornerShape(6.dp),
                            )
                            .clickable { viewModel.toggleDoubleExposurePreviewMode() }
                            .padding(horizontal = 8.dp, vertical = 4.dp),
                    )
                    Spacer(Modifier.width(4.dp))
                }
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
                    val targetAspect = if (state.captureFormat == CaptureFormat.HALF_FRAME) {
                        0.75f
                    } else {
                        state.selectedFilm?.paperTemplate?.let {
                            it.imageWidth.toFloat() / it.imageHeight.toFloat().coerceAtLeast(1f)
                        } ?: (3f / 4f)
                    }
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

                            val refBmp = state.firstFrameReferenceBitmap
                            if (state.captureFormat == CaptureFormat.DOUBLE_EXPOSURE &&
                                state.activeAcrossTimeWork?.state == AcrossTimeWorkState.READY_FOR_SECOND &&
                                refBmp != null &&
                                state.doubleExposurePreviewMode != DoubleExposurePreviewMode.CLEAR
                            ) {
                                val overlayAlpha = if (state.doubleExposurePreviewMode == DoubleExposurePreviewMode.LIVE) {
                                    0.48f
                                } else {
                                    0.28f
                                }
                                Image(
                                    bitmap = refBmp.asImageBitmap(),
                                    contentDescription = "第一张底片参考",
                                    contentScale = ContentScale.Crop,
                                    alpha = overlayAlpha,
                                    modifier = Modifier.fillMaxSize(),
                                )
                            }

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
                val seasonalHint = remember(state.selectedFilmId, state.seasonalDevelopmentMode) {
                    if (!TemperatureResponseProfile.isSupportedPolaroid(state.selectedFilmId)) {
                        null
                    } else {
                        val mode = state.seasonalDevelopmentMode
                        if (mode == SeasonalDevelopmentMode.STANDARD) {
                            "STANDARD"
                        } else {
                            val reading = TemperatureProvider.resolveTemperature(
                                mode = mode,
                                nowMillis = System.currentTimeMillis(),
                                zoneId = java.time.ZoneId.systemDefault(),
                            )
                            val temp = reading.celsius
                            if (temp != null) {
                                val tag = TemperatureDevelopmentEngine.classifyState(temp).titleEn.uppercase()
                                if (reading.source == TemperatureSource.ACTUAL) "${temp.toInt()}°C · $tag"
                                else "SIMULATED · $tag"
                            } else null
                        }
                    }
                }
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = LuminousSpacing.medium),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    if (seasonalHint != null) {
                        Text(
                            text = "${state.selectedFilm?.name?.uppercase() ?: ""} · $seasonalHint",
                            style = LuminousTypography.eyebrow.copy(fontSize = 10.sp),
                            color = LuminousCameraColors.secondaryText.copy(alpha = 0.78f),
                        )
                    } else {
                        Spacer(Modifier.width(1.dp))
                    }
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(5.dp),
                        modifier = Modifier
                            .clip(RoundedCornerShape(6.dp))
                            .border(
                                0.8.dp,
                                LuminousCameraColors.secondaryText.copy(alpha = 0.35f),
                                RoundedCornerShape(6.dp),
                            )
                            .clickable { showFormatSheet = true }
                            .padding(horizontal = 8.dp, vertical = 4.dp),
                    ) {
                        CaptureFormatIcon(
                            format = state.captureFormat,
                            color = if (state.captureFormat.isAcrossTime) {
                                LuminousCameraColors.accent
                            } else {
                                LuminousCameraColors.secondaryText
                            },
                            size = 13.dp,
                        )
                        Text(
                            text = "FORMAT · ${state.captureFormat.chineseName}",
                            style = LuminousTypography.eyebrow.copy(fontSize = 10.sp),
                            color = if (state.captureFormat.isAcrossTime) {
                                LuminousCameraColors.accent
                            } else {
                                LuminousCameraColors.primaryText
                            },
                        )
                    }
                }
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

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.Center,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                val halfFrameRef = if (
                    state.captureFormat == CaptureFormat.HALF_FRAME &&
                    state.activeAcrossTimeWork?.state == AcrossTimeWorkState.READY_FOR_SECOND
                ) {
                    state.firstFrameReferenceBitmap
                } else {
                    null
                }
                if (halfFrameRef != null) {
                    Image(
                        bitmap = halfFrameRef.asImageBitmap(),
                        contentDescription = "第一格参考图",
                        contentScale = ContentScale.Crop,
                        modifier = Modifier
                            .size(width = 38.dp, height = 50.dp)
                            .clip(RoundedCornerShape(4.dp))
                            .border(1.dp, LuminousCameraColors.accent.copy(alpha = 0.7f), RoundedCornerShape(4.dp))
                            .clickable { showReferencePreview = true },
                    )
                    Spacer(Modifier.width(24.dp))
                }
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
                if (halfFrameRef != null) {
                    Spacer(Modifier.width(62.dp))
                }
            }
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

    LaunchedEffect(togetherState?.isCaptureFormatLocked) {
        if (togetherState?.isCaptureFormatLocked == true) {
            showFormatSheet = false
        }
    }

    if (showFormatSheet) {
        CaptureFormatSheet(
            selectedFormat = state.captureFormat,
            isFormatLocked = state.isFormatLocked || (togetherState?.isPaired == true && togetherState.isCaptureFormatLocked),
            hasUnfinishedWork = state.activeAcrossTimeWork != null,
            onSelect = { format ->
                viewModel.selectCaptureFormat(format)
                showFormatSheet = false
            },
            onFinalizeUnfinished = if (state.activeAcrossTimeWork != null) {
                {
                    showFormatSheet = false
                    showFinalizeUnfinishedConfirm = true
                }
            } else {
                null
            },
            isPaired = togetherState?.isPaired == true,
            isTogetherScope = togetherState?.isPaired == true,
            selectedTogetherMode = togetherState?.effectiveCaptureFormat ?: TogetherCaptureMode.SAME_PROMPT,
            selectedTogetherSchedule = CaptureSchedule.SAME_DAY,
            onSelectTogetherScope = {},
            onSelectTogetherMode = { mode ->
                togetherCoordinator?.selectMode(mode)
                showFormatSheet = false
            },
            onSelectTogetherSchedule = {
                showFormatSheet = false
            },
            onInvitePartner = {
                showFormatSheet = false
                onOpenBetweenUs()
            },
            onDismiss = { showFormatSheet = false },
        )
    }

    if (showFinalizeUnfinishedConfirm) {
        app.luminous.designsystem.LuminousConfirmationDialog(
            title = "保留这一张？",
            message = "结束当前跨日拍摄后，已拍下的第一张作品会保留为单幅作品。",
            confirmText = "保留为单幅",
            dismissText = "继续等待",
            onConfirm = {
                showFinalizeUnfinishedConfirm = false
                viewModel.finalizeUnfinishedAsSingle()
            },
            onDismiss = { showFinalizeUnfinishedConfirm = false },
        )
    }

    val previewBmp = state.firstFrameReferenceBitmap
    if (showReferencePreview && previewBmp != null) {
        Dialog(onDismissRequest = { showReferencePreview = false }) {
            Box(
                modifier = Modifier
                    .clip(RoundedCornerShape(LuminousRadius.medium))
                    .background(LuminousCameraColors.background)
                    .padding(12.dp),
            ) {
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Text(
                        text = "01 · 第一格参考",
                        style = LuminousTypography.eyebrow,
                        color = LuminousCameraColors.secondaryText,
                    )
                    Image(
                        bitmap = previewBmp.asImageBitmap(),
                        contentDescription = "第一格参考大图",
                        contentScale = ContentScale.Fit,
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(8.dp))
                            .clickable { showReferencePreview = false },
                    )
                }
            }
        }
    }
}
