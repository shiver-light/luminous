package app.luminous.features.journal

import android.content.Context
import android.provider.Settings
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import app.luminous.designsystem.LuminousAppearance
import app.luminous.designsystem.LuminousTheme
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

data class TimeExceptionPalette(
    val background: Color,
    val monologue: Color,
    val secondary: Color,
    val accent: Color,
    val dimOpacity: Float,
) {
    companion object {
        fun forAppearance(appearance: LuminousAppearance): TimeExceptionPalette = when (appearance) {
            LuminousAppearance.EDITORIAL -> TimeExceptionPalette(
                background = Color(0xFFF8F7F2),
                monologue = Color(0xFF30372E),
                secondary = Color(0xFF74796C),
                accent = Color(0xFF9C896A),
                dimOpacity = 0.50f,
            )
            LuminousAppearance.BOTANICAL -> TimeExceptionPalette(
                background = Color(0xFFE5EBE0),
                monologue = Color(0xFF263B30),
                secondary = Color(0xFF657862),
                accent = Color(0xFF71856B),
                dimOpacity = 0.50f,
            )
            LuminousAppearance.DARKROOM -> TimeExceptionPalette(
                background = Color(0xFF20231E),
                monologue = Color(0xFFEEEDE5),
                secondary = Color(0xFFA3A596),
                accent = Color(0xFFB4AA8C),
                dimOpacity = 0.60f,
            )
        }
    }
}

fun isSystemReduceMotionEnabled(context: Context): Boolean {
    val scale = runCatching {
        Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f)
    }.getOrDefault(1f)
    return scale <= 0f
}

@Composable
fun TimeExceptionInterludeDialog(
    presentation: ExceptionPresentation,
    appearance: LuminousAppearance = LuminousTheme.appearance,
    onReexpose: () -> Unit,
    onReselectTheme: () -> Unit,
    onDismiss: () -> Unit,
) {
    val context = LocalContext.current
    val reduceMotion = remember(context) { isSystemReduceMotionEnabled(context) }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(
            usePlatformDefaultWidth = false,
            decorFitsSystemWindows = false,
            dismissOnBackPress = true,
            dismissOnClickOutside = true,
        ),
    ) {
        TimeExceptionInterludeContent(
            presentation = presentation,
            appearance = appearance,
            reduceMotion = reduceMotion,
            onReexpose = onReexpose,
            onReselectTheme = onReselectTheme,
            onDismiss = onDismiss,
        )
    }
}

