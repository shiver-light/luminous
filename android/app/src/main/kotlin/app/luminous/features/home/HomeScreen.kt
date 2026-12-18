package app.luminous.features.home

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import androidx.compose.foundation.Image
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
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
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.luminous.core.acrosstime.AcrossTimeWorkState
import app.luminous.core.acrosstime.CaptureFormat
import app.luminous.core.acrosstime.PairedPrompt
import app.luminous.core.chroma.ChromaSignature
import app.luminous.core.shutter.ShutterState
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.graphics.Color
import app.luminous.core.together.CaptureSchedule
import app.luminous.core.together.TogetherCaptureMode
import app.luminous.core.together.TogetherCoordinator
import app.luminous.features.together.TogetherStatusDots
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import app.luminous.designsystem.ChromaMicroSwatch
import app.luminous.designsystem.LuminousButton
import app.luminous.designsystem.LuminousConfirmationDialog
import app.luminous.designsystem.LuminousDivider
import app.luminous.designsystem.LuminousEmptyState
import app.luminous.designsystem.LuminousIcons
import app.luminous.designsystem.LuminousLayoutVariant
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTextButton
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTypography
import app.luminous.models.DailyPromptRecord
import app.luminous.models.InspirationMode
import app.luminous.models.PhotoPrompt
import app.luminous.models.ThemeType
import java.time.LocalDate
import java.time.format.TextStyle
import java.util.Locale

