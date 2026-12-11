package app.luminous.features.journal

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.keyframes
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import app.luminous.designsystem.LuminousAppearance
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTypography
import kotlin.random.Random

/**
 * Debug-only interactive gallery for THE EXCEPTION Cinematic Interlude.
 * Uses production components without touching formal shuffle bags or business data.
 */
class TimeExceptionGalleryActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val initialQuoteIdx = intent.getIntExtra("quoteIndex", -1)
        val initialDismissIdx = intent.getIntExtra("dismissIndex", 0)
        val initialThemeId = intent.getStringExtra("appearanceId")
        setContent {
            TimeExceptionGalleryScreen(
                initialQuoteIndex = initialQuoteIdx,
                initialDismissIndex = initialDismissIdx,
                initialAppearance = LuminousAppearance.fromId(initialThemeId),
            )
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun TimeExceptionGalleryScreen(
    initialQuoteIndex: Int = -1,
    initialDismissIndex: Int = 0,
    initialAppearance: LuminousAppearance = LuminousAppearance.DARKROOM,
) {
    val context = LocalContext.current
    val view = LocalView.current
    val density = LocalDensity.current
    val soundPlayer = remember { TimeExceptionSoundPlayer(context) }
    DisposableEffect(Unit) { onDispose { soundPlayer.release() } }

    var appearance by remember { mutableStateOf(initialAppearance) }
    var activeQuoteIdx by remember {
        mutableIntStateOf(if (initialQuoteIndex in ExceptionQuote.ALL.indices) initialQuoteIndex else -1)
    }
    var dismissIdx by remember {
        mutableIntStateOf(initialDismissIndex.coerceIn(0, DismissPhrase.ALL.lastIndex))
    }
    var replayToken by remember { mutableIntStateOf(0) }
    var previewTapCount by remember { mutableIntStateOf(0) }
    var shakeTrigger by remember { mutableIntStateOf(0) }
    val shakePhase = remember { Animatable(0f) }

    val tapFeedback = TimeExceptionFeedback.forTap(previewTapCount)
    LaunchedEffect(shakeTrigger) {
        val fb = tapFeedback
        if (fb != null && fb.durationMs > 0) {
            val d = fb.durationMs
            shakePhase.snapTo(0f)
            shakePhase.animateTo(
                0f,
                keyframes {
                    durationMillis = d
                    0f at 0
                    -1f at (d / 6)
                    1f at (2 * d / 6)
                    -0.6f at (3 * d / 6)
                    0.3f at (4 * d / 6)
                    -0.1f at (5 * d / 6)
                    0f at d
                },
            )
        } else {
            shakePhase.snapTo(0f)
        }
    }

    LuminousTheme(appearance = appearance) {
        val colors = LuminousTheme.colors
        val palette = remember(appearance) { TimeExceptionPalette.forAppearance(appearance) }

        Column(
            modifier = Modifier
                .fillMaxSize()
                .background(colors.paper)
                .windowInsetsPadding(WindowInsets.safeDrawing)
                .padding(horizontal = 16.dp),
        ) {
            Spacer(modifier = Modifier.height(12.dp))
            Text(
                text = "THE EXCEPTION · DEBUG GALLERY",
                style = LuminousTypography.eyebrow,
                color = colors.muted,
            )
            Spacer(modifier = Modifier.height(8.dp))

            // Theme & Dismissal controls
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                LuminousAppearance.entries.forEach { item ->
                    val selected = item == appearance
                    Text(
                        text = item.englishName,
                        style = LuminousTypography.caption,
                        color = if (selected) colors.onPrimary else colors.ink,
                        modifier = Modifier
                            .clip(RoundedCornerShape(8.dp))
                            .background(if (selected) colors.forest else colors.surface)
                            .clickable { appearance = item }
                            .padding(horizontal = 10.dp, vertical = 6.dp),
                    )
                }
                Text(
                    text = "随机预览",
                    style = LuminousTypography.caption,
                    color = colors.onPrimary,
                    modifier = Modifier
                        .clip(RoundedCornerShape(8.dp))
                        .background(colors.forest)
                        .clickable {
                            activeQuoteIdx = Random.nextInt(ExceptionQuote.ALL.size)
                            dismissIdx = Random.nextInt(DismissPhrase.ALL.size)
                            replayToken += 1
                        }
                        .padding(horizontal = 10.dp, vertical = 6.dp),
                )
            }

            Spacer(modifier = Modifier.height(8.dp))

            // Tap 7..10 shake & sound preview
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Box(
                    modifier = Modifier
                        .graphicsLayer {
                            if (tapFeedback != null) {
                                rotationZ = tapFeedback.rotationDegrees * shakePhase.value
                                translationX = with(density) { tapFeedback.offsetDp.dp.toPx() } * shakePhase.value
                            }
                        }
                        .clip(RoundedCornerShape(8.dp))
                        .background(colors.surface)
                        .padding(horizontal = 10.dp, vertical = 6.dp),
                ) {
                    Text(text = "11", style = LuminousTypography.eyebrow, color = colors.ink)
                }
                listOf(7, 8, 9, 10).forEach { tap ->
                    Text(
                        text = "Tap $tap",
                        style = LuminousTypography.caption,
                        color = colors.ink,
                        modifier = Modifier
                            .clip(RoundedCornerShape(8.dp))
                            .background(colors.surface)
                            .clickable {
                                previewTapCount = tap
                                shakeTrigger += 1
                                TimeExceptionFeedback.forTap(tap)?.let { fb ->
                                    soundPlayer.play(fb.sound)
                                    TimeExceptionHaptics.play(view, fb.haptic)
                                }
                            }
                            .padding(horizontal = 8.dp, vertical = 6.dp),
                    )
                }
            }

            Spacer(modifier = Modifier.height(10.dp))

            LazyVerticalGrid(
                columns = GridCells.Fixed(2),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
                contentPadding = PaddingValues(bottom = 24.dp),
                modifier = Modifier.weight(1f),
            ) {
                itemsIndexed(ExceptionQuote.ALL) { index, quote ->
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(14.dp))
                            .background(palette.background)
                            .border(0.5.dp, colors.divider, RoundedCornerShape(14.dp))
                            .clickable {
                                activeQuoteIdx = index
                                replayToken += 1
                            }
                            .padding(14.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        Text(
                            text = "#${quote.id}",
                            fontFamily = FontFamily.Serif,
                            fontSize = 10.sp,
                            color = palette.secondary,
                        )
                        Text(
                            text = quote.preferredLineBreaks,
                            fontFamily = FontFamily.Serif,
                            fontSize = 14.sp,
                            lineHeight = 20.sp,
                            color = palette.monologue,
                            maxLines = 4,
                            overflow = TextOverflow.Ellipsis,
                        )
                        if (quote.isOriginal) {
                            TimeExceptionSignatureL(tint = palette.accent)
                        } else {
                            Text(
                                text = quote.attribution,
                                fontFamily = FontFamily.Serif,
                                fontSize = 10.sp,
                                color = palette.secondary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                }
                item(span = { GridItemSpan(2) }) {
                    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(
                            text = "DISMISS PHRASES (${DismissPhrase.ALL[dismissIdx].text})",
                            style = LuminousTypography.eyebrow,
                            color = colors.muted,
                        )
                        FlowRow(
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                            verticalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            DismissPhrase.ALL.forEachIndexed { idx, phrase ->
                                val selected = idx == dismissIdx
                                Text(
                                    text = phrase.text,
                                    style = LuminousTypography.caption,
                                    color = if (selected) colors.onPrimary else colors.ink,
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(8.dp))
                                        .background(if (selected) colors.forest else colors.surface)
                                        .clickable { dismissIdx = idx }
                                        .padding(horizontal = 10.dp, vertical = 6.dp),
                                )
                            }
                        }
                    }
                }
            }
        }

        if (activeQuoteIdx in ExceptionQuote.ALL.indices) {
            val presentation = ExceptionPresentation(
                presentationId = "gallery_${activeQuoteIdx}_${dismissIdx}_$replayToken",
                quote = ExceptionQuote.ALL[activeQuoteIdx],
                dismissal = DismissPhrase.ALL[dismissIdx],
            )
            Dialog(
                onDismissRequest = { activeQuoteIdx = -1 },
                properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
            ) {
                Box(modifier = Modifier.fillMaxSize()) {
                    TimeExceptionInterludeContent(
                        presentation = presentation,
                        appearance = appearance,
                        reduceMotion = false,
                        onReexpose = {},
                        onReselectTheme = {},
                        onDismiss = { activeQuoteIdx = -1 },
                        previewReplayToken = replayToken,
                    )
                    Row(
                        modifier = Modifier
                            .align(Alignment.BottomCenter)
                            .windowInsetsPadding(WindowInsets.safeDrawing)
                            .padding(bottom = 12.dp),
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        TextButton(onClick = {
                            activeQuoteIdx = (activeQuoteIdx - 1 + ExceptionQuote.ALL.size) % ExceptionQuote.ALL.size
                            replayToken += 1
                        }) { Text("上一条", color = palette.monologue) }
                        TextButton(onClick = { replayToken += 1 }) { Text("重播", color = palette.accent) }
                        TextButton(onClick = {
                            dismissIdx = (dismissIdx + 1) % DismissPhrase.ALL.size
                        }) { Text("换取消", color = palette.secondary) }
                        TextButton(onClick = {
                            activeQuoteIdx = (activeQuoteIdx + 1) % ExceptionQuote.ALL.size
                            replayToken += 1
                        }) { Text("下一条", color = palette.monologue) }
                    }
                }
            }
        }
    }
}

@Preview(showBackground = true)
@Composable
private fun TimeExceptionInterludeDarkroomPreview() {
    TimeExceptionInterludeContent(
        presentation = ExceptionPresentation(
            presentationId = "preview",
            quote = ExceptionQuote.ALL[4],
            dismissal = DismissPhrase.ALL[2],
        ),
        appearance = LuminousAppearance.DARKROOM,
        reduceMotion = true,
        onReexpose = {},
        onReselectTheme = {},
        onDismiss = {},
    )
}
