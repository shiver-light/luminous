package app.luminous.features.together

import android.graphics.Bitmap
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Surface
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.IntOffset
import app.luminous.core.together.PartnerEvent
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTypography
import kotlin.math.roundToInt
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.text.style.TextOverflow
import app.luminous.core.together.TogetherParticipantProgress
import app.luminous.core.together.TogetherProgressSnapshot
import kotlin.math.abs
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
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.window.Dialog
import androidx.core.content.ContextCompat
import androidx.lifecycle.compose.LocalLifecycleOwner
import app.luminous.core.pairing.PairingService
import com.google.zxing.BarcodeFormat
import com.google.zxing.BinaryBitmap
import com.google.zxing.MultiFormatReader
import com.google.zxing.PlanarYUVLuminanceSource
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.qrcode.QRCodeWriter
import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.concurrent.Executors
import kotlin.math.abs

@Composable
fun InterlockingCirclesGlyph(
    modifier: Modifier = Modifier,
    width: Dp = 84.dp,
    strokeColor: Color = MaterialTheme.colorScheme.onBackground,
    leftColor: Color? = null,
    rightColor: Color? = null,
    animateOverlap: Boolean = false,
) {
    var overlapped by remember { mutableStateOf(!animateOverlap) }
    LaunchedEffect(animateOverlap) {
        if (animateOverlap) overlapped = true
    }
    val factor by animateFloatAsState(
        targetValue = if (overlapped) 0.34f else 0.62f,
        animationSpec = tween(durationMillis = 600, easing = FastOutSlowInEasing),
        label = "overlap",
    )
    val diameterDp = width * 0.58f
    Canvas(modifier = modifier.size(width = width, height = diameterDp + 4.dp)) {
        val diameter = size.width * 0.58f
        val radius = diameter / 2f
        val centerY = size.height / 2f
        val offset = diameter * factor
        val stroke = Stroke(width = 1.2.dp.toPx())

        val leftCenter = Offset(size.width / 2f - offset, centerY)
        val rightCenter = Offset(size.width / 2f + offset, centerY)

        if (leftColor != null) {
            drawCircle(color = leftColor.copy(alpha = 0.28f), radius = radius, center = leftCenter)
        }
        drawCircle(color = strokeColor.copy(alpha = 0.82f), radius = radius, center = leftCenter, style = stroke)

        if (rightColor != null) {
            drawCircle(color = rightColor.copy(alpha = 0.28f), radius = radius, center = rightCenter)
        }
        drawCircle(color = strokeColor.copy(alpha = 0.82f), radius = radius, center = rightCenter, style = stroke)
    }
}

@Composable
fun LocalQrCodeImage(
    payload: String,
    modifier: Modifier = Modifier,
    size: Dp = 184.dp,
) {
    val bitmap = remember(payload) { generateQrBitmap(payload, 512) }
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(8.dp))
            .background(Color(0xFFF8F7F4))
            .padding(16.dp)
            .semantics { contentDescription = "双人邀请二维码" },
        contentAlignment = Alignment.Center,
    ) {
        if (bitmap != null) {
            Image(
                bitmap = bitmap.asImageBitmap(),
                contentDescription = "双人邀请二维码",
                modifier = Modifier.size(size),
            )
        }
    }
}

private fun generateQrBitmap(content: String, px: Int): Bitmap? = runCatching {
    val matrix = QRCodeWriter().encode(content, BarcodeFormat.QR_CODE, px, px)
    val bmp = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
    for (x in 0 until px) {
        for (y in 0 until px) {
            bmp.setPixel(x, y, if (matrix.get(x, y)) android.graphics.Color.BLACK else 0xFFF8F7F4.toInt())
        }
    }
    bmp
}.getOrNull()

/**
 * Isolated CameraX + ZXing QR scanner for BETWEEN US invitations.
 * Never touches ShutterGate or CameraViewModel.
 */