@Composable
fun HomeScreen(
    viewModel: HomeViewModel,
    togetherCoordinator: TogetherCoordinator? = null,
    onOpenCamera: () -> Unit,
    onOpenPhotoDetail: (String, String) -> Unit,
    onOpenSettings: () -> Unit,
    onOpenBetweenUs: () -> Unit = {},
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val togetherState = togetherCoordinator?.uiState?.collectAsStateWithLifecycle()?.value
    val colors = LuminousTheme.colors
    val metrics = LuminousTheme.metrics
    val variant = LuminousTheme.appearance.layoutVariant
    var candidateToConfirm by remember { mutableStateOf<PhotoPrompt?>(null) }
    var pairedCandidateToConfirm by remember { mutableStateOf<PairedPrompt?>(null) }
    var showFormatSheet by remember { mutableStateOf(false) }
    var showFinalizeUnfinishedConfirm by remember { mutableStateOf(false) }
    val dialogScope = rememberCoroutineScope()
    val homeContext = androidx.compose.ui.platform.LocalContext.current
    val usageRevision by app.luminous.features.journal.TimeExceptionUsageStore.revisionFlow.collectAsStateWithLifecycle()
    var timeMarksCount by remember { mutableIntStateOf(0) }

    LaunchedEffect(state.dayKey, togetherState?.currentUserId, usageRevision) {
        if (!app.luminous.features.journal.TimeExceptionPolicy.shouldShowTimeMarks || state.dayKey.isBlank()) {
            timeMarksCount = 0
        } else {
            timeMarksCount = withContext(Dispatchers.IO) {
                val store = app.luminous.features.journal.TimeExceptionUsageStore.create(homeContext)
                store.usedCount(state.dayKey, store.resolvedUserId(togetherState?.currentUserId))
            }
        }
    }

    LaunchedEffect(Unit) {
        viewModel.refresh()
    }

    LaunchedEffect(
        togetherState?.composedManifest?.composedOriginalName,
        togetherState?.togetherSession?.revision,
    ) {
        viewModel.refresh()
    }

    LaunchedEffect(
        togetherState?.isPaired,
        togetherState?.togetherSession?.sessionId,
        togetherState?.togetherSession?.status,
    ) {
        if (togetherState?.isPaired == true) {
            if (togetherState.togetherSession == null) {
                togetherCoordinator?.loadOrCreateDayContext()
            } else {
                togetherCoordinator?.refreshTogetherProgress()
            }
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = LuminousSpacing.large, vertical = LuminousSpacing.medium)
            .padding(bottom = LuminousSpacing.floatingBarClearance),
    ) {
        // Editorial top header
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = "Luminous.",
                style = LuminousTypography.brand,
                color = colors.ink,
            )
            IconButton(onClick = onOpenSettings) {
                Icon(
                    imageVector = LuminousIcons.Settings,
                    contentDescription = "设置",
                    tint = colors.ink,
                    modifier = Modifier.size(LuminousIcons.iconSize),
                )
            }
        }

        Spacer(modifier = Modifier.height(LuminousSpacing.compact))

        // Date & shutter status header
        val shutterStatusText = when (state.shutter?.state) {
            null -> "TODAY'S SHUTTER · 可用"
            ShutterState.PENDING_REVEAL -> "DEVELOPING · 待显影"
            ShutterState.REVEALED -> "TODAY'S FRAME · 已收藏"
            ShutterState.FAILED_CONSUMED, ShutterState.DELETED -> "SHUTTER · 已消耗"
            else -> "PROCESSING"
        }
        if (variant == LuminousLayoutVariant.BENTO) {
            val parsedDate = remember(state.dayKey) {
                runCatching { LocalDate.parse(state.dayKey) }.getOrNull()
            }
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.Bottom,
            ) {
                Row(
                    horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.compact),
                    verticalAlignment = Alignment.Bottom,
                ) {
                    Text(
                        text = parsedDate?.dayOfMonth?.toString()?.padStart(2, '0') ?: "--",
                        style = LuminousTypography.brand.copy(fontSize = LuminousTypography.brand.fontSize * 1.15f),
                        color = colors.ink,
                    )
                    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(
                            text = parsedDate?.let { "${it.year}.${it.monthValue.toString().padStart(2, '0')}" }
                                ?: state.dayKey,
                            style = LuminousTypography.eyebrow,
                            color = colors.muted,
                        )
                        Text(
                            text = parsedDate?.dayOfWeek?.getDisplayName(TextStyle.FULL, Locale.ENGLISH)
                                ?.uppercase(Locale.US) ?: "",
                            style = LuminousTypography.eyebrow,
                            color = colors.tertiary,
                        )
                    }
                }
                if (state.shutter?.state != ShutterState.REVEALED) {
                    Text(
                        text = shutterStatusText,
                        style = LuminousTypography.eyebrow,
                        color = colors.muted,
                    )
                }
            }
        } else {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (state.dayKey.isNotEmpty()) {
                    Text(
                        text = state.dayKey.replace("-", "."),
                        style = LuminousTypography.eyebrow,
                        color = colors.muted,
                    )
                }
                Text(
                    text = shutterStatusText,
                    style = LuminousTypography.eyebrow,
                    color = if (variant == LuminousLayoutVariant.DARKROOM) colors.forest else colors.muted,
                )
            }
        }

        Spacer(modifier = Modifier.height(metrics.sectionGap))

        if (!state.isLoading &&
            state.shutter?.state != ShutterState.REVEALED &&
            state.shutter?.state != ShutterState.PENDING_REVEAL &&
            timeMarksCount > 0
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(bottom = 6.dp),
                horizontalArrangement = Arrangement.End,
            ) {
                app.luminous.designsystem.TimeMarks(count = timeMarksCount)
            }
        }

        when {
            state.isLoading -> {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .weight(1f),
                    contentAlignment = Alignment.Center,
                ) {
                    CircularProgressIndicator(color = colors.forest)
                }
            }
            state.shutter?.state == ShutterState.PENDING_REVEAL -> {
                PendingRevealStage(
                    revealTimeLabel = state.revealTimeLabel,
                    timeMarksCount = timeMarksCount,
                )
                TogetherPostCaptureSection(togetherState = togetherState)
            }
            state.shutter?.state == ShutterState.REVEALED -> {
                val snapshotTitle = remember(state.artwork?.captureContextJson) {
                    state.artwork?.captureContextJson?.let { raw ->
                        runCatching {
                            kotlinx.serialization.json.Json { ignoreUnknownKeys = true }
                                .decodeFromString<app.luminous.core.together.CaptureContextSnapshot>(raw)
                                .promptTitle
                        }.getOrNull()
                    }?.takeIf { it.isNotBlank() }
                }
                val ts = togetherState?.togetherSession
                val resolvedMode = ts?.let { app.luminous.core.together.TogetherCaptureMode.resolve(it.confirmedCaptureFormat, it.captureFormat) }
                val isSamePromptTogether = togetherState?.isPaired == true &&
                    ts != null &&
                    resolvedMode == TogetherCaptureMode.SAME_PROMPT
                val myUserId = togetherState?.currentUserId
                val partnerHasShot = ts != null && myUserId != null &&
                    (if (ts.userAId == myUserId) ts.userBShotAt != null else ts.userAShotAt != null)
                val progressSnapshot = if (isSamePromptTogether && ts != null) {
                    app.luminous.core.together.TogetherProgressResolver.resolve(
                        session = ts,
                        myUserId = myUserId,
                        myName = togetherState.displayName,
                        partnerName = togetherState.partnerDisplayInitial,
                        localShutterConsumed = state.shutter != null,
                        shutterRecord = togetherState.shutterSyncRecord,
                        pendingOps = togetherState.pendingOps,
                        syncTasks = togetherState.syncTasks,
                        sessionPhotos = togetherState.sessionPhotos,
                        partnerPhotoAvailable = togetherState.partnerPhotoBytes != null,
                        myChromaHex = state.chromaSignature?.representativeHex,
                        partnerChromaHex = null,
                        isStale = togetherState.lastSyncFailed,
                    )
                } else {
                    null
                }
                val partnerAllowed = ts != null && myUserId != null &&
                    togetherState.sessionPhotos.firstOrNull { it.uploaderUserId != myUserId }?.downloadAllowed == true
                val isPartnerRevealed = progressSnapshot?.isRevealed == true && partnerAllowed
                val partnerBitmap = remember(
                    togetherState?.partnerDisplayBitmap,
                    togetherState?.partnerPhotoBytes,
                    isSamePromptTogether,
                    isPartnerRevealed,
                ) {
                    if (!isSamePromptTogether || !isPartnerRevealed) null
                    else togetherState?.partnerDisplayBitmap
                        ?: togetherState?.partnerPhotoBytes?.let { bytes ->
                            BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
                        }
                }
                RevealedStage(
                    dailyPrompt = state.dailyPrompt,
                    revealedBitmap = state.revealedBitmap,
                    filmName = state.catalogSnapshot?.filmPresets?.firstOrNull { it.id == state.artwork?.filmPresetId }?.name,
                    chromaSignature = state.chromaSignature,
                    titleOverride = snapshotTitle,
                    timeMarksCount = timeMarksCount,
                    dayKey = state.dayKey,
                    sessionId = ts?.sessionId,
                    isSamePromptTogether = isSamePromptTogether,
                    partnerBitmap = partnerBitmap,
                    partnerHasShot = partnerHasShot,
                    isPartnerRevealed = isPartnerRevealed,
                    onOpenDetail = { target -> onOpenPhotoDetail(state.dayKey, target) },
                )
                TogetherPostCaptureSection(
                    togetherState = togetherState,
                    hidePartnerPhoto = isSamePromptTogether,
                )
            }
            state.shutter?.state == ShutterState.FAILED_CONSUMED ||
                state.shutter?.state == ShutterState.DELETED -> {
                LuminousEmptyState(
                    eyebrow = "TODAY'S SHUTTER / 今日快门",
                    title = if (state.shutter?.state == ShutterState.DELETED) "今日作品已删除" else "今日快门已使用",
                    subtitle = "每个自然日仅提供一次快门机会，删除或失败不会恢复今日资格。明天再见。",
                )
            }
            else -> {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(bottom = LuminousSpacing.small),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    val isTogetherActive = togetherState?.isPaired == true && togetherState.isTogetherScope
                    val effectiveTogetherMode = togetherState?.effectiveCaptureFormat ?: TogetherCaptureMode.SAME_PROMPT
                    val isLockedTogether = isTogetherActive && togetherState?.isCaptureFormatLocked == true
                    Text(
                        text = when {
                            isTogetherActive -> "BETWEEN US · ${effectiveTogetherMode.englishTitle}"
                            state.captureFormat.isAcrossTime -> "${state.captureFormat.englishName} · 跨日灵光"
                            else -> "TODAY'S INSPIRATION / 今日灵光"
                        },
                        style = LuminousTypography.eyebrow,
                        color = colors.muted,
                    )
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(5.dp),
                        modifier = Modifier
                            .clip(RoundedCornerShape(999.dp))
                            .background(colors.surface.copy(alpha = 0.7f))
                            .clickable {
                                if (isLockedTogether) {
                                    togetherCoordinator?.selectMode(effectiveTogetherMode)
                                } else {
                                    showFormatSheet = true
                                }
                            }
                            .padding(horizontal = 10.dp, vertical = 5.dp),
                    ) {
                        CaptureFormatIcon(
                            format = if (isTogetherActive) {
                                when (effectiveTogetherMode) {
                                    TogetherCaptureMode.TWO_HALVES -> CaptureFormat.HALF_FRAME
                                    TogetherCaptureMode.DOUBLE_EXPOSURE -> CaptureFormat.DOUBLE_EXPOSURE
                                    TogetherCaptureMode.SAME_PROMPT -> CaptureFormat.SINGLE
                                }
                            } else {
                                state.captureFormat
                            },
                            color = if (isTogetherActive || state.captureFormat.isAcrossTime) colors.forest else colors.muted,
                            size = 13.dp,
                        )
                        Text(
                            text = if (isTogetherActive) {
                                if (effectiveTogetherMode == TogetherCaptureMode.SAME_PROMPT) "单幅" else effectiveTogetherMode.title
                            } else {
                                state.captureFormat.chineseName
                            },
                            style = LuminousTypography.eyebrow,
                            color = if (isTogetherActive || state.captureFormat.isAcrossTime) colors.forest else colors.muted,
                        )
                        if (isLockedTogether) {
                            androidx.compose.foundation.Canvas(modifier = Modifier.size(10.dp)) {
                                val stroke = androidx.compose.ui.graphics.drawscope.Stroke(width = 1.4f)
                                drawArc(
                                    color = colors.muted,
                                    startAngle = 180f,
                                    sweepAngle = 180f,
                                    useCenter = false,
                                    topLeft = androidx.compose.ui.geometry.Offset(size.width * 0.25f, 0f),
                                    size = androidx.compose.ui.geometry.Size(size.width * 0.5f, size.height * 0.5f),
                                    style = stroke,
                                )
                                drawRect(
                                    color = colors.muted,
                                    topLeft = androidx.compose.ui.geometry.Offset(size.width * 0.15f, size.height * 0.42f),
                                    size = androidx.compose.ui.geometry.Size(size.width * 0.7f, size.height * 0.52f),
                                    style = stroke,
                                )
                            }
                        }
                    }
                }

                val isTogetherHome = togetherState?.isPaired == true && togetherState.isTogetherScope
                val pendingWork = state.activeAcrossTimeWork
                if (isTogetherHome) {
                    val ts = togetherState!!.togetherSession
                    val assignment = togetherCoordinator?.currentAssignment()
                    val scopeScope = rememberCoroutineScope()
                    Column(
                        verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        if (assignment != null && ts != null) {
                            val promptPresentation = app.luminous.core.together.CapturePromptResolver.resolve(
                                togetherSession = ts,
                                isPaired = true,
                                isTogetherScope = true,
                                myUserId = togetherState.currentUserId,
                                personalMode = null,
                                personalPrompt = null,
                                acrossTimeWork = null,
                                dayKey = ts.sessionDate,
                            )
                            val resolvedPromptObj = ts.myResolvedPrompt
                            val resolvedPaired = resolvedPromptObj?.let {
                                resolveTogetherPairedPrompt(
                                    candidate = it,
                                    format = togetherState.effectiveCaptureFormat,
                                    pairedPromptsProvider = { fmt -> viewModel.pairedPromptsFor(fmt) },
                                )
                            }
                            if (resolvedPaired != null) {
                                PairedPromptArtwork(
                                    prompt = resolvedPaired,
                                    mode = ThemeRenderMode.FULL,
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .height(155.dp)
                                        .clip(RoundedCornerShape(16.dp))
                                        .background(colors.surface.copy(alpha = 0.6f)),
                                )
                                Text(
                                    text = resolvedPaired.englishTitle,
                                    style = LuminousTypography.eyebrow,
                                    color = colors.muted,
                                )
                                Text(
                                    text = resolvedPaired.title,
                                    style = LuminousTypography.prompt,
                                    color = colors.ink,
                                )
                                TogetherDualAssignmentRow(
                                    assignmentIndex = promptPresentation.assignmentIndex,
                                    firstText = resolvedPaired.firstPrompt,
                                    secondText = resolvedPaired.secondPrompt,
                                    firstColorHex = null,
                                    secondColorHex = null,
                                    isColorPair = false,
                                )
                            } else if (resolvedPromptObj != null) {
                                val resolvedTheme = resolveTogetherPhotoPrompt(
                                    candidate = resolvedPromptObj,
                                    catalogPrompts = viewModel.catalogPrompts,
                                )
                                if (LuminousTheme.appearance.layoutVariant == LuminousLayoutVariant.BENTO) {
                                    Surface(
                                        color = colors.moss,
                                        shape = RoundedCornerShape(LuminousTheme.metrics.cornerMedium),
                                        modifier = Modifier.fillMaxWidth(),
                                    ) {
                                        Box(modifier = Modifier.padding(LuminousSpacing.large)) {
                                            InspirationThemeFullView(theme = resolvedTheme)
                                        }
                                    }
                                } else {
                                    InspirationThemeFullView(theme = resolvedTheme)
                                }
                                if (promptPresentation.isDualPrompt || promptPresentation.isColorPair) {
                                    val idx = promptPresentation.assignmentIndex
                                    val firstText = (if (idx == 0) promptPresentation.myPrompt else promptPresentation.partnerPrompt)
                                        ?: resolvedPromptObj.firstPrompt
                                        ?: ""
                                    val secondText = (if (idx == 1) promptPresentation.myPrompt else promptPresentation.partnerPrompt)
                                        ?: resolvedPromptObj.secondPrompt
                                        ?: ""
                                    val firstColor = (if (idx == 0) promptPresentation.myColorHex else promptPresentation.partnerColorHex)
                                        ?: resolvedTheme.visual?.colors?.getOrNull(0)
                                    val secondColor = (if (idx == 1) promptPresentation.myColorHex else promptPresentation.partnerColorHex)
                                        ?: resolvedTheme.visual?.colors?.getOrNull(1)
                                    TogetherDualAssignmentRow(
                                        assignmentIndex = idx,
                                        firstText = firstText,
                                        secondText = secondText,
                                        firstColorHex = firstColor,
                                        secondColorHex = secondColor,
                                        isColorPair = promptPresentation.isColorPair,
                                    )
                                }
                            } else {
                                if (assignment.englishTitle.isNotBlank()) {
                                    Text(
                                        text = assignment.englishTitle,
                                        style = LuminousTypography.eyebrow,
                                        color = colors.muted,
                                    )
                                }
                                Text(
                                    text = assignment.fullTitle,
                                    style = LuminousTypography.prompt,
                                    color = colors.ink,
                                )
                            }
                            if (togetherState.captureSchedule == CaptureSchedule.ACROSS_DAYS) {
                                val step = if (ts.userAShotAt != null || ts.userBShotAt != null) "02 / 02" else "01 / 02"
                                val dayMsg = if (assignment.myScheduledDay == "TODAY") "今天，由你记录。" else "等待下一束光。"
                                Text("$step · $dayMsg", style = LuminousTypography.supporting, color = colors.forest)
                            }
                            var showSheet by remember { mutableStateOf(false) }
                            val snapshot = app.luminous.core.together.TogetherProgressResolver.resolve(
                                session = ts,
                                myUserId = togetherState.currentUserId,
                                myName = togetherState.displayName,
                                partnerName = togetherState.partnerDisplayInitial,
                                localShutterConsumed = state.shutter != null,
                                shutterRecord = togetherState.shutterSyncRecord,
                                pendingOps = togetherState.pendingOps,
                                syncTasks = togetherState.syncTasks,
                                sessionPhotos = togetherState.sessionPhotos,
                                partnerPhotoAvailable = togetherState.partnerPhotoBytes != null,
                                myChromaHex = state.chromaSignature?.representativeHex,
                                partnerChromaHex = null,
                                isStale = togetherState.lastSyncFailed,
                            )
                            TogetherStatusDots(
                                leftInitial = snapshot.myName,
                                rightInitial = snapshot.partnerName,
                                leftProgress = snapshot.myProgress,
                                rightProgress = snapshot.partnerProgress,
                                leftChromaHex = snapshot.myChromaHex,
                                rightChromaHex = snapshot.partnerChromaHex,
                                accentColor = colors.forest,
                                onClick = { showSheet = true },
                            )
                            val isComposedMode = (app.luminous.core.together.TogetherCaptureMode.resolve(ts.confirmedCaptureFormat, ts.captureFormat)?.isComposedFormat == true) &&
                                togetherState.composedManifest?.dayKey == ts.sessionDate
                            val partnerBitmap = remember(togetherState.partnerDisplayBitmap, togetherState.partnerPhotoBytes, isComposedMode, snapshot.isRevealed) {
                                if (isComposedMode || !snapshot.isRevealed) null
                                else togetherState.partnerDisplayBitmap?.asImageBitmap()
                                    ?: togetherState.partnerPhotoBytes?.let { bytes ->
                                        BitmapFactory.decodeByteArray(bytes, 0, bytes.size)?.asImageBitmap()
                                    }
                            }
                            if (partnerBitmap != null) {
                                AdaptiveArtworkView(
                                    bitmap = partnerBitmap,
                                    contentDescription = "彼此合作影像",
                                    modifier = Modifier.padding(top = 4.dp),
                                )
                            } else if (snapshot.statusHint != null) {
                                Text(
                                    text = snapshot.statusHint,
                                    style = LuminousTypography.supporting,
                                    color = colors.muted,
                                    modifier = Modifier.padding(top = 4.dp),
                                )
                            }
                            if (showSheet) {
                                val fmtTitle = app.luminous.core.together.TogetherCoordinator.modeFromWire(
                                    ts.confirmedCaptureFormat ?: ts.captureFormat,
                                ).title
                                app.luminous.features.together.TogetherDetailBottomSheet(
                                    promptTitle = ts.myResolvedPrompt?.promptTitle ?: state.dailyPrompt?.prompt?.title ?: "今日灵光",
                                    captureFormatTitle = fmtTitle,
                                    snapshot = snapshot,
                                    myRoleText = ts.myResolvedPrompt?.hint,
                                    onDismiss = { showSheet = false },
                                )
                            }
                        } else if (ts != null && ts.myCandidates.isNotEmpty()) {
                            val variant = LuminousTheme.appearance.layoutVariant
                            val metrics = LuminousTheme.metrics
                            Text(
                                text = "CHOICE / 选择今日灵光",
                                style = LuminousTypography.eyebrow,
                                color = if (variant == LuminousLayoutVariant.DARKROOM) colors.forest else colors.muted,
                            )
                            Text(
                                text = "选择今日共同灵感",
                                style = LuminousTypography.section,
                                color = colors.ink,
                            )
                            Text(
                                text = "先确认先生效，选定灵感时将同时确定摄影形式。",
                                style = LuminousTypography.caption,
                                color = colors.muted,
                            )
                            Spacer(modifier = Modifier.height(LuminousSpacing.small))
                            val catalogPrompts = viewModel.catalogPrompts
                            ts.myCandidates.forEachIndexed { index, cand ->
                                val pairedCand = resolveTogetherPairedPrompt(
                                    candidate = cand,
                                    format = togetherState.effectiveCaptureFormat,
                                    pairedPromptsProvider = { fmt -> viewModel.pairedPromptsFor(fmt) },
                                )
                                if (pairedCand != null) {
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .clip(RoundedCornerShape(14.dp))
                                            .background(colors.surface.copy(alpha = 0.7f))
                                            .clickable(enabled = !togetherState.isBusy) {
                                                pairedCandidateToConfirm = pairedCand
                                            }
                                            .padding(LuminousSpacing.small),
                                        horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.medium),
                                        verticalAlignment = Alignment.CenterVertically,
                                    ) {
                                        PairedPromptArtwork(
                                            prompt = pairedCand,
                                            mode = ThemeRenderMode.COMPACT,
                                            modifier = Modifier
                                                .size(68.dp)
                                                .clip(RoundedCornerShape(10.dp))
                                                .background(colors.paper),
                                        )
                                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                            Text(text = pairedCand.title, style = LuminousTypography.section, color = colors.ink)
                                            Text(
                                                text = "01 ${pairedCand.firstPrompt}  ·  02 ${pairedCand.secondPrompt}",
                                                style = LuminousTypography.caption,
                                                color = colors.muted,
                                            )
                                        }
                                    }
                                } else {
                                    val resolvedCand = resolveTogetherPhotoPrompt(cand, catalogPrompts)
                                    val rowModifier = Modifier
                                        .fillMaxWidth()
                                        .clickable(enabled = !togetherState.isBusy) {
                                            candidateToConfirm = resolvedCand
                                        }
                                        .padding(
                                            horizontal = if (variant == LuminousLayoutVariant.BENTO) LuminousSpacing.medium else 0.dp,
                                        )
                                    if (variant == LuminousLayoutVariant.BENTO) {
                                        Surface(
                                            color = colors.surface,
                                            shape = RoundedCornerShape(metrics.cornerMedium),
                                            modifier = Modifier.fillMaxWidth(),
                                        ) {
                                            InspirationThemeRenderer(
                                                theme = resolvedCand,
                                                mode = ThemeRenderMode.COMPACT,
                                                modifier = rowModifier,
                                            )
                                        }
                                    } else {
                                        InspirationThemeRenderer(
                                            theme = resolvedCand,
                                            mode = ThemeRenderMode.COMPACT,
                                            modifier = rowModifier,
                                        )
                                        if (index < ts.myCandidates.lastIndex) {
                                            LuminousDivider(subtle = true)
                                        }
                                    }
                                }
                            }
                        } else {
                            Text(
                                text = "点击加载今日共同灵感",
                                style = LuminousTypography.prompt,
                                color = colors.ink,
                                modifier = Modifier.clickable {
                                    scopeScope.launch { togetherCoordinator?.loadOrCreateDayContext() }
                                },
                            )
                        }
                    }
                } else if (pendingWork != null) {
                    Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small)) {
                        val stepLabel = if (pendingWork.state == AcrossTimeWorkState.READY_FOR_SECOND) "02/02" else "01/02"
                        Text(
                            text = "${pendingWork.format.englishName} · $stepLabel",
                            style = LuminousTypography.eyebrow,
                            color = colors.forest,
                        )
                        val paired = pendingWork.pairedPromptSnapshot
                        if (paired != null) {
                            Text(
                                text = paired.title,
                                style = LuminousTypography.prompt,
                                color = colors.ink,
                            )
                            Text(
                                text = "01 · ${paired.firstPrompt}    02 · ${paired.secondPrompt}",
                                style = LuminousTypography.supporting,
                                color = colors.muted,
                            )
                            if (pendingWork.format == CaptureFormat.DOUBLE_EXPOSURE) {
                                PairedPromptArtwork(
                                    prompt = paired,
                                    mode = ThemeRenderMode.FULL,
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .height(150.dp)
                                        .clip(RoundedCornerShape(16.dp))
                                        .background(colors.surface.copy(alpha = 0.6f)),
                                )
                            }
                        } else {
                            Text(
                                text = if (pendingWork.format == CaptureFormat.HALF_FRAME) "半格 · 自由拍摄" else "双曝 · 自由拍摄",
                                style = LuminousTypography.prompt,
                                color = colors.ink,
                            )
                        }
                        val hfBmp = state.unfinishedHalfFrameBitmap
                        if (pendingWork.format == CaptureFormat.HALF_FRAME && hfBmp != null) {
                            Image(
                                bitmap = hfBmp.asImageBitmap(),
                                contentDescription = "半格第一格预览",
                                contentScale = ContentScale.Fit,
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .height(220.dp)
                                    .clip(RoundedCornerShape(6.dp)),
                            )
                        }
                        Text(
                            text = if (pendingWork.state == AcrossTimeWorkState.READY_FOR_SECOND) {
                                if (pendingWork.format == CaptureFormat.HALF_FRAME) "明天，另一半。等待第二格。" else "第一重光已留存，等待下一次曝光。"
                            } else {
                                if (pendingWork.format == CaptureFormat.HALF_FRAME) "第一格已留存，明日可拍摄另一半。" else "FIRST EXPOSURE · 01/02 · 等待下一次光。"
                            },
                            style = LuminousTypography.supporting,
                            color = colors.muted,
                        )
                        Spacer(Modifier.height(LuminousSpacing.small))
                        LuminousButton(
                            text = "前往拍摄 02/02",
                            onClick = onOpenCamera,
                            modifier = Modifier.fillMaxWidth(),
                        )
                    }
                } else if (state.captureFormat.isAcrossTime &&
                    state.dailyPrompt?.mode == InspirationMode.CHOICE &&
                    state.pairedSelection?.confirmed == false &&
                    state.pairedSelection?.candidates?.isNotEmpty() == true
                ) {
                    Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small)) {
                        Text(
                            text = "选择今日跨日灵光",
                            style = LuminousTypography.supporting,
                            color = colors.muted,
                        )
                        state.pairedSelection!!.candidates.forEach { candidate ->
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(14.dp))
                                    .background(colors.surface.copy(alpha = 0.7f))
                                    .clickable { pairedCandidateToConfirm = candidate }
                                    .padding(LuminousSpacing.small),
                                horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.medium),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                PairedPromptArtwork(
                                    prompt = candidate,
                                    mode = ThemeRenderMode.COMPACT,
                                    modifier = Modifier
                                        .size(68.dp)
                                        .clip(RoundedCornerShape(10.dp))
                                        .background(colors.paper),
                                )
                                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                    Text(
                                        text = candidate.title,
                                        style = LuminousTypography.section,
                                        color = colors.ink,
                                    )
                                    Text(
                                        text = "01 ${candidate.firstPrompt}  ·  02 ${candidate.secondPrompt}",
                                        style = LuminousTypography.caption,
                                        color = colors.muted,
                                    )
                                }
                            }
                        }
                    }
                } else if (state.captureFormat.isAcrossTime && state.pairedSelection?.selected != null) {
                    val paired = state.pairedSelection!!.selected!!
                    Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small)) {
                        PairedPromptArtwork(
                            prompt = paired,
                            mode = ThemeRenderMode.FULL,
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(155.dp)
                                .clip(RoundedCornerShape(16.dp))
                                .background(colors.surface.copy(alpha = 0.6f)),
                        )
                        Text(
                            text = paired.englishTitle,
                            style = LuminousTypography.eyebrow,
                            color = colors.muted,
                        )
                        Text(
                            text = paired.title,
                            style = LuminousTypography.prompt,
                            color = colors.ink,
                        )
                        Text(
                            text = "01 · ${paired.firstPrompt}    02 · ${paired.secondPrompt}",
                            style = LuminousTypography.supporting,
                            color = colors.muted,
                        )
                        Spacer(Modifier.height(LuminousSpacing.small))
                        LuminousButton(
                            text = "前往拍摄",
                            onClick = onOpenCamera,
                            modifier = Modifier.fillMaxWidth(),
                        )
                    }
                } else {
                    UnshotInspirationStage(
                        dailyPrompt = state.dailyPrompt,
                        shutterAvailable = state.shutter == null,
                        onSelectCandidate = { candidateToConfirm = it },
                        onOpenCamera = onOpenCamera,
                    )
                }
            }
        }

        state.errorMessage?.let { msg ->
            Spacer(modifier = Modifier.height(LuminousSpacing.medium))
            Text(text = msg, style = LuminousTypography.supporting, color = colors.danger)
        }

        Spacer(modifier = Modifier.weight(1f, fill = true))
        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

        LuminousDivider(subtle = true)
        Spacer(modifier = Modifier.height(LuminousSpacing.compact))
        Text(
            text = "ONE DAY. ONE FRAME.",
            style = LuminousTypography.eyebrow,
            color = colors.muted,
        )
    }

    LaunchedEffect(togetherState?.isCaptureFormatLocked) {
        if (togetherState?.isCaptureFormatLocked == true) {
            showFormatSheet = false
        }
    }

    if (showFormatSheet) {
        CaptureFormatSheet(
            selectedFormat = state.captureFormat,
            isFormatLocked = state.isFormatLocked || (togetherState?.isPaired == true && togetherState.isCaptureFormatLocked),
            hasUnfinishedWork = state.activeAcrossTimeWork != null,
            onSelect = { format ->
                viewModel.selectCaptureFormat(format)
                showFormatSheet = false
            },
            onFinalizeUnfinished = if (state.activeAcrossTimeWork != null) {
                {
                    showFormatSheet = false
                    showFinalizeUnfinishedConfirm = true
                }
            } else {
                null
            },
            isPaired = togetherState?.isPaired == true,
            isTogetherScope = togetherState?.isPaired == true,
            selectedTogetherMode = togetherState?.effectiveCaptureFormat ?: TogetherCaptureMode.SAME_PROMPT,
            selectedTogetherSchedule = CaptureSchedule.SAME_DAY,
            onSelectTogetherScope = {},
            onSelectTogetherMode = { mode ->
                togetherCoordinator?.selectMode(mode)
                showFormatSheet = false
            },
            onSelectTogetherSchedule = {
                showFormatSheet = false
            },
            onInvitePartner = {
                showFormatSheet = false
                onOpenBetweenUs()
            },
            onDismiss = { showFormatSheet = false },
        )
    }

    if (showFinalizeUnfinishedConfirm) {
        LuminousConfirmationDialog(
            title = "保留这一张？",
            message = "结束当前跨日拍摄后，已拍下的第一张作品会保留为单幅作品。",
            confirmText = "保留为单幅",
            dismissText = "继续等待",
            onConfirm = {
                showFinalizeUnfinishedConfirm = false
                viewModel.finalizeUnfinishedAsSingle()
            },
            onDismiss = { showFinalizeUnfinishedConfirm = false },
        )
    }

    pairedCandidateToConfirm?.let { candidate ->
        Dialog(
            onDismissRequest = { pairedCandidateToConfirm = null },
            properties = DialogProperties(usePlatformDefaultWidth = false),
        ) {
            Surface(
                color = colors.dialogBackground,
                shape = RoundedCornerShape(metrics.cornerDialog),
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = LuminousSpacing.large, vertical = LuminousSpacing.large),
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(LuminousSpacing.large),
                    verticalArrangement = Arrangement.spacedBy(LuminousSpacing.medium),
                ) {
                    PairedPromptArtwork(
                        prompt = candidate,
                        mode = ThemeRenderMode.FULL,
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(170.dp)
                            .clip(RoundedCornerShape(14.dp))
                            .background(colors.surface.copy(alpha = 0.6f)),
                    )
                    Text(text = candidate.englishTitle, style = LuminousTypography.eyebrow, color = colors.muted)
                    Text(text = candidate.title, style = LuminousTypography.prompt, color = colors.ink)
                    Text(
                        text = "01 · ${candidate.firstPrompt}\n02 · ${candidate.secondPrompt}",
                        style = LuminousTypography.supporting,
                        color = colors.muted,
                    )
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.small),
                    ) {
                        LuminousTextButton(
                            text = "继续看看",
                            onClick = { pairedCandidateToConfirm = null },
                            modifier = Modifier.weight(1f),
                        )
                        LuminousButton(
                            text = "确认选定",
                            onClick = {
                                if (togetherState?.isPaired == true && togetherState.isTogetherScope) {
                                    dialogScope.launch { togetherCoordinator?.confirmFirstWins(candidate.id) }
                                } else {
                                    viewModel.confirmPairedChoice(candidate.id)
                                }
                                pairedCandidateToConfirm = null
                            },
                            modifier = Modifier.weight(1f),
                        )
                    }
                }
            }
        }
    }

    candidateToConfirm?.let { candidate ->
        Dialog(
            onDismissRequest = { candidateToConfirm = null },
            properties = DialogProperties(usePlatformDefaultWidth = false),
        ) {
            Surface(
                color = colors.dialogBackground,
                shape = RoundedCornerShape(metrics.cornerDialog),
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = LuminousSpacing.large, vertical = LuminousSpacing.large),
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .verticalScroll(rememberScrollState())
                        .padding(LuminousSpacing.large),
                    verticalArrangement = Arrangement.spacedBy(LuminousSpacing.medium),
                ) {
                    InspirationThemeRenderer(
                        theme = candidate,
                        mode = ThemeRenderMode.FULL,
                    )
                    LuminousDivider(subtle = true)
                    Text(
                        text = "选定后今日命题将固定且不可更换。",
                        style = LuminousTypography.caption,
                        color = colors.muted,
                    )
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.End,
                    ) {
                        LuminousTextButton(
                            text = "继续看看",
                            color = colors.muted,
                            onClick = { candidateToConfirm = null },
                        )
                        LuminousTextButton(
                            text = "确认选定",
                            color = colors.forest,
                            onClick = {
                                if (togetherState?.isPaired == true && togetherState.isTogetherScope) {
                                    dialogScope.launch { togetherCoordinator?.confirmFirstWins(candidate.id) }
                                } else {
                                    viewModel.confirmChoice(candidate.id)
                                }
                                candidateToConfirm = null
                            },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun UnshotInspirationStage(
    dailyPrompt: DailyPromptRecord?,
    shutterAvailable: Boolean,
    onSelectCandidate: (PhotoPrompt) -> Unit,
    onOpenCamera: () -> Unit,
) {
    val colors = LuminousTheme.colors
    val metrics = LuminousTheme.metrics
    val variant = LuminousTheme.appearance.layoutVariant
    if (dailyPrompt == null) return

    when {
        dailyPrompt.mode == InspirationMode.FREESTYLE -> {
            val content: @Composable () -> Unit = {
                Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small)) {
                    Text(
                        text = "FREESTYLE / 自由灵感",
                        style = LuminousTypography.eyebrow,
                        color = if (variant == LuminousLayoutVariant.DARKROOM) colors.forest else colors.muted,
                    )
                    Text(
                        text = "把今天交给自己的直觉",
                        style = LuminousTypography.prompt,
                        color = colors.ink,
                    )
                    Text(
                        text = "今日无预设命题，以一次克制的快门记录眼前的真实。",
                        style = LuminousTypography.supporting,
                        color = colors.muted,
                    )
                }
            }
            if (variant == LuminousLayoutVariant.BENTO) {
                Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.compact)) {
                    Surface(
                        color = colors.moss,
                        shape = RoundedCornerShape(metrics.cornerMedium),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Box(modifier = Modifier.padding(LuminousSpacing.large)) { content() }
                    }
                    BotanicalShutterActionRow(
                        shutterAvailable = shutterAvailable,
                        onOpenCamera = onOpenCamera,
                    )
                }
            } else {
                Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.medium)) {
                    content()
                    Spacer(modifier = Modifier.height(LuminousSpacing.small))
                    ThemeCaptureActionButton(onOpenCamera = onOpenCamera)
                }
            }
        }
        dailyPrompt.mode == InspirationMode.CHOICE && !dailyPrompt.isConfirmed -> {
            Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.medium)) {
                Text(
                    text = "CHOICE / 选择今日灵光",
                    style = LuminousTypography.eyebrow,
                    color = if (variant == LuminousLayoutVariant.DARKROOM) colors.forest else colors.muted,
                )
                Text(
                    text = "从三个命题中选定今日方向",
                    style = LuminousTypography.section,
                    color = colors.ink,
                )
                Spacer(modifier = Modifier.height(LuminousSpacing.small))
                dailyPrompt.candidates.forEachIndexed { index, candidate ->
                    val rowModifier = Modifier
                        .fillMaxWidth()
                        .clickable { onSelectCandidate(candidate) }
                        .padding(
                            horizontal = if (variant == LuminousLayoutVariant.BENTO) LuminousSpacing.medium else 0.dp,
                        )
                    if (variant == LuminousLayoutVariant.BENTO) {
                        Surface(
                            color = colors.surface,
                            shape = RoundedCornerShape(metrics.cornerMedium),
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            InspirationThemeRenderer(
                                theme = candidate,
                                mode = ThemeRenderMode.COMPACT,
                                modifier = rowModifier,
                            )
                        }
                    } else {
                        InspirationThemeRenderer(
                            theme = candidate,
                            mode = ThemeRenderMode.COMPACT,
                            modifier = rowModifier,
                        )
                        if (index < dailyPrompt.candidates.lastIndex) {
                            LuminousDivider(subtle = true)
                        }
                    }
                }
            }
        }
        else -> {
            if (variant == LuminousLayoutVariant.BENTO) {
                Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.compact)) {
                    Surface(
                        color = colors.moss,
                        shape = RoundedCornerShape(metrics.cornerMedium),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Box(modifier = Modifier.padding(LuminousSpacing.large)) {
                            InspirationThemeFullView(theme = dailyPrompt.prompt)
                        }
                    }
                    BotanicalShutterActionRow(
                        shutterAvailable = shutterAvailable,
                        onOpenCamera = onOpenCamera,
                    )
                }
            } else {
                Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.large)) {
                    InspirationThemeFullView(theme = dailyPrompt.prompt)
                    ThemeCaptureActionButton(onOpenCamera = onOpenCamera)
                }
            }
        }
    }
}

