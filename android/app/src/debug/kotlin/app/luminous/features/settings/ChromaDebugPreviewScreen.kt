package app.luminous.features.settings

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.luminous.core.chroma.ChromaAnalyzer
import app.luminous.core.chroma.ChromaPalette
import app.luminous.designsystem.ChromaArchiveCard
import app.luminous.designsystem.ChromaMicroSwatch
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTypography

@Composable
fun ChromaDebugPreviewScreen() {
    val context = LocalContext.current
    val palette = remember { ChromaPalette.fromAssets(context) }
    val config = remember { ChromaPalette.loadConfig(context) }
    val colors = LuminousTheme.colors

    val scenes = remember { listOf("蓝天白云", "森林", "秋日落叶", "夜晚街道", "高亮雪景", "黑白灰阶", "大面积灰+少量红") }
    var selectedScene by remember { mutableStateOf(scenes[2]) }

    val result = remember(selectedScene) {
        val bmp = makeSampleBitmap(selectedScene)
        val analyzed = ChromaAnalyzer.analyze(bmp, palette, config, sourceImageID = "debug_$selectedScene")
        bmp.recycle()
        analyzed
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(LuminousSpacing.large),
        verticalArrangement = Arrangement.spacedBy(LuminousSpacing.medium),
    ) {
        Text("CHROMA DEBUG PREVIEW", style = LuminousTypography.eyebrow, color = colors.muted)
        Row(
            modifier = Modifier.horizontalScroll(rememberScrollState()),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            scenes.forEach { scene ->
                FilterChip(
                    selected = selectedScene == scene,
                    onClick = { selectedScene = scene },
                    label = { Text(scene) },
                )
            }
        }
        result?.let { res ->
            Text(
                text = String.format("Clusters: %d · Samples: %d · %.2f ms", res.initialClusterCount, res.sampleCount, res.durationMs),
                style = LuminousTypography.mono.copy(fontSize = 11.sp),
                color = colors.muted,
            )
            ChromaArchiveCard(signature = res.signature)
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("POLAROID 600", style = LuminousTypography.mono, color = colors.muted)
                ChromaMicroSwatch(signature = res.signature)
            }
            Text("INTERNAL CANDIDATES (DEBUG ONLY)", style = LuminousTypography.eyebrow, color = colors.muted)
            res.mergedCandidates.forEach { c ->
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Box(modifier = Modifier.size(22.dp).background(Color(c.red, c.green, c.blue), RoundedCornerShape(0.dp)))
                    Text(
                        text = String.format("%s · %.1f%% · A:%.2f C:%.2f S:%.2f L:%.2f -> %.3f", c.hex, c.pixelRatio * 100, c.areaScore, c.chromaScore, c.saliencyScore, c.lightnessScore, c.totalScore),
                        style = LuminousTypography.mono.copy(fontSize = 10.5.sp),
                        color = colors.muted,
                    )
                }
            }
        }
    }
}

private fun makeSampleBitmap(scene: String): Bitmap {
    val bmp = Bitmap.createBitmap(256, 256, Bitmap.Config.ARGB_8888)
    val canvas = Canvas(bmp)
    val paint = Paint()
    when (scene) {
        "蓝天白云" -> {
            canvas.drawRGB(87, 148, 204)
            paint.setARGB(220, 245, 245, 245)
            canvas.drawRect(40f, 150f, 200f, 195f, paint)
        }
        "森林" -> {
            canvas.drawRGB(56, 89, 61)
            paint.setARGB(255, 107, 140, 82)
            canvas.drawRect(30f, 30f, 140f, 140f, paint)
        }
        "秋日落叶" -> {
            canvas.drawRGB(184, 120, 69)
            paint.setARGB(255, 143, 79, 54)
            canvas.drawRect(40f, 140f, 210f, 220f, paint)
        }
        "夜晚街道" -> {
            canvas.drawRGB(20, 28, 46)
            paint.setARGB(255, 242, 199, 107)
            canvas.drawRect(115f, 100f, 135f, 120f, paint)
        }
        "高亮雪景" -> {
            canvas.drawRGB(245, 245, 242)
            paint.setARGB(255, 209, 219, 230)
            canvas.drawRect(0f, 180f, 256f, 256f, paint)
        }
        "黑白灰阶" -> {
            canvas.drawRGB(97, 97, 97)
            paint.setARGB(255, 184, 184, 184)
            canvas.drawRect(40f, 40f, 160f, 160f, paint)
        }
        else -> {
            canvas.drawRGB(138, 138, 138)
            paint.setARGB(255, 217, 46, 46)
            canvas.drawRect(110f, 110f, 134f, 134f, paint)
        }
    }
    return bmp
}