@Composable
fun TimeExceptionInterludeContent(
    presentation: ExceptionPresentation,
    appearance: LuminousAppearance,
    reduceMotion: Boolean,
    onReexpose: () -> Unit,
    onReselectTheme: () -> Unit,
    onDismiss: () -> Unit,
    previewReplayToken: Int = 0,
) {
    val palette = remember(appearance) { TimeExceptionPalette.forAppearance(appearance) }
    val scope = rememberCoroutineScope()

    val modalAlpha = remember { Animatable(if (reduceMotion) 1f else 0f) }
    val modalScale = remember { Animatable(if (reduceMotion) 1f else 0.96f) }
    val hourglassRotation = remember { Animatable(if (reduceMotion) 180f else 0f) }
    val quoteAlpha = remember { Animatable(if (reduceMotion) 1f else 0f) }
    val attributionAlpha = remember { Animatable(if (reduceMotion) 1f else 0f) }
    val actionsAlpha = remember { Animatable(if (reduceMotion) 1f else 0f) }

    val rewindRotation = remember { Animatable(0f) }
    val starScale = remember { Animatable(1f) }
    val starRotation = remember { Animatable(0f) }
    var actionPending by remember(presentation.presentationId, previewReplayToken) { mutableStateOf(false) }

    LaunchedEffect(presentation.presentationId, previewReplayToken, reduceMotion) {
        if (reduceMotion) {
            modalAlpha.snapTo(1f)
            modalScale.snapTo(1f)
            hourglassRotation.snapTo(180f)
            quoteAlpha.snapTo(1f)
            attributionAlpha.snapTo(1f)
            actionsAlpha.snapTo(1f)
        } else {
            modalAlpha.snapTo(0f)
            modalScale.snapTo(0.96f)
            hourglassRotation.snapTo(0f)
            quoteAlpha.snapTo(0f)
            attributionAlpha.snapTo(0f)
            actionsAlpha.snapTo(0f)

            launch { modalAlpha.animateTo(1f, tween(240, easing = FastOutSlowInEasing)) }
            launch { modalScale.animateTo(1f, tween(240, easing = FastOutSlowInEasing)) }
            launch {
                delay(40)
                hourglassRotation.animateTo(180f, tween(320, easing = FastOutSlowInEasing))
            }
            launch {
                delay(100)
                quoteAlpha.animateTo(1f, tween(220, easing = FastOutSlowInEasing))
            }
            launch {
                delay(180)
                attributionAlpha.animateTo(1f, tween(220, easing = FastOutSlowInEasing))
            }
            launch {
                delay(220)
                actionsAlpha.animateTo(1f, tween(200, easing = FastOutSlowInEasing))
            }
        }
    }

    fun triggerDismissWithExit() {
        if (actionPending) return
        actionPending = true
        if (reduceMotion) {
            onDismiss()
            return
        }
        scope.launch {
            launch { modalAlpha.animateTo(0f, tween(180, easing = LinearEasing)) }
            launch { modalScale.animateTo(0.98f, tween(180, easing = LinearEasing)) }
            delay(185)
            onDismiss()
        }
    }

    fun triggerRewind() {
        if (actionPending) return
        actionPending = true
        if (reduceMotion) {
            onReexpose()
            return
        }
        scope.launch {
            rewindRotation.snapTo(0f)
            rewindRotation.animateTo(-360f, tween(320, easing = FastOutSlowInEasing))
            rewindRotation.snapTo(0f)
            actionPending = false
            onReexpose()
        }
    }

    fun triggerSerendipity() {
        if (actionPending) return
        actionPending = true
        if (reduceMotion) {
            onReselectTheme()
            return
        }
        scope.launch {
            starScale.snapTo(1f)
            starRotation.snapTo(0f)
            launch { starScale.animateTo(0.7f, tween(140, easing = FastOutSlowInEasing)) }
            starRotation.animateTo(45f, tween(140, easing = FastOutSlowInEasing))
            launch { starScale.animateTo(1.12f, tween(110, easing = FastOutSlowInEasing)) }
            starRotation.animateTo(0f, tween(110, easing = FastOutSlowInEasing))
            starScale.animateTo(1f, tween(70, easing = FastOutSlowInEasing))
            actionPending = false
            onReselectTheme()
        }
    }

    val quote = presentation.quote
    val quoteFontSize = when (quote.typographyStyle) {
        ExceptionTypeStyle.SHORT -> 22.sp
        ExceptionTypeStyle.MEDIUM -> 20.sp
        ExceptionTypeStyle.LONG -> 18.sp
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black.copy(alpha = palette.dimOpacity * modalAlpha.value))
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                onClick = { triggerDismissWithExit() },
            )
            .windowInsetsPadding(WindowInsets.safeDrawing)
            .padding(horizontal = 24.dp, vertical = 24.dp),
        contentAlignment = Alignment.Center,
    ) {
        Column(
            modifier = Modifier
                .widthIn(max = 340.dp)
                .fillMaxWidth()
                .graphicsLayer {
                    alpha = modalAlpha.value
                    scaleX = modalScale.value
                    scaleY = modalScale.value
                }
                .clip(RoundedCornerShape(20.dp))
                .background(palette.background)
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                    onClick = {},
                )
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 24.dp)
                .padding(top = 26.dp, bottom = 20.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text(
                text = "THE EXCEPTION",
                style = TextStyle(
                    fontFamily = FontFamily.Serif,
                    fontWeight = FontWeight.Medium,
                    fontSize = 11.sp,
                    letterSpacing = 2.5.sp,
                    color = palette.secondary,
                ),
                textAlign = TextAlign.Center,
            )

            Spacer(modifier = Modifier.height(13.dp))

            Box(
                modifier = Modifier
                    .size(26.dp)
                    .graphicsLayer { rotationZ = hourglassRotation.value },
                contentAlignment = Alignment.Center,
            ) {
                TimeExceptionHourglassIcon(tint = palette.accent)
            }

            Spacer(modifier = Modifier.height(36.dp))

            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 58.dp, max = 220.dp)
                    .verticalScroll(rememberScrollState())
                    .graphicsLayer { alpha = quoteAlpha.value },
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = quote.preferredLineBreaks,
                    style = TextStyle(
                        fontFamily = FontFamily.Serif,
                        fontWeight = FontWeight.Normal,
                        fontSize = quoteFontSize,
                        lineHeight = (quoteFontSize.value + 12f).sp,
                        color = palette.monologue,
                    ),
                    textAlign = TextAlign.Center,
                    modifier = Modifier
                        .fillMaxWidth()
                        .semantics { contentDescription = quote.text },
                )
            }

            Spacer(modifier = Modifier.height(20.dp))

            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .graphicsLayer { alpha = attributionAlpha.value },
                contentAlignment = Alignment.Center,
            ) {
                if (quote.isOriginal) {
                    TimeExceptionSignatureL(tint = palette.accent)
                } else if (!quote.authorAttribution.isNullOrBlank() && !quote.workAttribution.isNullOrBlank()) {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(3.dp),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Text(
                            text = quote.authorAttribution,
                            style = TextStyle(
                                fontFamily = FontFamily.Serif,
                                fontWeight = FontWeight.Normal,
                                fontSize = 12.sp,
                                lineHeight = 16.sp,
                                color = palette.secondary,
                            ),
                            textAlign = TextAlign.Center,
                        )
                        Text(
                            text = quote.workAttribution,
                            style = TextStyle(
                                fontFamily = FontFamily.Serif,
                                fontWeight = FontWeight.Normal,
                                fontStyle = FontStyle.Italic,
                                fontSize = 11.5.sp,
                                lineHeight = 16.sp,
                                color = palette.secondary.copy(alpha = 0.82f),
                            ),
                            textAlign = TextAlign.Center,
                        )
                    }
                } else {
                    Text(
                        text = quote.attribution,
                        style = TextStyle(
                            fontFamily = FontFamily.Serif,
                            fontWeight = FontWeight.Normal,
                            fontStyle = if (quote.language == ExceptionLanguage.ENGLISH || quote.language == ExceptionLanguage.FRENCH) {
                                FontStyle.Italic
                            } else {
                                FontStyle.Normal
                            },
                            fontSize = 12.sp,
                            lineHeight = 16.sp,
                            color = palette.secondary,
                        ),
                        textAlign = TextAlign.Center,
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
            }

            Spacer(modifier = Modifier.height(28.dp))

            Row(
                horizontalArrangement = Arrangement.spacedBy(24.dp),
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier.graphicsLayer { alpha = actionsAlpha.value },
            ) {
                Box(
                    modifier = Modifier
                        .size(48.dp)
                        .clickable(
                            interactionSource = remember { MutableInteractionSource() },
                            indication = null,
                            role = Role.Button,
                            onClick = { triggerRewind() },
                        )
                        .semantics {
                            contentDescription = "再来一次，进入今日照片与快门次数重置确认流程"
                        },
                    contentAlignment = Alignment.Center,
                ) {
                    Box(
                        modifier = Modifier.graphicsLayer {
                            rotationZ = rewindRotation.value
                        },
                    ) {
                        TimeExceptionRewindIcon(tint = palette.accent)
                    }
                }

                Box(
                    modifier = Modifier
                        .size(48.dp)
                        .clickable(
                            interactionSource = remember { MutableInteractionSource() },
                            indication = null,
                            role = Role.Button,
                            onClick = { triggerSerendipity() },
                        )
                        .semantics {
                            contentDescription = "换个灵感，重新选择今天的灵感主题"
                        },
                    contentAlignment = Alignment.Center,
                ) {
                    Box(
                        modifier = Modifier.graphicsLayer {
                            scaleX = starScale.value
                            scaleY = starScale.value
                            rotationZ = starRotation.value
                        },
                    ) {
                        TimeExceptionSerendipityStarIcon(tint = palette.accent)
                    }
                }
            }

            Spacer(modifier = Modifier.height(8.dp))

            Box(
                modifier = Modifier
                    .defaultMinSize(minWidth = 120.dp, minHeight = 48.dp)
                    .clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                        role = Role.Button,
                        onClick = { triggerDismissWithExit() },
                    )
                    .graphicsLayer { alpha = actionsAlpha.value }
                    .semantics {
                        contentDescription = presentation.dismissal.text
                    },
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = presentation.dismissal.text,
                    style = TextStyle(
                        fontFamily = FontFamily.Serif,
                        fontWeight = FontWeight.Normal,
                        fontStyle = FontStyle.Italic,
                        fontSize = 12.sp,
                        color = palette.secondary,
                    ),
                    textAlign = TextAlign.Center,
                )
            }
        }
    }
}