@Composable
private fun BotanicalShutterActionRow(
    shutterAvailable: Boolean,
    onOpenCamera: () -> Unit,
) {
    val colors = LuminousTheme.colors
    val metrics = LuminousTheme.metrics
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.compact),
    ) {
        Surface(
            color = colors.surface,
            shape = RoundedCornerShape(metrics.cornerMedium),
            modifier = Modifier.weight(1f),
        ) {
            Column(
                modifier = Modifier.padding(LuminousSpacing.medium),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Text(
                    text = "SHUTTER",
                    style = LuminousTypography.eyebrow,
                    color = colors.muted,
                )
                Text(
                    text = if (shutterAvailable) "今日快门可用" else "今日已消耗",
                    style = LuminousTypography.supporting,
                    color = colors.ink,
                )
            }
        }
        Surface(
            color = colors.forest,
            shape = RoundedCornerShape(metrics.cornerMedium),
            modifier = Modifier
                .weight(1f)
                .clickable(onClick = onOpenCamera),
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(LuminousSpacing.medium),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(
                        text = "CAMERA",
                        style = LuminousTypography.eyebrow,
                        color = colors.onPrimary.copy(alpha = 0.78f),
                    )
                    Text(
                        text = "前往拍摄",
                        style = LuminousTypography.supporting,
                        color = colors.onPrimary,
                    )
                }
                Icon(
                    imageVector = LuminousIcons.ArrowUpRight,
                    contentDescription = null,
                    tint = colors.onPrimary,
                    modifier = Modifier.size(18.dp),
                )
            }
        }
    }
}

