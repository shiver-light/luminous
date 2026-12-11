package app.luminous.features.momentarchive

import android.content.Intent
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.luminous.designsystem.LuminousArchiveColors
import app.luminous.designsystem.LuminousDivider
import app.luminous.designsystem.LuminousIcons
import app.luminous.designsystem.LuminousLayoutVariant
import app.luminous.designsystem.LuminousSectionHeader
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTopBar
import app.luminous.designsystem.LuminousTypography
import app.luminous.models.LunarPhaseType
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

@Composable
fun MomentArchiveScreen(
    viewModel: MomentArchiveViewModel,
    onBack: () -> Unit,
) {
    val context = LocalContext.current
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val colors = LuminousTheme.colors

    LaunchedEffect(state.shareFile) {
        val file = state.shareFile ?: return@LaunchedEffect
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", file)
        val shareIntent = Intent(Intent.ACTION_SEND).apply {
            type = "image/jpeg"
            putExtra(Intent.EXTRA_STREAM, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        context.startActivity(Intent.createChooser(shareIntent, "分享瞬间档案"))
        viewModel.consumeShareFile()
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = LuminousSpacing.large, vertical = LuminousSpacing.medium),
    ) {
        LuminousTopBar(
            onBack = onBack,
            trailing = {
                Text(
                    text = state.artwork?.archiveNumber?.let { String.format("NO. %03d", it) } ?: "MOMENT ARCHIVE",
                    style = LuminousTypography.eyebrow,
                    color = LuminousArchiveColors.champagneGold,
                    modifier = Modifier.padding(end = LuminousSpacing.small),
                )
                IconButton(onClick = { viewModel.exportArchiveCard() }, enabled = state.artwork != null) {
                    Icon(
                        imageVector = LuminousIcons.Share,
                        contentDescription = "分享瞬间档案",
                        tint = colors.ink,
                        modifier = Modifier.size(LuminousIcons.iconSize),
                    )
                }
            },
        )

        Spacer(modifier = Modifier.height(LuminousSpacing.small))
        Text(text = "LUMINOUS / MOMENT ARCHIVE", style = LuminousTypography.eyebrow, color = colors.muted)
        Spacer(modifier = Modifier.height(LuminousSpacing.unit))
        Text(text = "瞬间档案", style = LuminousTypography.pageTitle, color = colors.ink)
        Spacer(modifier = Modifier.height(LuminousSpacing.large))

        if (state.isLoading) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(vertical = LuminousSpacing.extraLarge),
                contentAlignment = Alignment.Center,
            ) {
                CircularProgressIndicator(color = colors.forest)
            }
        } else {
            Row(
                horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.medium),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                state.thumbnailBitmap?.let { bmp ->
                    Image(
                        bitmap = bmp.asImageBitmap(),
                        contentDescription = state.promptTitle,
                        contentScale = ContentScale.Fit,
                        modifier = Modifier.size(88.dp),
                    )
                }
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(
                        text = state.dayKey.replace("-", "."),
                        style = LuminousTypography.mono,
                        color = colors.muted,
                    )
                    Text(
                        text = state.promptTitle,
                        style = LuminousTypography.section,
                        color = colors.ink,
                    )
                    state.filmName?.let {
                        Text(text = it, style = LuminousTypography.caption, color = colors.muted)
                    }
                }
            }

            Spacer(modifier = Modifier.height(LuminousSpacing.large))
            LuminousDivider(subtle = true)

            val moment = state.moment
            val variant = LuminousTheme.appearance.layoutVariant
            val metrics = LuminousTheme.metrics
            val valueStyle = if (variant == LuminousLayoutVariant.DARKROOM) {
                LuminousTypography.section
            } else {
                LuminousTypography.detailPrompt
            }
            if (moment != null) {
                val timeStr = Instant.ofEpochMilli(moment.captureTimestampEpochMillis)
                    .atZone(ZoneId.of(moment.timeZoneIdentifier))
                    .toLocalTime()
                    .format(DateTimeFormatter.ofPattern("HH:mm:ss"))

                Spacer(modifier = Modifier.height(LuminousSpacing.large))
                val timeBlock: @Composable () -> Unit = {
                    Column {
                        LuminousSectionHeader(number = "01", englishTitle = "TIME & LIGHT")
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.large),
                        ) {
                            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Text(
                                    text = timeStr,
                                    style = valueStyle,
                                    color = if (variant == LuminousLayoutVariant.DARKROOM) colors.forest else colors.ink,
                                )
                                Text(text = moment.timeZoneIdentifier, style = LuminousTypography.caption, color = colors.muted)
                            }
                            moment.lightPeriod?.let { period ->
                                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                    Text(text = period.chineseName, style = valueStyle, color = colors.ink)
                                    Text(text = "${period.englishName} · 按时间估算", style = LuminousTypography.caption, color = colors.muted)
                                }
                            }
                        }
                    }
                }
                if (variant == LuminousLayoutVariant.BENTO) {
                    Surface(
                        color = colors.surface,
                        shape = RoundedCornerShape(metrics.cornerMedium),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Box(modifier = Modifier.padding(LuminousSpacing.medium)) { timeBlock() }
                    }
                } else {
                    timeBlock()
                }

                val lunar = moment.lunar
                val orientation = moment.orientation
                if (variant == LuminousLayoutVariant.BENTO && (lunar != null || orientation != null)) {
                    Spacer(modifier = Modifier.height(LuminousSpacing.compact))
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.compact),
                    ) {
                        if (lunar != null) {
                            Surface(
                                color = colors.surface,
                                shape = RoundedCornerShape(metrics.cornerMedium),
                                modifier = Modifier.weight(1f),
                            ) {
                                Column(modifier = Modifier.padding(LuminousSpacing.medium)) {
                                    LuminousSectionHeader(number = "02", englishTitle = "LUNAR")
                                    Row(
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.small),
                                    ) {
                                        LunarVectorGlyph(phase = lunar.phase)
                                        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                            Text(text = lunar.phase.chineseName, style = LuminousTypography.detailPrompt, color = colors.ink)
                                            Text(
                                                text = "${lunar.illuminationPercent.toInt()}% · ${String.format("%.1f", lunar.lunarAgeDays)}天",
                                                style = LuminousTypography.caption,
                                                color = colors.muted,
                                            )
                                        }
                                    }
                                }
                            }
                        }
                        if (orientation != null) {
                            val dirTitle = listOfNotNull(
                                orientation.chineseDirection,
                                orientation.clockLabel,
                            ).joinToString(" · ").ifEmpty { orientation.perspectiveCategory.chineseTitle }
                            Surface(
                                color = colors.surface,
                                shape = RoundedCornerShape(metrics.cornerMedium),
                                modifier = Modifier.weight(1f),
                            ) {
                                Column(modifier = Modifier.padding(LuminousSpacing.medium)) {
                                    LuminousSectionHeader(number = "03", englishTitle = "DIRECTION")
                                    Row(
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.small),
                                    ) {
                                        CompassVectorGlyph(azimuthDegrees = orientation.normalizedAzimuth)
                                        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                            Text(text = dirTitle, style = LuminousTypography.detailPrompt, color = colors.ink)
                                            Text(
                                                text = orientation.perspectiveCategory.chineseTitle,
                                                style = LuminousTypography.caption,
                                                color = colors.muted,
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                } else {
                    lunar?.let { l ->
                        Spacer(modifier = Modifier.height(LuminousSpacing.large))
                        LuminousDivider(subtle = true)
                        Spacer(modifier = Modifier.height(LuminousSpacing.large))
                        LuminousSectionHeader(number = "02", englishTitle = "LUNAR")
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.medium),
                        ) {
                            LunarVectorGlyph(phase = l.phase)
                            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Text(text = l.phase.chineseName, style = valueStyle, color = colors.ink)
                                Text(
                                    text = "月面照明度 ${l.illuminationPercent.toInt()}% · 月龄 ${String.format("%.1f", l.lunarAgeDays)} 天",
                                    style = LuminousTypography.caption,
                                    color = colors.muted,
                                )
                            }
                        }
                    }

                    orientation?.let { o ->
                        Spacer(modifier = Modifier.height(LuminousSpacing.large))
                        LuminousDivider(subtle = true)
                        Spacer(modifier = Modifier.height(LuminousSpacing.large))
                        LuminousSectionHeader(number = "03", englishTitle = "DIRECTION")
                        val dirTitle = listOfNotNull(
                            o.chineseDirection,
                            o.clockLabel,
                        ).joinToString(" · ").ifEmpty { o.perspectiveCategory.chineseTitle }
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.medium),
                        ) {
                            CompassVectorGlyph(azimuthDegrees = o.normalizedAzimuth)
                            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Text(text = dirTitle, style = valueStyle, color = colors.ink)
                                Text(
                                    text = "${o.perspectiveCategory.chineseTitle} — ${o.perspectiveCategory.descriptionText}",
                                    style = LuminousTypography.caption,
                                    color = colors.muted,
                                )
                            }
                        }
                    }
                }

                moment.exif?.let { exif ->
                    val items = listOfNotNull(
                        exif.focalLengthMm?.let { "焦距" to it },
                        exif.aperture?.let { "光圈" to it },
                        exif.exposureTime?.let { "快门" to it },
                        exif.iso?.let { "ISO" to it.toString() },
                    )
                    if (items.isNotEmpty() || exif.deviceModel != null) {
                        Spacer(
                            modifier = Modifier.height(
                                if (variant == LuminousLayoutVariant.BENTO) LuminousSpacing.compact else LuminousSpacing.large,
                            ),
                        )
                        if (variant != LuminousLayoutVariant.BENTO) {
                            LuminousDivider(subtle = true)
                            Spacer(modifier = Modifier.height(LuminousSpacing.large))
                        }
                        val opticsBlock: @Composable () -> Unit = {
                            Column {
                                LuminousSectionHeader(number = "04", englishTitle = "OPTICS")
                                if (items.isNotEmpty()) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.medium),
                                    ) {
                                        items.forEach { (label, value) ->
                                            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                                Text(text = label, style = LuminousTypography.eyebrow, color = colors.muted)
                                                Text(
                                                    text = value,
                                                    style = if (variant == LuminousLayoutVariant.DARKROOM) LuminousTypography.detailPrompt else LuminousTypography.control,
                                                    color = if (variant == LuminousLayoutVariant.DARKROOM) colors.forest else colors.ink,
                                                )
                                            }
                                        }
                                    }
                                }
                                exif.deviceModel?.let { model ->
                                    Spacer(modifier = Modifier.height(LuminousSpacing.small))
                                    Text(text = model, style = LuminousTypography.caption, color = colors.muted)
                                }
                            }
                        }
                        if (variant == LuminousLayoutVariant.BENTO) {
                            Surface(
                                color = colors.surface,
                                shape = RoundedCornerShape(metrics.cornerMedium),
                                modifier = Modifier.fillMaxWidth(),
                            ) {
                                Box(modifier = Modifier.padding(LuminousSpacing.medium)) { opticsBlock() }
                            }
                        } else {
                            opticsBlock()
                        }
                    }
                }
            } else {
                Spacer(modifier = Modifier.height(LuminousSpacing.large))
                Text(text = "该作品暂无瞬间档案记录。", style = LuminousTypography.supporting, color = colors.muted)
            }
        }

        state.errorMessage?.let { msg ->
            Spacer(modifier = Modifier.height(LuminousSpacing.medium))
            Text(text = msg, style = LuminousTypography.supporting, color = colors.danger)
        }

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))
    }
}

