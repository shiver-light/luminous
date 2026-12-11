package app.luminous.features.camera

import android.Manifest
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.camera.view.PreviewView
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Cameraswitch
import androidx.compose.material.icons.rounded.FlashOff
import androidx.compose.material.icons.rounded.FlashOn
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.luminous.core.camera.CameraXController
import app.luminous.core.sensors.MotionLevelMonitor
import app.luminous.designsystem.LuminousCameraColors
import app.luminous.designsystem.LuminousRadius
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTypography
import app.luminous.models.InspirationMode

@Composable
fun CameraScreen(
    viewModel: CameraViewModel,
    onReturn: () -> Unit,
) {
    val context = LocalContext.current
    val lifecycleOwner = LocalLifecycleOwner.current
    val state by viewModel.uiState.collectAsStateWithLifecycle()

    val controller = remember { CameraXController(context) }
    val levelMonitor = remember { MotionLevelMonitor(context) }
    val levelReading by levelMonitor.reading.collectAsStateWithLifecycle()
    val flashEnabled by controller.flashEnabled.collectAsStateWithLifecycle()
    val zoomRatio by controller.zoomRatio.collectAsStateWithLifecycle()
    val isReady by controller.isReady.collectAsStateWithLifecycle()

    var hasPermission by remember { mutableStateOf(controller.hasCameraPermission()) }
    val permissionLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestPermission(),
    ) { granted ->
        hasPermission = granted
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
        onDispose {
            levelMonitor.stop()
            controller.unbind()
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(LuminousCameraColors.background)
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

            Row {
                IconButton(onClick = { controller.toggleFlash() }) {
                    Icon(
                        imageVector = if (flashEnabled) Icons.Rounded.FlashOn else Icons.Rounded.FlashOff,
                        contentDescription = "闪光灯",
                        tint = if (flashEnabled) LuminousCameraColors.accent else LuminousCameraColors.primaryText,
                    )
                }
                IconButton(onClick = { controller.switchCamera() }) {
                    Icon(
                        imageVector = Icons.Rounded.Cameraswitch,
                        contentDescription = "切换镜头",
                        tint = LuminousCameraColors.primaryText,
                    )
                }
            }
        }

        // Viewfinder / Consumed / Permission Denied
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .weight(1f)
                .padding(vertical = LuminousSpacing.small)
                .clip(RoundedCornerShape(LuminousRadius.medium))
                .background(LuminousCameraColors.divider.copy(alpha = 0.25f)),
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
                    AndroidView(
                        factory = { ctx ->
                            PreviewView(ctx).also { previewView ->
                                controller.bind(lifecycleOwner, previewView)
                            }
                        },
                        modifier = Modifier
                            .fillMaxSize()
                            .pointerInput(Unit) {
                                detectTapGestures { offset ->
                                    controller.focusAt(offset.x, offset.y)
                                }
                            },
                    )

                    // Level badge
                    Surface(
                        color = LuminousCameraColors.background.copy(alpha = 0.65f),
                        shape = RoundedCornerShape(LuminousRadius.pill),
                        modifier = Modifier
                            .align(Alignment.TopCenter)
                            .padding(top = LuminousSpacing.small),
                    ) {
                        Text(
                            text = if (levelReading.isLevel) "水平" else String.format("%.1f°", levelReading.rollDegrees),
                            style = LuminousTypography.eyebrow,
                            color = if (levelReading.isLevel) LuminousCameraColors.accent else LuminousCameraColors.secondaryText,
                            modifier = Modifier.padding(horizontal = 12.dp, vertical = 4.dp),
                        )
                    }
                }
            }
        }

        // Film stock selector + Zoom + Shutter
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(LuminousSpacing.medium),
            modifier = Modifier.fillMaxWidth(),
        ) {
            state.statusMessage?.let { msg ->
                Text(
                    text = msg,
                    style = LuminousTypography.supporting,
                    color = LuminousCameraColors.accent,
                )
            }

            if (state.filmPresets.isNotEmpty()) {
                LazyRow(
                    horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.small),
                ) {
                    items(state.filmPresets) { preset ->
                        val selected = preset.id == state.selectedFilmId
                        Surface(
                            shape = RoundedCornerShape(LuminousRadius.pill),
                            color = if (selected) LuminousCameraColors.accent else LuminousCameraColors.background,
                            border = BorderStroke(1.dp, if (selected) LuminousCameraColors.accent else LuminousCameraColors.divider),
                            modifier = Modifier.clickable { viewModel.selectFilm(preset.id) },
                        ) {
                            Text(
                                text = preset.name,
                                style = LuminousTypography.eyebrow,
                                color = if (selected) LuminousCameraColors.background else LuminousCameraColors.primaryText,
                                modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp),
                            )
                        }
                    }
                }
            }

            Row(
                horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.small),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                listOf(1f, 2f).forEach { targetZoom ->
                    val active = kotlin.math.abs(zoomRatio - targetZoom) < 0.15f
                    Surface(
                        shape = CircleShape,
                        color = if (active) LuminousCameraColors.divider else LuminousCameraColors.background,
                        border = BorderStroke(1.dp, LuminousCameraColors.divider),
                        modifier = Modifier.clickable { controller.setZoom(targetZoom) },
                    ) {
                        Text(
                            text = "${targetZoom.toInt()}×",
                            style = LuminousTypography.eyebrow,
                            color = if (active) LuminousCameraColors.accent else LuminousCameraColors.primaryText,
                            modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp),
                        )
                    }
                }
            }

            val shutterEnabled = hasPermission && isReady && state.todayShutterState == null && !state.isCapturing
            Box(
                modifier = Modifier
                    .size(72.dp)
                    .clip(CircleShape)
                    .border(3.dp, LuminousCameraColors.shutter.copy(alpha = if (shutterEnabled) 1f else 0.35f), CircleShape)
                    .padding(6.dp)
                    .clip(CircleShape)
                    .background(LuminousCameraColors.shutter.copy(alpha = if (shutterEnabled) 1f else 0.35f))
                    .clickable(enabled = shutterEnabled) {
                        viewModel.takePhoto(controller)
                    },
            )
            Spacer(modifier = Modifier.height(LuminousSpacing.small))
        }
    }
}