@Composable
private fun ThemeCaptureActionButton(onOpenCamera: () -> Unit) {
    val colors = LuminousTheme.colors
    val metrics = LuminousTheme.metrics
    val variant = LuminousTheme.appearance.layoutVariant
    if (variant == LuminousLayoutVariant.DARKROOM) {
        Surface(
            color = colors.surface,
            shape = RoundedCornerShape(metrics.cornerSmall),
            border = BorderStroke(0.8.dp, colors.forest),
            modifier = Modifier
                .fillMaxWidth()
                .clickable(onClick = onOpenCamera),
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = LuminousSpacing.large, vertical = LuminousSpacing.medium),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = "前往拍摄",
                    style = LuminousTypography.control,
                    color = colors.forest,
                )
                Icon(
                    imageVector = LuminousIcons.ArrowUpRight,
                    contentDescription = null,
                    tint = colors.forest,
                    modifier = Modifier.size(18.dp),
                )
            }
        }
    } else {
        LuminousButton(text = "前往拍摄", onClick = onOpenCamera)
    }
}

@Composable
private fun TogetherPostCaptureSection(
    togetherState: app.luminous.core.together.TogetherUiState?,
    hidePartnerPhoto: Boolean = false,
) {
    val ts = togetherState?.togetherSession ?: return
    if (!togetherState.isPaired) return
    if (!togetherState.isTogetherScope && ts.userAShotAt == null && ts.userBShotAt == null && togetherState.partnerPhotoBytes == null) {
        return
    }
    val colors = LuminousTheme.colors
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = LuminousSpacing.medium),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(
            text = "BETWEEN US · 彼此协作",
            style = LuminousTypography.eyebrow,
            color = colors.forest,
        )
        var showSheet by remember { mutableStateOf(false) }
        val snapshot = app.luminous.core.together.TogetherProgressResolver.resolve(
            session = ts,
            myUserId = togetherState.currentUserId,
            myName = togetherState.displayName,
            partnerName = togetherState.partnerDisplayInitial,
            localShutterConsumed = true,
            shutterRecord = togetherState.shutterSyncRecord,
            pendingOps = togetherState.pendingOps,
            syncTasks = togetherState.syncTasks,
            sessionPhotos = togetherState.sessionPhotos,
            partnerPhotoAvailable = togetherState.partnerPhotoBytes != null,
            myChromaHex = null,
            partnerChromaHex = null,
            isStale = togetherState.lastSyncFailed,
        )
        TogetherStatusDots(
            leftInitial = snapshot.myName,
            rightInitial = snapshot.partnerName,
            leftProgress = snapshot.myProgress,
            rightProgress = snapshot.partnerProgress,
            leftChromaHex = snapshot.myChromaHex,
            rightChromaHex = snapshot.partnerChromaHex,
            accentColor = colors.forest,
            onClick = { showSheet = true },
        )
        val isComposedMode = (app.luminous.core.together.TogetherCaptureMode.resolve(ts.confirmedCaptureFormat, ts.captureFormat)?.isComposedFormat == true) &&
            togetherState.composedManifest?.dayKey == ts.sessionDate
        val partnerBitmap = remember(togetherState.partnerDisplayBitmap, togetherState.partnerPhotoBytes, isComposedMode, hidePartnerPhoto, snapshot.isRevealed) {
            if (isComposedMode || hidePartnerPhoto || !snapshot.isRevealed) null
            else togetherState.partnerDisplayBitmap?.asImageBitmap()
                ?: togetherState.partnerPhotoBytes?.let { bytes ->
                    BitmapFactory.decodeByteArray(bytes, 0, bytes.size)?.asImageBitmap()
                }
        }
        if (partnerBitmap != null) {
            AdaptiveArtworkView(
                bitmap = partnerBitmap,
                contentDescription = "彼此合作影像",
                modifier = Modifier.padding(top = 4.dp),
            )
        } else if ((!hidePartnerPhoto || !snapshot.isRevealed) && snapshot.statusHint != null) {
            Text(
                text = snapshot.statusHint,
                style = LuminousTypography.supporting,
                color = colors.muted,
            )
        }
        if (showSheet) {
            val fmtTitle = app.luminous.core.together.TogetherCoordinator.modeFromWire(
                ts.confirmedCaptureFormat ?: ts.captureFormat,
            ).title
            app.luminous.features.together.TogetherDetailBottomSheet(
                promptTitle = ts.myResolvedPrompt?.promptTitle ?: "今日灵光",
                captureFormatTitle = fmtTitle,
                snapshot = snapshot,
                myRoleText = ts.myResolvedPrompt?.hint,
                onDismiss = { showSheet = false },
            )
        }
    }
}