@Composable
fun QrScannerDialog(
    onCodeScanned: (String) -> Unit,
    onDismiss: () -> Unit,
) {
    val context = LocalContext.current
    val lifecycleOwner = LocalLifecycleOwner.current
    val executor = remember { Executors.newSingleThreadExecutor() }
    var emitted by remember { mutableStateOf(false) }

    DisposableEffect(Unit) {
        onDispose { executor.shutdown() }
    }

    Dialog(onDismissRequest = onDismiss) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(380.dp)
                .clip(RoundedCornerShape(16.dp))
                .background(Color.Black),
        ) {
            AndroidView(
                modifier = Modifier.fillMaxSize(),
                factory = { ctx ->
                    val previewView = PreviewView(ctx)
                    val cameraProviderFuture = ProcessCameraProvider.getInstance(ctx)
                    cameraProviderFuture.addListener({
                        val provider = cameraProviderFuture.get()
                        val preview = Preview.Builder().build().also {
                            it.surfaceProvider = previewView.surfaceProvider
                        }
                        val analysis = ImageAnalysis.Builder()
                            .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
                            .build()
                        val reader = MultiFormatReader()
                        analysis.setAnalyzer(executor) { imageProxy ->
                            if (emitted) {
                                imageProxy.close()
                                return@setAnalyzer
                            }
                            try {
                                val buffer = imageProxy.planes[0].buffer
                                val bytes = ByteArray(buffer.remaining())
                                buffer.get(bytes)
                                val source = PlanarYUVLuminanceSource(
                                    bytes,
                                    imageProxy.width,
                                    imageProxy.height,
                                    0,
                                    0,
                                    imageProxy.width,
                                    imageProxy.height,
                                    false,
                                )
                                val result = reader.decodeWithState(BinaryBitmap(HybridBinarizer(source)))
                                val parsed = PairingService.parseInviteCode(result.text)
                                if (parsed != null && !emitted) {
                                    emitted = true
                                    ContextCompat.getMainExecutor(ctx).execute {
                                        onCodeScanned(parsed)
                                        onDismiss()
                                    }
                                }
                            } catch (_: Exception) {
                            } finally {
                                imageProxy.close()
                            }
                        }
                        runCatching {
                            provider.unbindAll()
                            provider.bindToLifecycle(lifecycleOwner, CameraSelector.DEFAULT_BACK_CAMERA, preview, analysis)
                        }
                    }, ContextCompat.getMainExecutor(ctx))
                    previewView
                },
            )
            TextButton(
                onClick = onDismiss,
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .padding(12.dp),
            ) {
                Text("关闭", color = Color.White)
            }
        }
    }
}

