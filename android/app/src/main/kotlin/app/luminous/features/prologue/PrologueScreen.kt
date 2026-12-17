package app.luminous.features.prologue

import android.content.Context
import android.provider.Settings
import android.view.accessibility.AccessibilityManager
import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.luminous.designsystem.LuminousAppearance
import app.luminous.designsystem.LuminousTheme
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.abs

@Immutable
data class ProloguePalette(
    val background: Color,
    val primary: Color,
    val secondary: Color,
    val body: Color,
) {
    companion object {
        fun forAppearance(
            appearance: LuminousAppearance,
            systemDark: Boolean,
        ): ProloguePalette = when (appearance) {
            LuminousAppearance.EDITORIAL -> if (systemDark) {
                ProloguePalette(
                    background = Color(0xFF191B19),
                    primary = Color(0xFFE4DFD4),
                    secondary = Color(0xFF88867F),
                    body = Color(0xFFBEB9AE),
                )
            } else {
                ProloguePalette(
                    background = Color(0xFFF9F8F3),
                    primary = Color(0xFF1F1F1D),
                    secondary = Color(0xFF7A7973),
                    body = Color(0xFF3B3A35),
                )
            }
            LuminousAppearance.BOTANICAL -> ProloguePalette(
                background = Color(0xFFE9EDE5),
                primary = Color(0xFF232B24),
                secondary = Color(0xFF717C70),
                body = Color(0xFF3C463D),
            )
            LuminousAppearance.DARKROOM -> ProloguePalette(
                background = Color(0xFF191B19),
                primary = Color(0xFFE4DFD4),
                secondary = Color(0xFF88867F),
                body = Color(0xFFBEB9AE),
            )
        }
    }
}

@Composable
fun PrologueScreen(
    onDismissFinished: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val appearance = LuminousTheme.appearance
    val systemDark = isSystemInDarkTheme()
    val palette = remember(appearance, systemDark) {
        ProloguePalette.forAppearance(appearance, systemDark)
    }

    val reduceMotion = remember(context) {
        runCatching {
            Settings.Global.getFloat(
                context.contentResolver,
                Settings.Global.ANIMATOR_DURATION_SCALE,
                1f,
            ) == 0f
        }.getOrDefault(false)
    }

    val isTalkBackActive = remember(context) {
        runCatching {
            val am = context.getSystemService(Context.ACCESSIBILITY_SERVICE) as? AccessibilityManager
            am?.isEnabled == true && am.isTouchExplorationEnabled
        }.getOrDefault(false)
    }

    PrologueContent(
        palette = palette,
        reduceMotion = reduceMotion,
        pauseAutoDismissForAccessibility = isTalkBackActive,
        onDismissFinished = onDismissFinished,
        modifier = modifier,
    )
}