@Composable
internal fun AdaptiveArtworkView(
    bitmap: androidx.compose.ui.graphics.ImageBitmap,
    contentDescription: String,
    modifier: Modifier = Modifier,
    timeMarksCount: Int = 0,
    onClick: (() -> Unit)? = null,
) {
    val aspect = remember(bitmap.width, bitmap.height) {
        if (bitmap.height > 0) (bitmap.width.toFloat() / bitmap.height.toFloat()).coerceAtLeast(0.1f) else 1f
    }
    val containerModifier = modifier
        .fillMaxWidth()
        .let { m -> if (onClick != null) m.clickable(onClick = onClick) else m }
    Box(
        modifier = containerModifier,
        contentAlignment = Alignment.Center,
    ) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .aspectRatio(aspect),
        ) {
            Image(
                bitmap = bitmap,
                contentDescription = contentDescription,
                contentScale = ContentScale.Fit,
                modifier = Modifier.fillMaxSize(),
            )
            if (timeMarksCount > 0) {
                app.luminous.designsystem.TimeMarks(
                    count = timeMarksCount,
                    modifier = Modifier
                        .align(Alignment.BottomEnd)
                        .padding(end = 14.dp, bottom = 10.dp),
                )
            }
        }
    }
}

@Composable
private fun PendingRevealStage(
    revealTimeLabel: String?,
    timeMarksCount: Int = 0,
) {
    val colors = LuminousTheme.colors
    val metrics = LuminousTheme.metrics
    val variant = LuminousTheme.appearance.layoutVariant
    Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.medium)) {
        Text(
            text = "DEVELOPING / 正在显影",
            style = LuminousTypography.eyebrow,
            color = if (variant == LuminousLayoutVariant.DARKROOM) colors.forest else colors.muted,
        )
        Surface(
            shape = RoundedCornerShape(metrics.cornerMedium),
            color = colors.surface,
            border = if (variant == LuminousLayoutVariant.BENTO) null else BorderStroke(0.8.dp, colors.divider),
            modifier = Modifier
                .fillMaxWidth()
                .aspectRatio(1536f / 1579f),
        ) {
            Box(modifier = Modifier.fillMaxSize()) {
                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(LuminousSpacing.large),
                    verticalArrangement = Arrangement.Center,
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    Text(
                        text = if (variant == LuminousLayoutVariant.DARKROOM) "暗房显影中" else "今天的光线正在显影",
                        style = LuminousTypography.section,
                        color = colors.ink,
                    )
                    Spacer(modifier = Modifier.height(LuminousSpacing.small))
                    Text(
                        text = revealTimeLabel?.let { "预计今日 $it 揭晓" } ?: "请耐心等待显影完成",
                        style = LuminousTypography.supporting,
                        color = if (variant == LuminousLayoutVariant.DARKROOM) colors.forest else colors.muted,
                    )
                }
                app.luminous.designsystem.TimeMarks(
                    count = timeMarksCount,
                    modifier = Modifier
                        .align(Alignment.BottomEnd)
                        .padding(end = 14.dp, bottom = 10.dp),
                )
            }
        }
        Text(
            text = "显影完成前暂不展示照片内容。",
            style = LuminousTypography.caption,
            color = colors.muted,
        )
    }
}

