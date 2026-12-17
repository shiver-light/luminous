package app.luminous.features.settings

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Shader
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.unit.dp
import app.luminous.core.imaging.FilmEngine
import app.luminous.core.imaging.FilmRenderQuality
import app.luminous.core.imaging.ImageAdjustments
import app.luminous.core.seasonal.ChemicalDefectType
import app.luminous.core.seasonal.SeasonalDevelopmentMode
import app.luminous.core.seasonal.TemperatureDevelopmentEngine
import app.luminous.core.seasonal.TemperatureSource
import app.luminous.core.storage.SharedAssetLoader
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTypography
import app.luminous.models.FilmProfile
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import java.io.File
import java.time.ZoneId

/**
 * Debug-only comparison gallery for Seasonal Development across temperatures and Polaroid stocks.
 */
class DebugSeasonalPreviewActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val profiles = SharedAssetLoader(this).loadSnapshot().filmPresets
            .filter { it.id != SharedAssetLoader.ORIGINAL_FILM_ID }

        setContent {
            LuminousTheme {
                DebugSeasonalPreviewScreen(
                    profiles = profiles,
                    cacheDir = cacheDir,
                )
            }
        }
    }
}

@Composable
private fun DebugSeasonalPreviewScreen(
    profiles: List<FilmProfile>,
    cacheDir: File,
) {
    val colors = LuminousTheme.colors
    var selectedProfile by remember { mutableStateOf(profiles.firstOrNull()) }
    var selectedTemp by remember { mutableDoubleStateOf(-5.0) }
    var includeDefects by remember { mutableStateOf(true) }
    var forcedDefect by remember { mutableStateOf<ChemicalDefectType?>(null) }
    var comparisonItems by remember { mutableStateOf<List<Pair<String, Bitmap>>>(emptyList()) }
    val fixedSeed = 19810600L

    val tempPresets = listOf(-15.0, -5.0, 0.0, 5.0, 10.0, 15.0, 18.0, 22.0, 25.0, 28.0, 32.0, 35.0, 40.0, 45.0)

    LaunchedEffect(selectedProfile, selectedTemp, includeDefects, forcedDefect) {
        val profile = selectedProfile ?: return@LaunchedEffect
        val sampleBytes = withContext(Dispatchers.Default) { createSampleTestImageBytes() }
        val groups = listOf(
            "FilmStock Only" to null,
            "Winter -5°C" to -5.0,
            "Spring 15°C" to 15.0,
            "Normal 22°C" to 22.0,
            "Summer 35°C" to 35.0,
            "Extreme Heat 42°C" to 42.0,
            "Selected ${selectedTemp.toInt()}°C" to selectedTemp,
        )
        val rendered = mutableListOf<Pair<String, Bitmap>>()
        for ((label, temp) in groups) {
            val seasonalParams = if (temp != null) {
                TemperatureDevelopmentEngine.resolve(
                    filmStockId = profile.id,
                    mode = SeasonalDevelopmentMode.SEASONAL,
                    temperatureCelsius = temp,
                    temperatureSource = TemperatureSource.SIMULATED,
                    capturedAtEpochMillis = 1765700000000L,
                    timezoneIdentifier = ZoneId.systemDefault().id,
                    developmentSeed = fixedSeed,
                    forcedDefectType = forcedDefect,
                    includeDefects = includeDefects,
                ).resolvedRenderParameters
            } else null

            val bmp = FilmEngine.renderBitmap(
                imageBytes = sampleBytes,
                profile = profile,
                seed = fixedSeed,
                adjustments = ImageAdjustments(),
                quality = FilmRenderQuality.Preview(maxDimension = 480, includePaper = true),
                seasonalParams = seasonalParams,
            )
            if (bmp != null) {
                rendered.add(label to bmp)
            }
        }
        comparisonItems = rendered
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(colors.paper)
            .verticalScroll(rememberScrollState())
            .padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text(text = "DEBUG / SEASONAL DEVELOPMENT", style = LuminousTypography.eyebrow, color = colors.muted)
        Text(text = "季节显影对比预览", style = LuminousTypography.pageTitle, color = colors.ink)

        Row(modifier = Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            profiles.forEach { p ->
                val active = p.id == selectedProfile?.id
                Surface(
                    color = if (active) colors.forest else colors.surface,
                    shape = RoundedCornerShape(8.dp),
                    modifier = Modifier.clickable { selectedProfile = p },
                ) {
                    Text(
                        text = p.name,
                        style = LuminousTypography.caption,
                        color = if (active) colors.onPrimary else colors.ink,
                        modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp),
                    )
                }
            }
        }

        Row(modifier = Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            tempPresets.forEach { t ->
                val active = t == selectedTemp
                Surface(
                    color = if (active) colors.forest else colors.surface,
                    shape = RoundedCornerShape(6.dp),
                    modifier = Modifier.clickable { selectedTemp = t },
                ) {
                    Text(
                        text = "${t.toInt()}°C",
                        style = LuminousTypography.caption,
                        color = if (active) colors.onPrimary else colors.ink,
                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp),
                    )
                }
            }
        }

        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween, modifier = Modifier.fillMaxWidth()) {
            Text(text = "启用化学缺陷", style = LuminousTypography.control, color = colors.ink)
            Switch(checked = includeDefects, onCheckedChange = { includeDefects = it })
        }

        comparisonItems.forEach { (label, bmp) ->
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(text = label, style = LuminousTypography.eyebrow, color = colors.muted)
                Image(
                    bitmap = bmp.asImageBitmap(),
                    contentDescription = label,
                    modifier = Modifier
                        .width(240.dp)
                        .height(290.dp),
                )
            }
        }
        Spacer(modifier = Modifier.height(24.dp))
    }
}

private fun createSampleTestImageBytes(): ByteArray {
    val w = 720
    val h = 720
    val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
    val canvas = Canvas(bmp)
    val skyPaint = Paint().apply {
        shader = LinearGradient(
            0f, 0f, 0f, h * 0.55f,
            Color.rgb(92, 146, 206),
            Color.rgb(218, 232, 242),
            Shader.TileMode.CLAMP,
        )
    }
    canvas.drawRect(0f, 0f, w.toFloat(), h * 0.55f, skyPaint)

    val foliagePaint = Paint().apply { color = Color.rgb(68, 114, 72) }
    canvas.drawRect(0f, h * 0.55f, w.toFloat(), h.toFloat(), foliagePaint)

    val skinPaint = Paint().apply { color = Color.rgb(228, 186, 158) }
    canvas.drawCircle(w * 0.35f, h * 0.48f, 90f, skinPaint)

    val whiteObjPaint = Paint().apply { color = Color.rgb(245, 244, 240) }
    canvas.drawRect(w * 0.58f, h * 0.38f, w * 0.84f, h * 0.68f, whiteObjPaint)

    val darkObjPaint = Paint().apply { color = Color.rgb(28, 30, 32) }
    canvas.drawRect(w * 0.14f, h * 0.66f, w * 0.42f, h * 0.88f, darkObjPaint)

    return ByteArrayOutputStream().use { out ->
        bmp.compress(Bitmap.CompressFormat.JPEG, 95, out)
        bmp.recycle()
        out.toByteArray()
    }
}
