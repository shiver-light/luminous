package app.luminous.features.momentarchive

import android.content.Intent
import app.luminous.core.seasonal.DevelopmentState
import app.luminous.core.seasonal.SeasonalDevelopmentMode
import app.luminous.core.seasonal.TemperatureResponseProfile
import app.luminous.core.seasonal.TemperatureSource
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
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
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
import app.luminous.core.acrosstime.AcrossTimeWorkState
import app.luminous.core.acrosstime.CaptureFormat
import app.luminous.designsystem.ChromaArchiveCard
import app.luminous.designsystem.ChromaColorEchoSection
import app.luminous.designsystem.ChromaDoubleExposureSection
import app.luminous.designsystem.LuminousDivider
import app.luminous.designsystem.LuminousIcons
import app.luminous.designsystem.LuminousLayoutVariant
import app.luminous.designsystem.LuminousSectionHeader
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTopBar
import app.luminous.designsystem.LuminousTypography
import app.luminous.features.home.ThemeRenderMode
import app.luminous.features.home.WalkingRouteArtwork
import app.luminous.models.LunarPhaseType
import app.luminous.models.ThemeType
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
    var fullscreenPage by remember { mutableStateOf<Int?>(null) }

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
                    state.promptTheme?.takeIf { ThemeType.fromRaw(it.type) == ThemeType.WALK }?.let { walkTheme ->
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            WalkingRouteArtwork(
                                visual = walkTheme.visual,
                                mode = ThemeRenderMode.DETAIL,
                                modifier = Modifier.size(width = 44.dp, height = 33.dp),
                            )
                            Text(
                                text = walkTheme.hint,
                                style = LuminousTypography.caption,
                                color = colors.muted,
                            )
                        }
                    }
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
                var sectionIndex = 1
                fun nextSectionNumber(): String = String.format("%02d", sectionIndex++)

                val orientation = moment.orientation?.takeIf { it.isValid }
                val hasDirection = orientation?.normalizedAzimuth != null
                val hasPerspective = orientation != null
                val hasLightHorizon = moment.lightPeriod != null || moment.ambientLight != null
                val lunar = moment.lunar

                state.togetherArchive?.let { archive ->
                    Spacer(modifier = Modifier.height(LuminousSpacing.large))
                    val togetherNo = nextSectionNumber()
                    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        LuminousSectionHeader(number = togetherNo, englishTitle = "BETWEEN US · 彼此")
                        archive.composedBitmap?.let { composed ->
                            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                Text(
                                    text = archive.composedHeaderLabel,
                                    style = LuminousTypography.eyebrow,
                                    color = colors.muted,
                                )
                                app.luminous.features.home.AdaptiveArtworkView(
                                    bitmap = composed.asImageBitmap(),
                                    contentDescription = archive.composedHeaderLabel,
                                    onClick = { fullscreenPage = 0 },
                                )
                            }
                        }
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            archive.role01Bitmap?.let { bmp1 ->
                                Column(
                                    modifier = Modifier.weight(1f),
                                    verticalArrangement = Arrangement.spacedBy(6.dp),
                                ) {
                                    Text(
                                        text = archive.role01Label,
                                        style = LuminousTypography.eyebrow,
                                        color = colors.muted,
                                    )
                                    app.luminous.features.home.AdaptiveArtworkView(
                                        bitmap = bmp1.asImageBitmap(),
                                        contentDescription = archive.role01Label,
                                        onClick = { fullscreenPage = if (archive.composedBitmap != null) 1 else 0 },
                                    )
                                }
                            }
                            archive.role02Bitmap?.let { bmp2 ->
                                Column(
                                    modifier = Modifier.weight(1f),
                                    verticalArrangement = Arrangement.spacedBy(6.dp),
                                ) {
                                    Text(
                                        text = archive.role02Label,
                                        style = LuminousTypography.eyebrow,
                                        color = colors.muted,
                                    )
                                    app.luminous.features.home.AdaptiveArtworkView(
                                        bitmap = bmp2.asImageBitmap(),
                                        contentDescription = archive.role02Label,
                                        onClick = {
                                            val idx = (if (archive.composedBitmap != null) 1 else 0) +
                                                (if (archive.role01Bitmap != null) 1 else 0)
                                            fullscreenPage = idx
                                        },
                                    )
                                }
                            }
                        }
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text(
                                text = archive.formatTitle,
                                style = LuminousTypography.supporting,
                                color = colors.ink,
                            )
                            archive.timeDeltaText?.let { delta ->
                                Text(
                                    text = "· $delta",
                                    style = LuminousTypography.supporting,
                                    color = colors.muted,
                                )
                            }
                        }
                    }
                }

                state.acrossTimeWork?.let { work ->
                    Spacer(modifier = Modifier.height(LuminousSpacing.large))
                    val acrossNo = nextSectionNumber()
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        LuminousSectionHeader(number = acrossNo, englishTitle = "ACROSS TIME · 跨日记录")
                        Text(
                            text = "${work.format.chineseName} · ${work.format.englishName}",
                            style = valueStyle,
                            color = colors.ink,
                        )
                        work.firstCapture?.let { first ->
                            val tempStr = first.developmentSnapshot?.temperatureCelsius?.let { " · ${it.toInt()}°C" } ?: ""
                            val p1 = work.pairedPromptSnapshot?.firstPrompt?.let { " · $it" } ?: ""
                            Text(
                                text = "01 · ${first.effectiveDayID}$p1$tempStr",
                                style = LuminousTypography.supporting,
                                color = colors.muted,
                            )
                        }
                        work.secondCapture?.let { second ->
                            val tempStr = second.developmentSnapshot?.temperatureCelsius?.let { " · ${it.toInt()}°C" } ?: ""
                            val p2 = work.pairedPromptSnapshot?.secondPrompt?.let { " · $it" } ?: ""
                            Text(
                                text = "02 · ${second.effectiveDayID}$p2$tempStr",
                                style = LuminousTypography.supporting,
                                color = colors.muted,
                            )
                        }
                    }
                    Spacer(modifier = Modifier.height(LuminousSpacing.large))
                    LuminousDivider(subtle = true)
                }

                Spacer(modifier = Modifier.height(LuminousSpacing.large))
                val timeNo = nextSectionNumber()
                val timeBlock: @Composable () -> Unit = {
                    Column {
                        LuminousSectionHeader(number = timeNo, englishTitle = "TIME")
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

                // Direction & Orientation
                if (hasDirection || hasPerspective) {
                    val dirNo = if (hasDirection) nextSectionNumber() else null
                    val perspNo = if (hasPerspective) nextSectionNumber() else null
                    Spacer(
                        modifier = Modifier.height(
                            if (variant == LuminousLayoutVariant.BENTO) LuminousSpacing.compact else LuminousSpacing.large,
                        ),
                    )
                    if (variant == LuminousLayoutVariant.BENTO) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.compact),
                        ) {
                            if (hasDirection && orientation != null && dirNo != null) {
                                Surface(
                                    color = colors.surface,
                                    shape = RoundedCornerShape(metrics.cornerMedium),
                                    modifier = Modifier.weight(1f),
                                ) {
                                    Column(modifier = Modifier.padding(LuminousSpacing.medium)) {
                                        LuminousSectionHeader(number = dirNo, englishTitle = "DIRECTION")
                                        DirectionCompassBlock(
                                            orientation = orientation,
                                            compact = hasPerspective,
                                        )
                                    }
                                }
                            }
                            if (hasPerspective && orientation != null && perspNo != null) {
                                Surface(
                                    color = colors.surface,
                                    shape = RoundedCornerShape(metrics.cornerMedium),
                                    modifier = Modifier.weight(1f),
                                ) {
                                    Column(modifier = Modifier.padding(LuminousSpacing.medium)) {
                                        LuminousSectionHeader(number = perspNo, englishTitle = "ORIENTATION")
                                        CameraPerspectiveBlock(
                                            orientation = orientation,
                                            compact = hasDirection,
                                        )
                                    }
                                }
                            }
                        }
                    } else {
                        if (hasDirection && orientation != null && dirNo != null) {
                            LuminousDivider(subtle = true)
                            Spacer(modifier = Modifier.height(LuminousSpacing.large))
                            LuminousSectionHeader(number = dirNo, englishTitle = "DIRECTION")
                            DirectionCompassBlock(orientation = orientation)
                            Spacer(modifier = Modifier.height(LuminousSpacing.large))
                        }
                        if (hasPerspective && orientation != null && perspNo != null) {
                            LuminousDivider(subtle = true)
                            Spacer(modifier = Modifier.height(LuminousSpacing.large))
                            LuminousSectionHeader(number = perspNo, englishTitle = "ORIENTATION")
                            CameraPerspectiveBlock(orientation = orientation)
                        }
                    }
                }

                // Light & Horizon
                if (hasLightHorizon) {
                    val lightNo = nextSectionNumber()
                    Spacer(
                        modifier = Modifier.height(
                            if (variant == LuminousLayoutVariant.BENTO) LuminousSpacing.compact else LuminousSpacing.large,
                        ),
                    )
                    if (variant == LuminousLayoutVariant.BENTO) {
                        Surface(
                            color = colors.surface,
                            shape = RoundedCornerShape(metrics.cornerMedium),
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Column(modifier = Modifier.padding(LuminousSpacing.medium)) {
                                LuminousSectionHeader(number = lightNo, englishTitle = "LIGHT & HORIZON")
                                LightAndHorizonBlock(moment = moment)
                            }
                        }
                    } else {
                        LuminousDivider(subtle = true)
                        Spacer(modifier = Modifier.height(LuminousSpacing.large))
                        LuminousSectionHeader(number = lightNo, englishTitle = "LIGHT & HORIZON")
                        LightAndHorizonBlock(moment = moment)
                    }
                }

                // Lunar
                lunar?.let { l ->
                    val lunarNo = nextSectionNumber()
                    Spacer(
                        modifier = Modifier.height(
                            if (variant == LuminousLayoutVariant.BENTO) LuminousSpacing.compact else LuminousSpacing.large,
                        ),
                    )
                    val lunarBlock: @Composable () -> Unit = {
                        Column {
                            LuminousSectionHeader(number = lunarNo, englishTitle = "LUNAR")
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
                    }
                    if (variant == LuminousLayoutVariant.BENTO) {
                        Surface(
                            color = colors.surface,
                            shape = RoundedCornerShape(metrics.cornerMedium),
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Box(modifier = Modifier.padding(LuminousSpacing.medium)) { lunarBlock() }
                        }
                    } else {
                        LuminousDivider(subtle = true)
                        Spacer(modifier = Modifier.height(LuminousSpacing.large))
                        lunarBlock()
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
                        val opticsNo = nextSectionNumber()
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
                                LuminousSectionHeader(number = opticsNo, englishTitle = "OPTICS")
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

                moment.developmentSnapshot?.takeIf {
                    TemperatureResponseProfile.isSupportedPolaroid(it.filmStockId)
                }?.let { dev ->
                    val devNo = nextSectionNumber()
                    val mode = SeasonalDevelopmentMode.fromId(dev.mode)
                    val devState = DevelopmentState.fromId(dev.developmentState)
                    val items = if (mode == SeasonalDevelopmentMode.STANDARD) {
                        listOf(
                            "显影方式" to "标准显影",
                            "显影状态" to devState.archiveTagEn,
                        )
                    } else {
                        listOfNotNull(
                            dev.temperatureCelsius?.let { t ->
                                val suffix = if (dev.temperatureSource == TemperatureSource.SIMULATED.id) " · 模拟" else ""
                                "显影温度" to String.format("%.1f°C%s", t, suffix)
                            },
                            "显影状态" to devState.titleEn,
                            "色彩倾向" to dev.resolvedRenderParameters.colorTendencyEn,
                        )
                    }
                    if (items.isNotEmpty()) {
                        Spacer(
                            modifier = Modifier.height(
                                if (variant == LuminousLayoutVariant.BENTO) LuminousSpacing.compact else LuminousSpacing.large,
                            ),
                        )
                        if (variant != LuminousLayoutVariant.BENTO) {
                            LuminousDivider(subtle = true)
                            Spacer(modifier = Modifier.height(LuminousSpacing.large))
                        }
                        val devBlock: @Composable () -> Unit = {
                            Column {
                                LuminousSectionHeader(number = devNo, englishTitle = "DEVELOPMENT")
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
                        }
                        if (variant == LuminousLayoutVariant.BENTO) {
                            Surface(
                                color = colors.surface,
                                shape = RoundedCornerShape(metrics.cornerMedium),
                                modifier = Modifier.fillMaxWidth(),
                            ) {
                                Box(modifier = Modifier.padding(LuminousSpacing.medium)) { devBlock() }
                            }
                        } else {
                            devBlock()
                        }
                    }
                }
                state.chromaSignature?.let { sig ->
                    val promptTheme = state.promptTheme
                    val colorList = promptTheme?.visual?.colors.orEmpty()
                    val resolvedType = app.luminous.models.ThemeType.fromRaw(promptTheme?.type)
                    val isColorPrompt = (resolvedType == app.luminous.models.ThemeType.COLOR ||
                        resolvedType == app.luminous.models.ThemeType.COLOR_PAIR) && colorList.isNotEmpty()
                    val chromaNo = nextSectionNumber()
                    val headerTitle = if (isColorPrompt) "COLOR ECHO" else "CHROMA"
                    Spacer(
                        modifier = Modifier.height(
                            if (variant == LuminousLayoutVariant.BENTO) LuminousSpacing.compact else LuminousSpacing.large,
                        ),
                    )
                    if (variant != LuminousLayoutVariant.BENTO) {
                        LuminousDivider(subtle = true)
                        Spacer(modifier = Modifier.height(LuminousSpacing.large))
                    }
                    val chromaBlock: @Composable () -> Unit = {
                        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                            LuminousSectionHeader(number = chromaNo, englishTitle = headerTitle)
                            val work = state.acrossTimeWork
                            when {
                                work != null && work.format == CaptureFormat.DOUBLE_EXPOSURE && work.state == AcrossTimeWorkState.COMPLETED -> {
                                    ChromaDoubleExposureSection(
                                        first = work.firstCapture?.chromaSignature,
                                        second = work.secondCapture?.chromaSignature,
                                        final = work.finalChromaSignature ?: sig,
                                    )
                                }
                                isColorPrompt -> {
                                    ChromaColorEchoSection(
                                        inspirationHexes = colorList,
                                        inspirationTitle = promptTheme?.title,
                                        captureSignature = sig,
                                    )
                                }
                                else -> {
                                    ChromaArchiveCard(signature = sig)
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
                            Box(modifier = Modifier.padding(LuminousSpacing.medium)) { chromaBlock() }
                        }
                    } else {
                        chromaBlock()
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

    val archiveImages = state.togetherArchive?.allBitmaps.orEmpty()
    val startPage = fullscreenPage
    if (startPage != null && archiveImages.isNotEmpty()) {
        val initialIdx = startPage.coerceIn(0, archiveImages.lastIndex)
        Dialog(
            onDismissRequest = { fullscreenPage = null },
            properties = DialogProperties(usePlatformDefaultWidth = false),
        ) {
            val pagerState = rememberPagerState(
                initialPage = initialIdx,
                pageCount = { archiveImages.size },
            )
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .background(Color.Black),
            ) {
                HorizontalPager(
                    state = pagerState,
                    modifier = Modifier.fillMaxSize(),
                ) { page ->
                    var scale by remember { mutableFloatStateOf(1f) }
                    Image(
                        bitmap = archiveImages[page].asImageBitmap(),
                        contentDescription = null,
                        contentScale = ContentScale.Fit,
                        modifier = Modifier
                            .fillMaxSize()
                            .pointerInput(page) {
                                detectTransformGestures { _, _, zoom, _ ->
                                    scale = (scale * zoom).coerceIn(1f, 4f)
                                }
                            }
                            .graphicsLayer(scaleX = scale, scaleY = scale),
                    )
                }
                IconButton(
                    onClick = { fullscreenPage = null },
                    modifier = Modifier
                        .align(Alignment.TopEnd)
                        .padding(16.dp),
                ) {
                    Icon(
                        imageVector = Icons.Rounded.Close,
                        contentDescription = "关闭",
                        tint = Color.White,
                    )
                }
            }
        }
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