@Composable
private fun RevealedStage(
    dailyPrompt: DailyPromptRecord?,
    revealedBitmap: Bitmap?,
    filmName: String?,
    chromaSignature: ChromaSignature?,
    titleOverride: String? = null,
    timeMarksCount: Int = 0,
    dayKey: String = "",
    sessionId: String? = null,
    isSamePromptTogether: Boolean = false,
    partnerBitmap: Bitmap? = null,
    partnerHasShot: Boolean = false,
    isPartnerRevealed: Boolean = false,
    onOpenDetail: (target: String) -> Unit,
) {
    val colors = LuminousTheme.colors
    val title = when {
        !titleOverride.isNullOrBlank() -> titleOverride
        dailyPrompt?.mode == InspirationMode.FREESTYLE -> "无题"
        else -> dailyPrompt?.prompt?.title ?: "今日作品"
    }
    var activePage by remember(dayKey, sessionId) { mutableIntStateOf(0) }
    Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.medium)) {
        Text(
            text = "TODAY'S FRAME / 今日作品",
            style = LuminousTypography.eyebrow,
            color = colors.muted,
        )
        if (revealedBitmap != null) {
            if (isSamePromptTogether && (partnerBitmap != null || partnerHasShot)) {
                val pagerState = rememberPagerState(initialPage = 0, pageCount = { 2 })
                val pagerScope = rememberCoroutineScope()
                LaunchedEffect(dayKey, sessionId) {
                    pagerState.scrollToPage(0)
                }
                LaunchedEffect(pagerState.currentPage) {
                    activePage = pagerState.currentPage
                }
                Column(
                    verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small),
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    HorizontalPager(
                        state = pagerState,
                        modifier = Modifier.fillMaxWidth(),
                    ) { page ->
                        if (page == 0) {
                            AdaptiveArtworkView(
                                bitmap = revealedBitmap.asImageBitmap(),
                                contentDescription = title,
                                timeMarksCount = timeMarksCount,
                                onClick = { onOpenDetail("mine") },
                            )
                        } else {
                            if (partnerBitmap != null && isPartnerRevealed) {
                                AdaptiveArtworkView(
                                    bitmap = partnerBitmap.asImageBitmap(),
                                    contentDescription = "彼此合作影像",
                                    timeMarksCount = 0,
                                    onClick = { onOpenDetail("partner") },
                                )
                            } else {
                                PendingRevealStage(
                                    revealTimeLabel = null,
                                    timeMarksCount = 0,
                                )
                            }
                        }
                    }
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.Center,
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(
                            text = "01 / ME",
                            style = LuminousTypography.eyebrow,
                            color = if (pagerState.currentPage == 0) colors.ink else colors.muted,
                            modifier = Modifier
                                .clickable { pagerScope.launch { pagerState.animateScrollToPage(0) } }
                                .padding(horizontal = 8.dp, vertical = 2.dp),
                        )
                        Text(
                            text = "·",
                            style = LuminousTypography.caption,
                            color = colors.divider,
                        )
                        Text(
                            text = "02 / YOU",
                            style = LuminousTypography.eyebrow,
                            color = if (pagerState.currentPage == 1) colors.ink else colors.muted,
                            modifier = Modifier
                                .clickable { pagerScope.launch { pagerState.animateScrollToPage(1) } }
                                .padding(horizontal = 8.dp, vertical = 2.dp),
                        )
                    }
                }
            } else {
                AdaptiveArtworkView(
                    bitmap = revealedBitmap.asImageBitmap(),
                    contentDescription = title,
                    timeMarksCount = timeMarksCount,
                    onClick = { onOpenDetail("mine") },
                )
            }
        }
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clickable {
                    val target = if (isSamePromptTogether && activePage == 1 && partnerBitmap != null && isPartnerRevealed) {
                        "partner"
                    } else {
                        "mine"
                    }
                    onOpenDetail(target)
                },
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = title,
                style = LuminousTypography.prompt,
                color = colors.ink,
                modifier = Modifier.weight(1f),
            )
            Icon(
                imageVector = LuminousIcons.ArrowUpRight,
                contentDescription = "查看详情",
                tint = colors.muted,
                modifier = Modifier.size(LuminousIcons.iconSize),
            )
        }
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(
                text = filmName ?: "今天的世界，已被收藏。",
                style = LuminousTypography.supporting,
                color = colors.muted,
            )
            ChromaMicroSwatch(signature = chromaSignature)
        }
    }
}