@Composable
internal fun PrologueContent(
    palette: ProloguePalette,
    reduceMotion: Boolean,
    pauseAutoDismissForAccessibility: Boolean,
    onDismissFinished: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val scope = rememberCoroutineScope()
    val density = LocalDensity.current
    val viewConfig = LocalViewConfiguration.current

    val brandAlpha = remember { Animatable(if (reduceMotion) 1f else 0f) }
    val bodyAlpha = remember { Animatable(if (reduceMotion) 1f else 0f) }
    val bodyOffsetDp = remember { Animatable(if (reduceMotion) 0f else 4f) }
    val containerAlpha = remember { Animatable(1f) }
    val containerOffsetYPx = remember { Animatable(0f) }

    var isPausedByLongPress by remember { mutableStateOf(false) }
    var isDismissing by remember { mutableStateOf(false) }
    var elapsedHoldMs by remember { mutableLongStateOf(0L) }

    fun dismiss(swipeUp: Boolean) {
        if (isDismissing) return
        isDismissing = true
        scope.launch {
            if (swipeUp && !reduceMotion) {
                launch {
                    containerOffsetYPx.animateTo(
                        targetValue = with(density) { -48.dp.toPx() },
                        animationSpec = tween(durationMillis = 240, easing = FastOutSlowInEasing),
                    )
                }
                containerAlpha.animateTo(
                    targetValue = 0f,
                    animationSpec = tween(durationMillis = 240, easing = FastOutSlowInEasing),
                )
            } else {
                containerAlpha.animateTo(
                    targetValue = 0f,
                    animationSpec = tween(durationMillis = 180, easing = LinearEasing),
                )
            }
            onDismissFinished()
        }
    }

    BackHandler(enabled = !isDismissing) {
        dismiss(swipeUp = false)
    }

    LaunchedEffect(reduceMotion) {
        if (!reduceMotion) {
            launch {
                brandAlpha.animateTo(
                    targetValue = 1f,
                    animationSpec = tween(durationMillis = 300, easing = FastOutSlowInEasing),
                )
            }
            launch {
                delay(100)
                launch {
                    bodyAlpha.animateTo(
                        targetValue = 1f,
                        animationSpec = tween(durationMillis = 350, easing = FastOutSlowInEasing),
                    )
                }
                bodyOffsetDp.animateTo(
                    targetValue = 0f,
                    animationSpec = tween(durationMillis = 350, easing = FastOutSlowInEasing),
                )
            }
        }
    }

    LaunchedEffect(pauseAutoDismissForAccessibility) {
        if (pauseAutoDismissForAccessibility) return@LaunchedEffect
        val autoFadeStartMs = 2650L
        val tickMs = 50L
        while (!isDismissing && elapsedHoldMs < autoFadeStartMs) {
            delay(tickMs)
            if (!isPausedByLongPress) {
                elapsedHoldMs += tickMs
            }
        }
        if (!isDismissing) {
            isDismissing = true
            containerAlpha.animateTo(
                targetValue = 0f,
                animationSpec = tween(durationMillis = 350, easing = LinearEasing),
            )
            onDismissFinished()
        }
    }

    val swipeThresholdPx = with(density) { 64.dp.toPx() }
    val touchSlopPx = viewConfig.touchSlop

    BoxWithConstraints(
        modifier = modifier
            .fillMaxSize()
            .background(palette.background)
            .graphicsLayer {
                alpha = containerAlpha.value
                translationY = containerOffsetYPx.value
            }
            .semantics {
                customActions = listOf(
                    CustomAccessibilityAction("关闭序言") {
                        dismiss(swipeUp = false)
                        true
                    },
                )
            }
            .pointerInput(Unit) {
                awaitEachGesture {
                    val down = awaitFirstDown(requireUnconsumed = false)
                    val downTime = System.currentTimeMillis()
                    var totalDragY = 0f
                    var totalDragX = 0f
                    var dragged = false
                    var longPressTriggered = false

                    val longPressJob = scope.launch {
                        delay(300)
                        if (!dragged && !isDismissing) {
                            longPressTriggered = true
                            isPausedByLongPress = true
                        }
                    }

                    try {
                        while (true) {
                            val event = awaitPointerEvent(PointerEventPass.Main)
                            val change = event.changes.firstOrNull { it.id == down.id } ?: break
                            if (!change.pressed) {
                                change.consume()
                                break
                            }
                            val delta = change.position - change.previousPosition
                            totalDragX += delta.x
                            totalDragY += delta.y
                            if (abs(totalDragX) > touchSlopPx || abs(totalDragY) > touchSlopPx) {
                                dragged = true
                                longPressJob.cancel()
                            }
                            change.consume()
                        }
                    } finally {
                        longPressJob.cancel()
                        isPausedByLongPress = false
                    }

                    val elapsedMs = System.currentTimeMillis() - downTime
                    val isSwipeUp = totalDragY < -swipeThresholdPx ||
                        (totalDragY < -swipeThresholdPx * 0.5f && elapsedMs < 250)

                    when {
                        isSwipeUp -> dismiss(swipeUp = true)
                        !dragged && !longPressTriggered -> dismiss(swipeUp = false)
                    }
                }
            }
            .systemBarsPadding(),
    ) {
        val brandTop = maxHeight * 0.14f
        val headlineTop = maxHeight * 0.30f
        val scrollState = rememberScrollState()

        Column(
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(scrollState)
                .padding(start = 38.dp, end = 34.dp, bottom = 48.dp),
        ) {
            Spacer(modifier = Modifier.height(brandTop))

            Text(
                text = PrologueCopy.BRAND,
                style = TextStyle(
                    fontFamily = FontFamily.Serif,
                    fontWeight = FontWeight.Normal,
                    fontSize = 11.5.sp,
                    letterSpacing = 4.sp,
                    color = palette.secondary,
                ),
                modifier = Modifier.graphicsLayer {
                    alpha = brandAlpha.value
                },
            )

            val headlineSpacer = (headlineTop - brandTop - 16.dp).coerceAtLeast(36.dp)
            Spacer(modifier = Modifier.height(headlineSpacer))

            Text(
                text = PrologueCopy.HEADLINE,
                style = TextStyle(
                    fontFamily = FontFamily.Serif,
                    fontWeight = FontWeight.Normal,
                    fontSize = 23.sp,
                    lineHeight = 35.sp,
                    color = palette.primary,
                ),
                modifier = Modifier
                    .fillMaxWidth()
                    .graphicsLayer {
                        alpha = brandAlpha.value
                    },
            )

            Spacer(modifier = Modifier.height(30.dp))

            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .graphicsLayer {
                        alpha = bodyAlpha.value
                        translationY = with(density) { bodyOffsetDp.value.dp.toPx() }
                    },
            ) {
                val bodyStyle = TextStyle(
                    fontFamily = FontFamily.Serif,
                    fontWeight = FontWeight.Normal,
                    fontSize = 16.sp,
                    lineHeight = 30.5.sp,
                    color = palette.body,
                )
                Text(
                    text = PrologueCopy.FIRST_PARAGRAPH,
                    style = bodyStyle,
                )
                Spacer(modifier = Modifier.height(26.dp))
                Text(
                    text = PrologueCopy.SECOND_PARAGRAPH,
                    style = bodyStyle,
                )
            }
        }
    }
}

