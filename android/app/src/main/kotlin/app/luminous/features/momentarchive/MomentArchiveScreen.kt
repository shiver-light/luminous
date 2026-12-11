package app.luminous.features.momentarchive

import android.content.Intent
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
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
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.outlined.Share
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.luminous.designsystem.LuminousArchiveColors
import app.luminous.designsystem.LuminousDivider
import app.luminous.designsystem.LuminousRadius
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTypography
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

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
            .padding(LuminousSpacing.large),
        verticalArrangement = Arrangement.spacedBy(LuminousSpacing.large),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(onClick = onBack) {
                Icon(
                    imageVector = Icons.AutoMirrored.Rounded.ArrowBack,
                    contentDescription = "返回",
                    tint = colors.ink,
                )
            }
            Text(
                text = state.artwork?.archiveNumber?.let { String.format("NO. %03d", it) } ?: "MOMENT ARCHIVE",
                style = LuminousTypography.eyebrow,
                color = LuminousArchiveColors.champagneGold,
            )
            IconButton(onClick = { viewModel.exportArchiveCard() }, enabled = state.artwork != null) {
                Icon(
                    imageVector = Icons.Outlined.Share,
                    contentDescription = "分享瞬间档案",
                    tint = colors.ink,
                )
            }
        }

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
                        contentScale = ContentScale.Crop,
                        modifier = Modifier
                            .size(84.dp)
                            .clip(RoundedCornerShape(LuminousRadius.small)),
                    )
                }
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(
                        text = state.dayKey.replace("-", "."),
                        style = LuminousTypography.eyebrow,
                        color = colors.muted,
                    )
                    Text(
                        text = state.promptTitle,
                        style = LuminousTypography.section,
                        color = colors.ink,
                    )
                    state.filmName?.let {
                        Text(text = it, style = LuminousTypography.supporting, color = colors.muted)
                    }
                }
            }

            LuminousDivider()

            val moment = state.moment
            if (moment != null) {
                val timeStr = Instant.ofEpochMilli(moment.captureTimestampEpochMillis)
                    .atZone(ZoneId.of(moment.timeZoneIdentifier))
                    .toLocalTime()
                    .format(DateTimeFormatter.ofPattern("HH:mm:ss"))
                ArchiveSection(
                    eyebrow = "TIME & ZONE / 时间",
                    title = timeStr,
                    detail = moment.timeZoneIdentifier,
                )

                moment.lightPeriod?.let { period ->
                    ArchiveSection(
                        eyebrow = "LIGHT / 光照时段",
                        title = period.chineseName,
                        detail = period.englishName,
                    )
                }

                moment.lunar?.let { lunar ->
                    ArchiveSection(
                        eyebrow = "LUNAR / 月相",
                        title = lunar.phase.chineseName,
                        detail = "月面照明度 ${lunar.illuminationPercent.toInt()}% · 月龄 ${String.format("%.1f", lunar.lunarAgeDays)} 天",
                    )
                }

                moment.orientation?.let { orientation ->
                    val dirTitle = listOfNotNull(
                        orientation.chineseDirection,
                        orientation.clockLabel,
                    ).joinToString(" · ").ifEmpty { orientation.perspectiveCategory.chineseTitle }
                    ArchiveSection(
                        eyebrow = "PERSPECTIVE / 姿态与方位",
                        title = dirTitle,
                        detail = "${orientation.perspectiveCategory.chineseTitle} — ${orientation.perspectiveCategory.descriptionText}",
                    )
                }

                moment.exif?.let { exif ->
                    val summary = listOfNotNull(
                        exif.focalLengthMm,
                        exif.aperture,
                        exif.exposureTime,
                        exif.iso?.let { "ISO $it" },
                    ).joinToString(" · ")
                    if (summary.isNotEmpty()) {
                        ArchiveSection(
                            eyebrow = "OPTICS / 光学参数",
                            title = summary,
                            detail = exif.deviceModel ?: "本机相机",
                        )
                    }
                }
            } else {
                Text(
                    text = "该作品暂无瞬间档案记录。",
                    style = LuminousTypography.supporting,
                    color = colors.muted,
                )
            }
        }

        state.errorMessage?.let { msg ->
            Text(text = msg, style = LuminousTypography.supporting, color = colors.danger)
        }
    }
}

@Composable
private fun ArchiveSection(
    eyebrow: String,
    title: String,
    detail: String,
) {
    val colors = LuminousTheme.colors
    Surface(
        shape = RoundedCornerShape(LuminousRadius.small),
        color = colors.moss,
        border = BorderStroke(1.dp, colors.divider),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(
            modifier = Modifier.padding(LuminousSpacing.medium),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Text(text = eyebrow, style = LuminousTypography.eyebrow, color = colors.muted)
            Text(text = title, style = LuminousTypography.detailPrompt, color = colors.ink)
            Text(text = detail, style = LuminousTypography.supporting, color = colors.muted)
        }
    }
}