@Composable
private fun TogetherDualAssignmentRow(
    assignmentIndex: Int,
    firstText: String,
    secondText: String,
    firstColorHex: String?,
    secondColorHex: String?,
    isColorPair: Boolean,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 2.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        TogetherAssignmentColumn(
            slotLabel = if (assignmentIndex == 0) "01 / ME" else "01 / YOU",
            text = firstText,
            colorHex = if (isColorPair) firstColorHex else null,
            isMe = assignmentIndex == 0,
            modifier = Modifier.weight(1f),
        )
        TogetherAssignmentColumn(
            slotLabel = if (assignmentIndex == 1) "02 / ME" else "02 / YOU",
            text = secondText,
            colorHex = if (isColorPair) secondColorHex else null,
            isMe = assignmentIndex == 1,
            modifier = Modifier.weight(1f),
        )
    }
}

@Composable
private fun TogetherAssignmentColumn(
    slotLabel: String,
    text: String,
    colorHex: String?,
    isMe: Boolean,
    modifier: Modifier = Modifier,
) {
    val colors = LuminousTheme.colors
    val textColor = if (isMe) colors.ink else colors.muted
    val swatchColor = colorHex?.let { hex ->
        runCatching { Color(android.graphics.Color.parseColor(hex)) }.getOrNull()
    }
    Column(
        modifier = modifier,
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            if (swatchColor != null) {
                Box(
                    modifier = Modifier
                        .size(11.dp)
                        .clip(CircleShape)
                        .background(swatchColor)
                        .border(
                            width = if (isMe) 1.5.dp else 0.7.dp,
                            color = if (isMe) colors.ink else colors.divider,
                            shape = CircleShape,
                        ),
                )
            }
            Text(
                text = slotLabel,
                style = LuminousTypography.eyebrow,
                color = textColor,
            )
        }
        if (text.isNotBlank()) {
            Text(
                text = text,
                style = LuminousTypography.supporting,
                color = textColor,
                maxLines = 2,
            )
        }
    }
}