@Composable
fun TogetherStatusDots(
    leftInitial: String,
    rightInitial: String,
    leftProgress: TogetherParticipantProgress,
    rightProgress: TogetherParticipantProgress,
    leftChromaHex: String? = null,
    rightChromaHex: String? = null,
    accentColor: Color = MaterialTheme.colorScheme.primary,
    onClick: (() -> Unit)? = null,
) {
    val rowModifier = if (onClick != null) {
        Modifier
            .defaultMinSize(minHeight = 48.dp)
            .clickable(onClick = onClick)
            .padding(vertical = 4.dp)
    } else {
        Modifier.defaultMinSize(minHeight = 24.dp)
    }
    Row(
        modifier = rowModifier,
        horizontalArrangement = Arrangement.spacedBy(22.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        StatusDotItem(leftInitial, leftProgress, leftChromaHex, accentColor)
        StatusDotItem(rightInitial, rightProgress, rightChromaHex, accentColor)
    }
}

@Composable
fun TogetherStatusDots(
    leftInitial: String,
    rightInitial: String,
    leftShot: Boolean,
    rightShot: Boolean,
    leftChromaHex: String? = null,
    rightChromaHex: String? = null,
    accentColor: Color = MaterialTheme.colorScheme.primary,
) {
    TogetherStatusDots(
        leftInitial = leftInitial,
        rightInitial = rightInitial,
        leftProgress = if (leftChromaHex != null) TogetherParticipantProgress.REVEALED else if (leftShot) TogetherParticipantProgress.UPLOADED else TogetherParticipantProgress.AVAILABLE,
        rightProgress = if (rightChromaHex != null) TogetherParticipantProgress.REVEALED else if (rightShot) TogetherParticipantProgress.UPLOADED else TogetherParticipantProgress.AVAILABLE,
        leftChromaHex = leftChromaHex,
        rightChromaHex = rightChromaHex,
        accentColor = accentColor,
    )
}

@Composable
private fun StatusDotItem(
    initial: String,
    progress: TogetherParticipantProgress,
    chromaHex: String?,
    accent: Color,
) {
    val stateDesc = when (progress) {
        TogetherParticipantProgress.AVAILABLE, TogetherParticipantProgress.WITHDRAW_PENDING -> "尚未拍摄"
        TogetherParticipantProgress.CAPTURED, TogetherParticipantProgress.SYNCING -> "正在同步"
        TogetherParticipantProgress.UPLOADED, TogetherParticipantProgress.DEVELOPING -> "已拍摄"
        TogetherParticipantProgress.REVEALED -> "已共同显影"
        TogetherParticipantProgress.UNKNOWN -> "暂未同步"
        TogetherParticipantProgress.UNAVAILABLE, TogetherParticipantProgress.FAILED -> "不可用"
    }
    val parsed = if (progress == TogetherParticipantProgress.REVEALED) parseHexColor(chromaHex) else null
    val animatedChroma by animateColorAsState(
        targetValue = parsed ?: accent,
        animationSpec = tween(durationMillis = 350),
        label = "chromaTransition",
    )
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        modifier = Modifier.semantics(mergeDescendants = true) { contentDescription = "$initial $stateDesc" },
    ) {
        ParticipantGlyph(progress = progress, parsedChroma = parsed, animatedColor = animatedChroma, accent = accent)
        Text(
            text = initial,
            fontSize = 12.5.sp,
            fontFamily = FontFamily.Serif,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
private fun ParticipantGlyph(
    progress: TogetherParticipantProgress,
    parsedChroma: Color?,
    animatedColor: Color,
    accent: Color,
) {
    if (parsedChroma != null) {
        Box(
            modifier = Modifier
                .size(9.dp)
                .background(animatedColor)
                .border(0.5.dp, MaterialTheme.colorScheme.onSurface.copy(alpha = 0.14f)),
        )
    } else {
        when (progress) {
            TogetherParticipantProgress.SYNCING, TogetherParticipantProgress.CAPTURED -> {
                Canvas(modifier = Modifier.size(7.dp)) {
                    drawArc(
                        color = accent,
                        startAngle = 90f,
                        sweepAngle = 180f,
                        useCenter = true,
                    )
                    drawCircle(color = accent, style = Stroke(width = 0.9.dp.toPx()))
                }
            }
            TogetherParticipantProgress.UPLOADED,
            TogetherParticipantProgress.DEVELOPING,
            TogetherParticipantProgress.REVEALED -> {
                Box(modifier = Modifier.size(7.dp).clip(CircleShape).background(accent))
            }
            TogetherParticipantProgress.UNKNOWN -> {
                Canvas(modifier = Modifier.size(7.dp)) {
                    drawCircle(
                        color = accent.copy(alpha = 0.38f),
                        style = Stroke(
                            width = 0.9.dp.toPx(),
                            pathEffect = PathEffect.dashPathEffect(floatArrayOf(4f, 4f), 0f),
                        ),
                    )
                }
            }
            TogetherParticipantProgress.UNAVAILABLE, TogetherParticipantProgress.FAILED -> {
                Canvas(modifier = Modifier.size(7.dp)) {
                    drawCircle(color = accent.copy(alpha = 0.45f), style = Stroke(width = 0.9.dp.toPx()))
                    drawLine(
                        color = accent.copy(alpha = 0.55f),
                        start = Offset(2.dp.toPx(), size.height / 2f),
                        end = Offset(size.width - 2.dp.toPx(), size.height / 2f),
                        strokeWidth = 0.9.dp.toPx(),
                    )
                }
            }
            TogetherParticipantProgress.AVAILABLE, TogetherParticipantProgress.WITHDRAW_PENDING -> {
                Canvas(modifier = Modifier.size(7.dp)) {
                    drawCircle(color = accent.copy(alpha = 0.55f), style = Stroke(width = 0.9.dp.toPx()))
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TogetherDetailBottomSheet(
    promptTitle: String,
    captureFormatTitle: String,
    snapshot: TogetherProgressSnapshot,
    myRoleText: String? = null,
    partnerRoleText: String? = null,
    onDismiss: () -> Unit,
) {
    ModalBottomSheet(onDismissRequest = onDismiss) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 24.dp, vertical = 12.dp)
                .padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp),
        ) {
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(
                    text = "BETWEEN US",
                    fontSize = 10.sp,
                    letterSpacing = 1.6.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Text(
                    text = "彼此",
                    fontSize = 20.sp,
                    fontFamily = FontFamily.Serif,
                    color = MaterialTheme.colorScheme.onSurface,
                )
            }
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(
                    text = promptTitle,
                    fontSize = 18.sp,
                    fontFamily = FontFamily.Serif,
                    color = MaterialTheme.colorScheme.onSurface,
                )
                Text(
                    text = captureFormatTitle,
                    fontSize = 13.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                SheetParticipantRow(
                    name = snapshot.myName,
                    progress = snapshot.myProgress,
                    chromaHex = snapshot.myChromaHex,
                    shotAt = snapshot.myShotAt,
                    isRevealed = snapshot.isRevealed,
                    roleText = myRoleText,
                )
                SheetParticipantRow(
                    name = snapshot.partnerName,
                    progress = snapshot.partnerProgress,
                    chromaHex = snapshot.partnerChromaHex,
                    shotAt = snapshot.partnerShotAt,
                    isRevealed = snapshot.isRevealed,
                    roleText = partnerRoleText,
                )
            }
            val timeFmt = DateTimeFormatter.ofPattern("HH:mm").withZone(ZoneId.systemDefault())
            val footerLeft: String?
            val footerRight: String?
            if (snapshot.isRevealed && snapshot.myShotAt != null && snapshot.partnerShotAt != null) {
                val mins = abs(Duration.between(snapshot.myShotAt, snapshot.partnerShotAt).toMinutes())
                val h = mins / 60
                val m = mins % 60
                footerLeft = "相隔"
                footerRight = if (h > 0) "${h}h ${m}m" else "${m}m"
            } else if (snapshot.finalRevealAt != null) {
                footerLeft = "共同显影"
                footerRight = timeFmt.format(snapshot.finalRevealAt)
            } else {
                footerLeft = null
                footerRight = null
            }
            if (footerLeft != null && footerRight != null) {
                HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                Row(modifier = Modifier.fillMaxWidth()) {
                    Text(text = footerLeft, fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Spacer(modifier = Modifier.weight(1f))
                    Text(text = footerRight, fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurface)
                }
            }
        }
    }
}

@Composable
private fun SheetParticipantRow(
    name: String,
    progress: TogetherParticipantProgress,
    chromaHex: String?,
    shotAt: java.time.Instant?,
    isRevealed: Boolean,
    roleText: String?,
) {
    val accent = MaterialTheme.colorScheme.primary
    val parsed = if (progress == TogetherParticipantProgress.REVEALED) parseHexColor(chromaHex) else null
    val statusText = if (isRevealed && shotAt != null) {
        DateTimeFormatter.ofPattern("HH:mm").withZone(ZoneId.systemDefault()).format(shotAt)
    } else {
        when (progress) {
            TogetherParticipantProgress.AVAILABLE, TogetherParticipantProgress.WITHDRAW_PENDING -> "等待拍摄"
            TogetherParticipantProgress.CAPTURED, TogetherParticipantProgress.SYNCING -> "正在同步"
            TogetherParticipantProgress.UPLOADED,
            TogetherParticipantProgress.DEVELOPING,
            TogetherParticipantProgress.REVEALED -> "已拍摄"
            TogetherParticipantProgress.UNKNOWN -> "暂未同步"
            TogetherParticipantProgress.UNAVAILABLE, TogetherParticipantProgress.FAILED -> "不可用"
        }
    }
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        ParticipantGlyph(progress = progress, parsedChroma = parsed, animatedColor = parsed ?: accent, accent = accent)
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = name,
                fontSize = 14.sp,
                fontFamily = FontFamily.Serif,
                color = MaterialTheme.colorScheme.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (!roleText.isNullOrBlank()) {
                Text(
                    text = roleText,
                    fontSize = 11.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        Text(text = statusText, fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
fun TogetherChromaSplitTile(
    leftHex: String?,
    rightHex: String?,
    dayLabel: String? = null,
    modifier: Modifier = Modifier,
) {
    val fallback = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.12f)
    Box(modifier = modifier, contentAlignment = Alignment.Center) {
        Row(modifier = Modifier.fillMaxSize()) {
            Box(modifier = Modifier.weight(1f).fillMaxSize().background(parseHexColor(leftHex) ?: fallback))
            Box(modifier = Modifier.weight(1f).fillMaxSize().background(parseHexColor(rightHex) ?: fallback))
        }
        if (dayLabel != null) {
            Text(text = dayLabel, fontSize = 10.sp, fontFamily = FontFamily.Serif)
        }
    }
}

@Composable
fun TogetherMomentArchiveSection(
    captureFormatTitle: String,
    promptTitle: String,
    artworkDate: String,
    leftLabel: String,
    rightLabel: String,
    leftShotAtIso: String?,
    rightShotAtIso: String?,
    leftFilmStock: String,
    rightFilmStock: String,
    leftChromaHex: String?,
    rightChromaHex: String?,
) {
    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Text(
            text = "BETWEEN US · $captureFormatTitle",
            fontSize = 10.sp,
            letterSpacing = 2.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        Text(text = promptTitle, fontSize = 22.sp, fontFamily = FontFamily.Serif)
        Text(
            text = "$leftLabel & $rightLabel · $artworkDate",
            fontSize = 13.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        HorizontalDivider()
        ArchiveParticipantRow("01", leftLabel, leftShotAtIso, leftFilmStock, leftChromaHex)
        HorizontalDivider()
        ArchiveParticipantRow("02", rightLabel, rightShotAtIso, rightFilmStock, rightChromaHex)

        val intervalText = computeTimeBetween(leftShotAtIso, rightShotAtIso)
        if (intervalText != null) {
            HorizontalDivider()
            Text("TIME BETWEEN", fontSize = 10.sp, letterSpacing = 2.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Text(intervalText, fontSize = 15.sp, fontFamily = FontFamily.Serif)
        }
    }
}

@Composable
private fun ArchiveParticipantRow(
    index: String,
    label: String,
    timeIso: String?,
    film: String,
    chromaHex: String?,
) {
    Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.Top) {
        Text(index, fontSize = 12.sp, fontFamily = FontFamily.Serif, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Spacer(Modifier.width(14.dp))
        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(label, fontSize = 15.sp)
            if (timeIso != null) {
                Text(formatLocalHourMinute(timeIso), fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            if (film.isNotBlank()) {
                Text(film, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        val color = parseHexColor(chromaHex)
        if (color != null && chromaHex != null) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Box(Modifier.size(12.dp).background(color))
                Text(chromaHex, fontSize = 11.sp, fontFamily = FontFamily.Monospace, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}

fun computeTimeBetween(lhsIso: String?, rhsIso: String?): String? {
    if (lhsIso == null || rhsIso == null) return null
    val lhs = runCatching { Instant.parse(lhsIso) }.getOrNull() ?: return null
    val rhs = runCatching { Instant.parse(rhsIso) }.getOrNull() ?: return null
    val seconds = abs(Duration.between(lhs, rhs).seconds)
    return when {
        seconds < 60 -> "$seconds seconds apart"
        seconds < 3600 -> "${seconds / 60}m apart"
        else -> "${seconds / 3600}h ${(seconds % 3600) / 60}m apart"
    }
}

private fun formatLocalHourMinute(iso: String): String =
    runCatching {
        Instant.parse(iso).atZone(ZoneId.systemDefault()).format(DateTimeFormatter.ofPattern("HH:mm"))
    }.getOrDefault(iso)

private fun parseHexColor(hex: String?): Color? {
    if (hex.isNullOrBlank()) return null
    val cleaned = hex.trim().removePrefix("#")
    if (cleaned.length != 6) return null
    val value = cleaned.toLongOrNull(16) ?: return null
    return Color((0xFF000000L or value).toInt())
}

@Composable
fun GlobalPartnerBannerOverlay(
    event: PartnerEvent?,
    onDismiss: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = LuminousTheme.colors
    val haptics = LocalHapticFeedback.current
    var dragOffsetY by remember(event?.id) { mutableStateOf(0f) }

    LaunchedEffect(event?.id) {
        if (event != null) {
            haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
        }
    }

    Box(
        modifier = modifier
            .fillMaxWidth()
            .statusBarsPadding()
            .padding(top = 8.dp, start = 20.dp, end = 20.dp),
        contentAlignment = Alignment.TopCenter,
    ) {
        AnimatedVisibility(
            visible = event != null,
            enter = fadeIn(tween(240, easing = FastOutSlowInEasing)) +
                slideInVertically(tween(240, easing = FastOutSlowInEasing)) { -it / 2 },
            exit = fadeOut(tween(180)) +
                slideOutVertically(tween(180)) { -it / 2 },
        ) {
            val currentEvent = event ?: return@AnimatedVisibility
            Surface(
                shape = RoundedCornerShape(999.dp),
                color = colors.surface.copy(alpha = 0.96f),
                border = BorderStroke(0.7.dp, colors.divider),
                shadowElevation = 6.dp,
                modifier = Modifier
                    .offset { IntOffset(0, dragOffsetY.roundToInt()) }
                    .semantics { contentDescription = currentEvent.message }
                    .pointerInput(currentEvent.id) {
                        detectVerticalDragGestures(
                            onDragEnd = {
                                if (dragOffsetY < -36f) {
                                    dragOffsetY = 0f
                                    onDismiss()
                                } else {
                                    dragOffsetY = 0f
                                }
                            },
                            onDragCancel = { dragOffsetY = 0f },
                            onVerticalDrag = { _, dragAmount ->
                                val next = dragOffsetY + dragAmount
                                if (next <= 0f) {
                                    dragOffsetY = next
                                }
                            },
                        )
                    }
                    .clickable { onDismiss() },
            ) {
                Row(
                    modifier = Modifier.padding(horizontal = 14.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    InterlockingCirclesGlyph(width = 18.dp, strokeColor = colors.ink)
                    Text(
                        text = currentEvent.message,
                        style = LuminousTypography.caption,
                        color = colors.ink,
                        maxLines = 2,
                    )
                }
            }
        }
    }
}