@Preview(showBackground = true)
@Composable
private fun TimeExceptionBirthdayQuotesPreview() {
    val sampleQuotes = listOf(
        ExceptionQuote(
            id = "BIRTHDAY_01",
            text = "这世界之所以会有无主的东西，\n就因为有人失去了记忆。",
            attribution = "王小波《万寿寺》",
            language = ExceptionLanguage.SIMPLIFIED_CHINESE,
            typographyStyle = ExceptionTypeStyle.SHORT,
            preferredLineBreaks = "这世界之所以会有无主的东西，\n就因为有人失去了记忆。",
        ),
        ExceptionQuote(
            id = "BIRTHDAY_06",
            text = "there's a bluebird in my heart\nthat wants to get out",
            attribution = "Charles Bukowski\nBluebird",
            language = ExceptionLanguage.ENGLISH,
            typographyStyle = ExceptionTypeStyle.SHORT,
            preferredLineBreaks = "there's a bluebird in my heart\nthat wants to get out",
            authorAttribution = "Charles Bukowski",
            workAttribution = "Bluebird",
        ),
    )
    Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
        sampleQuotes.forEach { q ->
            TimeExceptionInterludeDialog(
                presentation = ExceptionPresentation(
                    quote = q,
                    dismissal = DismissPhrase("01", "Nevermind."),
                ),
                onReexpose = {},
                onReselectTheme = {},
                onDismiss = {},
            )
        }
    }
}
