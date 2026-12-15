package app.luminous.designsystem

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.core.tween
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.luminous.core.chroma.ChromaAnalysisStatus
import app.luminous.core.chroma.ChromaSignature
import kotlinx.coroutines.delay

@Composable
fun ChromaMicroSwatch(
    signature: ChromaSignature?,
    modifier: Modifier = Modifier,
    size: Dp = 10.dp,
) {
    val colors = LuminousTheme.colors
    AnimatedVisibility(
        visible = signature != null && signature.analysisStatus == ChromaAnalysisStatus.COMPLETED,
        enter = fadeIn(animationSpec = tween(durationMillis = 180)),
        exit = fadeOut(animationSpec = tween(durationMillis = 180)),
        modifier = modifier,
    ) {
        if (signature != null) {
            Box(
                modifier = Modifier
                    .size(size)
                    .background(signature.composeColor)
                    .border(0.5.dp, colors.divider.copy(alpha = 0.65f))
                    .semantics { contentDescription = "代表色 ${signature.colorNameZh}" },
            )
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun ChromaArchiveCard(
    signature: ChromaSignature,
    modifier: Modifier = Modifier,
    swatchSize: Dp = 48.dp,
) {
    val colors = LuminousTheme.colors
    val clipboard = LocalClipboardManager.current
    val haptics = LocalHapticFeedback.current
    var copiedToast by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(copiedToast) {
        if (copiedToast != null) {
            delay(1800)
            copiedToast = null
        }
    }

    Column(
        modifier = modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .combinedClickable(
                    onClick = {},
                    onLongClick = {
                        clipboard.setText(AnnotatedString(signature.representativeHex))
                        haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                        copiedToast = "已复制 ${signature.representativeHex}"
                    },
                )
                .semantics(mergeDescendants = true) {
                    contentDescription = "${signature.colorNameZh}，${signature.colorNameEn}，颜色值 ${signature.representativeHex}，长按复制"
                },
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(15.dp),
        ) {
            Box(
                modifier = Modifier
                    .size(swatchSize)
                    .background(signature.composeColor)
                    .border(0.5.dp, colors.divider.copy(alpha = 0.6f)),
            )

            Column(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(3.dp),
            ) {
                Text(
                    text = signature.colorNameZh,
                    style = LuminousTypography.supporting.copy(fontSize = 16.sp),
                    color = colors.ink,
                )
                Text(
                    text = signature.colorNameEn,
                    style = LuminousTypography.caption.copy(
                        fontSize = 13.sp,
                        fontFamily = FontFamily.Serif,
                        fontStyle = FontStyle.Italic,
                    ),
                    color = colors.muted,
                )
            }

            Text(
                text = signature.representativeHex,
                style = LuminousTypography.mono.copy(fontSize = 11.5.sp),
                color = colors.muted,
            )
        }

        copiedToast?.let { toast ->
            Text(
                text = toast,
                style = LuminousTypography.caption,
                color = colors.forest,
            )
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun ChromaColorEchoSection(
    inspirationHexes: List<String>,
    inspirationTitle: String?,
    captureSignature: ChromaSignature,
    modifier: Modifier = Modifier,
) {
    val colors = LuminousTheme.colors
    val clipboard = LocalClipboardManager.current
    val haptics = LocalHapticFeedback.current
    var copiedToast by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(copiedToast) {
        if (copiedToast != null) {
            delay(1800)
            copiedToast = null
        }
    }

    fun copyHex(hex: String) {
        clipboard.setText(AnnotatedString(hex))
        haptics.performHapticFeedback(HapticFeedbackType.LongPress)
        copiedToast = "已复制 $hex"
    }

    Column(
        modifier = modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(20.dp),
        ) {
            Column(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Text(
                    text = "INSPIRATION",
                    style = LuminousTypography.eyebrow.copy(fontSize = 10.sp),
                    color = colors.muted,
                )
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    inspirationHexes.take(2).forEach { hex ->
                        val parsed = runCatching { Color(android.graphics.Color.parseColor(hex)) }.getOrDefault(colors.surface)
                        Box(
                            modifier = Modifier
                                .size(36.dp)
                                .background(parsed)
                                .border(0.5.dp, colors.divider.copy(alpha = 0.6f))
                                .combinedClickable(onClick = {}, onLongClick = { copyHex(hex) }),
                        )
                    }
                }
                if (!inspirationTitle.isNullOrBlank()) {
                    Text(text = inspirationTitle, style = LuminousTypography.supporting, color = colors.ink)
                }
                Text(
                    text = inspirationHexes.take(2).joinToString("  "),
                    style = LuminousTypography.mono.copy(fontSize = 11.sp),
                    color = colors.muted,
                )
            }

            Column(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Text(
                    text = "CAPTURE",
                    style = LuminousTypography.eyebrow.copy(fontSize = 10.sp),
                    color = colors.muted,
                )
                Box(
                    modifier = Modifier
                        .size(36.dp)
                        .background(captureSignature.composeColor)
                        .border(0.5.dp, colors.divider.copy(alpha = 0.6f))
                        .combinedClickable(
                            onClick = {},
                            onLongClick = { copyHex(captureSignature.representativeHex) },
                        ),
                )
                Text(
                    text = captureSignature.colorNameZh,
                    style = LuminousTypography.supporting,
                    color = colors.ink,
                )
                Text(
                    text = captureSignature.representativeHex,
                    style = LuminousTypography.mono.copy(fontSize = 11.sp),
                    color = colors.muted,
                )
            }
        }

        copiedToast?.let { toast ->
            Text(text = toast, style = LuminousTypography.caption, color = colors.forest)
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun ChromaDoubleExposureSection(
    first: ChromaSignature?,
    second: ChromaSignature?,
    final: ChromaSignature,
    modifier: Modifier = Modifier,
) {
    val colors = LuminousTheme.colors
    val clipboard = LocalClipboardManager.current
    val haptics = LocalHapticFeedback.current
    var copiedToast by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(copiedToast) {
        if (copiedToast != null) {
            delay(1800)
            copiedToast = null
        }
    }

    fun copyHex(hex: String) {
        clipboard.setText(AnnotatedString(hex))
        haptics.performHapticFeedback(HapticFeedbackType.LongPress)
        copiedToast = "已复制 $hex"
    }

    Column(
        modifier = modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row(
            horizontalArrangement = Arrangement.spacedBy(20.dp),
            verticalAlignment = Alignment.Bottom,
        ) {
            first?.let {
                Column(
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                    modifier = Modifier.combinedClickable(onClick = {}, onLongClick = { copyHex(it.representativeHex) }),
                ) {
                    Text("01", style = LuminousTypography.eyebrow.copy(fontSize = 10.sp), color = colors.muted)
                    Box(
                        modifier = Modifier
                            .size(30.dp)
                            .background(it.composeColor)
                            .border(0.5.dp, colors.divider.copy(alpha = 0.6f)),
                    )
                }
            }
            second?.let {
                Column(
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                    modifier = Modifier.combinedClickable(onClick = {}, onLongClick = { copyHex(it.representativeHex) }),
                ) {
                    Text("02", style = LuminousTypography.eyebrow.copy(fontSize = 10.sp), color = colors.muted)
                    Box(
                        modifier = Modifier
                            .size(30.dp)
                            .background(it.composeColor)
                            .border(0.5.dp, colors.divider.copy(alpha = 0.6f)),
                    )
                }
            }
            Column(
                verticalArrangement = Arrangement.spacedBy(6.dp),
                modifier = Modifier.combinedClickable(onClick = {}, onLongClick = { copyHex(final.representativeHex) }),
            ) {
                Text("FINAL", style = LuminousTypography.eyebrow.copy(fontSize = 10.sp), color = colors.muted)
                Box(
                    modifier = Modifier
                        .size(38.dp)
                        .background(final.composeColor)
                        .border(0.5.dp, colors.divider.copy(alpha = 0.6f)),
                )
            }
        }

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .combinedClickable(onClick = {}, onLongClick = { copyHex(final.representativeHex) }),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = "${final.colorNameZh} · ${final.colorNameEn}",
                style = LuminousTypography.supporting,
                color = colors.ink,
                modifier = Modifier.weight(1f),
            )
            Text(
                text = final.representativeHex,
                style = LuminousTypography.mono.copy(fontSize = 11.5.sp),
                color = colors.muted,
            )
        }

        copiedToast?.let { toast ->
            Text(text = toast, style = LuminousTypography.caption, color = colors.forest)
        }
    }
}