@Preview(showBackground = true, widthDp = 390, heightDp = 844, name = "Prologue Editorial")
@Composable
private fun PrologueEditorialPreview() {
    LuminousTheme(appearance = LuminousAppearance.EDITORIAL, darkTheme = false) {
        PrologueContent(
            palette = ProloguePalette.forAppearance(LuminousAppearance.EDITORIAL, systemDark = false),
            reduceMotion = true,
            pauseAutoDismissForAccessibility = true,
            onDismissFinished = {},
        )
    }
}

@Preview(showBackground = true, widthDp = 390, heightDp = 844, name = "Prologue Botanical")
@Composable
private fun PrologueBotanicalPreview() {
    LuminousTheme(appearance = LuminousAppearance.BOTANICAL, darkTheme = false) {
        PrologueContent(
            palette = ProloguePalette.forAppearance(LuminousAppearance.BOTANICAL, systemDark = false),
            reduceMotion = true,
            pauseAutoDismissForAccessibility = true,
            onDismissFinished = {},
        )
    }
}

@Preview(showBackground = true, widthDp = 390, heightDp = 844, name = "Prologue Darkroom")
@Composable
private fun PrologueDarkroomPreview() {
    LuminousTheme(appearance = LuminousAppearance.DARKROOM, darkTheme = true) {
        PrologueContent(
            palette = ProloguePalette.forAppearance(LuminousAppearance.DARKROOM, systemDark = true),
            reduceMotion = true,
            pauseAutoDismissForAccessibility = true,
            onDismissFinished = {},
        )
    }
}