private fun resolveTogetherPhotoPrompt(
    candidate: app.luminous.core.session.TogetherPromptCandidate,
    catalogPrompts: List<PhotoPrompt>,
): PhotoPrompt {
    catalogPrompts.firstOrNull { it.id == candidate.promptId }?.let { return it }
    val colors = listOfNotNull(candidate.colorHexA, candidate.colorHexB).filter { it.isNotBlank() }
    val visual = if (colors.isNotEmpty()) app.luminous.models.ThemeVisual(colors = colors) else null
    return PhotoPrompt(
        id = candidate.promptId,
        title = candidate.promptTitle,
        hint = candidate.hint.orEmpty(),
        type = candidate.promptType,
        englishTitle = candidate.englishTitle,
        visual = visual,
    )
}

private fun resolveTogetherPairedPrompt(
    candidate: app.luminous.core.session.TogetherPromptCandidate,
    format: TogetherCaptureMode,
    pairedPromptsProvider: (CaptureFormat) -> List<PairedPrompt>,
): PairedPrompt? {
    val p1 = candidate.firstPrompt?.takeIf { it.isNotBlank() } ?: return null
    val p2 = candidate.secondPrompt?.takeIf { it.isNotBlank() } ?: return null
    val targetFormat = if (format == TogetherCaptureMode.DOUBLE_EXPOSURE) {
        CaptureFormat.DOUBLE_EXPOSURE
    } else {
        CaptureFormat.HALF_FRAME
    }
    val fallbackFormat = if (targetFormat == CaptureFormat.DOUBLE_EXPOSURE) {
        CaptureFormat.HALF_FRAME
    } else {
        CaptureFormat.DOUBLE_EXPOSURE
    }
    pairedPromptsProvider(targetFormat).firstOrNull { it.id == candidate.promptId }?.let { return it }
    pairedPromptsProvider(fallbackFormat).firstOrNull { it.id == candidate.promptId }?.let { return it }
    val colors = listOfNotNull(candidate.colorHexA, candidate.colorHexB).filter { it.isNotBlank() }
    return PairedPrompt(
        id = candidate.promptId,
        format = targetFormat.id,
        title = candidate.promptTitle,
        englishTitle = candidate.englishTitle ?: "BETWEEN US",
        firstPrompt = p1,
        secondPrompt = p2,
        visualType = candidate.promptType,
        visualVariant = "split",
        visualSeed = candidate.visualSeed.toInt(),
        colors = colors.ifEmpty { null },
    )
}