@Composable
private fun LunarVectorGlyph(phase: LunarPhaseType) {
    val colors = LuminousTheme.colors
    Canvas(modifier = Modifier.size(32.dp)) {
        val r = size.minDimension * 0.42f
        val center = Offset(size.width / 2f, size.height / 2f)
        drawCircle(color = colors.divider, radius = r, center = center, style = Stroke(width = 2f))
        if (phase != LunarPhaseType.NEW_MOON) {
            val fillAlpha = when (phase) {
                LunarPhaseType.FULL_MOON -> 0.85f
                LunarPhaseType.WAXING_GIBBOUS, LunarPhaseType.WANING_GIBBOUS -> 0.6f
                LunarPhaseType.FIRST_QUARTER, LunarPhaseType.LAST_QUARTER -> 0.4f
                else -> 0.22f
            }
            drawCircle(color = colors.forest.copy(alpha = fillAlpha), radius = r * 0.78f, center = center)
        }
    }
}

@Composable
private fun CompassVectorGlyph(azimuthDegrees: Double?) {
    val colors = LuminousTheme.colors
    Canvas(modifier = Modifier.size(32.dp)) {
        val r = size.minDimension * 0.42f
        val center = Offset(size.width / 2f, size.height / 2f)
        drawCircle(color = colors.divider, radius = r, center = center, style = Stroke(width = 2f))
        val angleRad = ((azimuthDegrees ?: 0.0) - 90.0) * PI / 180.0
        val tip = Offset(
            center.x + (cos(angleRad) * r * 0.75f).toFloat(),
            center.y + (sin(angleRad) * r * 0.75f).toFloat(),
        )
        drawLine(color = LuminousArchiveColors.champagneGold, start = center, end = tip, strokeWidth = 2.5f, cap = StrokeCap.Round)
    }
}
