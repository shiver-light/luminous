import AVFoundation
import Foundation
import Observation
import SwiftData
import UIKit
import UserNotifications

@MainActor @Observable
final class CameraViewModel {
    let camera: CameraService
    let motionLevel = MotionLevelMonitor()
    let momentService = MomentMetadataService()
    private let gate: ShutterGate
    private let storage: PhotoStorageService
    private let artworks: ArtworkRepository
    private let acrossTime: AcrossTimeCoordinator
    private let processing = ImageProcessingService()
    private let clock: any Clock
    private let inspiration: PromptService?
    private var didRecover = false
    private var countdownTask: Task<Void, Never>?
    private var isPreparing = false
    private var prepareRequested = false
    private var cameraLifecycleVersion = 0
    #if DEBUG
    var previewOnlyForTests = false
    #endif

    var isReady = false
    var isCapturing = false
    var isSwitchingCamera = false
    var status = "正在配置相机…"
    var imageData: Data?
    var todayState: ShutterState?
    var captureCompleted = false
    var permissionDenied = false
    var flashEnabled = false
    var zoomFactor: CGFloat = 1
    var maximumZoomFactor: CGFloat = 1
    var countdownRemaining: Int?
    var instantDevelopStartAt: Date?

    var captureFormat: CaptureFormat = CaptureFormat(rawValue: UserDefaults.standard.string(forKey: "selectedCaptureFormat") ?? "") ?? .single
    var activeAcrossTimeWork: AcrossTimeWork?
    var pairedSelection: PairedPromptRepository.DailySelection?
    var firstFrameReferenceImage: UIImage?
    var doubleExposurePreviewMode: DoubleExposurePreviewMode = .ghost
    var showFirstFrameExpanded = false

    var capabilities = CameraCapabilities.fallback()
    var controls = CameraControlState()

    init(container: ModelContainer, camera: CameraService, storage: PhotoStorageService,
         clock: any Clock = SystemClock(), inspiration: PromptService? = nil) {
        self.camera = camera
        let coordinator = AcrossTimeCoordinator(context: container.mainContext)
        self.acrossTime = coordinator
        self.gate = ShutterGate(
            container: container,
            clock: clock,
            inspiration: inspiration,
            acrossTimeReadyProvider: { dayKey in
                if (try? coordinator.activePendingWork(todayKey: dayKey)) != nil {
                    return true
                }
                let rawFmt = UserDefaults.standard.string(forKey: "selectedCaptureFormat") ?? CaptureFormat.single.rawValue
                let fmt = CaptureFormat(rawValue: rawFmt) ?? .single
                guard fmt.isAcrossTime else { return false }
                let mode = inspiration?.preferredMode ?? .serendipity
                return PairedPromptRepository.shared.selection(for: dayKey, format: fmt, mode: mode).confirmed
            },
            captureContextReadyProvider: { dayKey in
                if (try? coordinator.activePendingWork(todayKey: dayKey)) != nil {
                    return nil
                }
                let together = TogetherCoordinator.shared
                guard together.isPaired else { return nil }
                return together.canShootTogether(for: dayKey)
            }
        )
        self.storage = storage
        artworks = ArtworkRepository(context: container.mainContext)
        self.clock = clock
        self.inspiration = inspiration
        controls.gridEnabled = UserDefaults.standard.bool(forKey: "cameraGridEnabled")
    }

    var isFormatLocked: Bool {
        if activeAcrossTimeWork != nil || todayState != nil { return true }
        if captureFormat.isAcrossTime, inspiration?.preferredMode == .choice, pairedSelection?.confirmed == true {
            return true
        }
        return false
    }

    func selectCaptureFormat(_ format: CaptureFormat) {
        guard !isFormatLocked else { return }
        captureFormat = format
        UserDefaults.standard.set(format.rawValue, forKey: "selectedCaptureFormat")
        let key = DayKeyProvider().key(for: clock.now)
        let mode = inspiration?.preferredMode ?? .serendipity
        pairedSelection = format.isAcrossTime
            ? PairedPromptRepository.shared.selection(for: key, format: format, mode: mode)
            : nil
        status = captureGuidance()
    }

    func toggleDoubleExposurePreviewMode() {
        doubleExposurePreviewMode = doubleExposurePreviewMode.next
    }

    func finalizeUnfinishedAsSingle() async {
        guard let work = activeAcrossTimeWork,
              work.secondCapture == nil else { return }
        _ = try? acrossTime.finalizeAsSingle(workID: work.workID, now: clock.now)
        activeAcrossTimeWork = nil
        firstFrameReferenceImage = nil
        captureFormat = .single
        UserDefaults.standard.set(CaptureFormat.single.rawValue, forKey: "selectedCaptureFormat")
        await prepare()
    }

    var revealScheduleText: String? {
        guard UserDefaults.standard.bool(forKey: "delayReveal") else { return nil }
        let now = clock.now
        let revealAt = revealDate(after: now)
        guard revealAt > now else { return "今日拍摄将立即显影" }
        return "\(timeText(for: revealAt)) 显影"
    }

    func prepare() async {
        if isPreparing {
            prepareRequested = true
            return
        }
        isPreparing = true
        repeat {
            prepareRequested = false
            await performPrepare()
        } while prepareRequested
        isPreparing = false
    }

    private func performPrepare() async {
        let lifecycleVersion = cameraLifecycleVersion
        #if DEBUG
        CameraDebugTrace.record("prepare begin ready=\(isReady) state=\(todayState?.rawValue ?? "none")")
        #endif
        isReady = false
        do {
            imageData = nil
            todayState = nil
            if !didRecover {
                try await gate.recover(storage: storage)
                didRecover = true
            }
            let key = DayKeyProvider().key(for: clock.now)
            firstFrameReferenceImage = nil
            activeAcrossTimeWork = try? acrossTime.activePendingWork(todayKey: key)
            if let pendingWork = activeAcrossTimeWork {
                captureFormat = pendingWork.format
                if let presetID = pendingWork.filmProfileID,
                   let matched = CameraFilmPreset.allCases.first(where: { $0.filmProfile?.id == presetID }) {
                    controls.filmPreset = matched
                }
                if pendingWork.state == .readyForSecond,
                   let first = pendingWork.firstCapture,
                   clock.now >= first.revealAt,
                   let firstBytes = try? await storage.image(named: first.sourceImageName, thumbnail: false) {
                    firstFrameReferenceImage = UIImage(data: firstBytes)
                }
            } else {
                captureFormat = CaptureFormat(rawValue: UserDefaults.standard.string(forKey: "selectedCaptureFormat") ?? "") ?? .single
                let mode = inspiration?.preferredMode ?? .serendipity
                pairedSelection = captureFormat.isAcrossTime
                    ? PairedPromptRepository.shared.selection(for: key, format: captureFormat, mode: mode)
                    : nil
            }
            if let record = try gate.record(for: key) {
                #if DEBUG
                CameraDebugTrace.record("prepare existing shutter=\(record.state.rawValue)")
                #endif
                isReady = false
                camera.stop()
                motionLevel.stop()
                let artwork = try artworks.record(for: key)
                let state: ShutterState
                if record.state == .pendingReveal, let artwork, clock.now >= artwork.revealAt {
                    try gate.markSaved(dayKey: key, pendingReveal: false)
                    state = .revealed
                } else {
                    state = record.state
                }
                todayState = state
                switch state {
                case .pendingReveal:
                    status = artwork.map { "今日作品正在等待显影，预计 \(timeText(for: $0.revealAt))。" }
                        ?? "今日作品正在等待显影。"
                case .revealed:
                    if let artwork, artwork.deletedAt == nil {
                        await loadTodayArtwork(artwork)
                    } else {
                        status = "今日快门已使用，但作品记录无法读取。"
                    }
                case .deleted: status = "今日作品已删除，快门不能恢复。"
                case .failedConsumed: status = "快门已按下，但作品未能成功保存。今天不能再次拍摄。"
                default: status = "今日快门已使用，作品正在处理。"
                }
                return
            }
            guard try await storage.hasCapacityForCapture() else {
                isReady = false
                status = "存储空间不足，今日快门仍可使用。"
                return
            }
            #if DEBUG
            CameraDebugTrace.record("prepare no shutter; preflight next")
            #endif
            #if DEBUG
            if previewOnlyForTests || ProcessInfo.processInfo.arguments.contains("-debugCameraPreview") {
                let caps = CameraCapabilities(
                    position: .back,
                    minDisplayZoom: 0.5,
                    maxDisplayZoom: 6.0,
                    displayScaleDivisor: 2.0,
                    zoomPresets: [
                        CameraZoomPreset(displayFactor: 0.5, isOptical: true),
                        CameraZoomPreset(displayFactor: 1.0, isOptical: true),
                        CameraZoomPreset(displayFactor: 2.0, isOptical: true),
                        CameraZoomPreset(displayFactor: 3.0, isOptical: true)
                    ],
                    supportedFlashModes: [.auto, .on, .off],
                    minEV: -2.0,
                    maxEV: 2.0,
                    minISO: 50,
                    maxISO: 1600,
                    minExposureSeconds: 1.0 / 2000.0,
                    maxExposureSeconds: 0.5,
                    supportsManualFocus: true,
                    supportsManualWhiteBalance: true,
                    supportsManualExposure: true,
                    supportsFrontCamera: true
                )
                capabilities = caps
                controls.resetForCameraSwitch(capabilities: caps)
                zoomFactor = controls.zoomDisplayFactor
                maximumZoomFactor = caps.maxDisplayZoom
                isReady = true
                permissionDenied = false
                status = captureGuidance()
                return
            }
            #endif
            try await camera.preflight()
            guard lifecycleVersion == cameraLifecycleVersion else {
                camera.stop()
                return
            }
            #if DEBUG
            CameraDebugTrace.record("preflight completed")
            #endif
            let caps = await camera.capabilities()
            guard lifecycleVersion == cameraLifecycleVersion else {
                camera.stop()
                return
            }
            capabilities = caps
            controls.resetForCameraSwitch(capabilities: caps)
            zoomFactor = controls.zoomDisplayFactor
            maximumZoomFactor = caps.maxDisplayZoom
            camera.setZoom(displayFactor: zoomFactor)
            camera.setFlash(controls.flashMode.avMode)
            camera.setLiveFilmPreset(controls.filmPreset)
            flashEnabled = controls.flashMode == .on
            isReady = true
            permissionDenied = false
            status = captureGuidance()
            if controls.levelEnabled {
                motionLevel.start()
            }
            momentService.startSamplingIfNeeded()
        } catch CameraError.permissionDenied {
            #if DEBUG
            CameraDebugTrace.record("prepare permission denied")
            #endif
            isReady = false
            permissionDenied = true
            status = "请在设置中允许使用相机。"
        } catch {
            #if DEBUG
            CameraDebugTrace.record("prepare failed type=\(String(describing: type(of: error)))")
            #endif
            isReady = false
            status = "暂时无法确认今日快门状态，无法拍摄。"
        }
    }

    func triggerShutter() {
        guard isReady, !isCapturing, !isSwitchingCamera else { return }
        if countdownRemaining != nil {
            cancelCountdown()
            return
        }
        guard controls.timerOption != .off else {
            Task { await capture() }
            return
        }
        let seconds = controls.timerOption.rawValue
        countdownRemaining = seconds
        countdownTask = Task { [weak self] in
            guard let self else { return }
            var remaining = seconds
            while remaining > 0 {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
                remaining -= 1
                if remaining > 0 {
                    self.countdownRemaining = remaining
                }
            }
            self.countdownRemaining = nil
            self.countdownTask = nil
            if !Task.isCancelled {
                await self.capture()
            }
        }
    }

    func cancelCountdown() {
        countdownTask?.cancel()
        countdownTask = nil
        countdownRemaining = nil
    }

    func handleDisappearOrBackground() {
        #if DEBUG
        CameraDebugTrace.record("camera view disappeared or backgrounded")
        #endif
        cancelCountdown()
        cameraLifecycleVersion += 1
        isReady = false
        motionLevel.stop()
        momentService.stopSampling()
        camera.stop()
    }

    func invalidateAfterDebugReset() {
        cancelCountdown()
        cameraLifecycleVersion += 1
        isReady = false
        todayState = nil
        imageData = nil
        instantDevelopStartAt = nil
        status = "正在重新配置相机…"
        camera.stop()
        #if DEBUG
        CameraDebugTrace.record("camera state invalidated after debug reset")
        #endif
    }

    func capture() async {
        #if DEBUG
        CameraDebugTrace.record("capture begin ready=\(isReady) state=\(todayState?.rawValue ?? "none")")
        #endif
        guard !isCapturing, !isSwitchingCamera else { return }
        isCapturing = true
        status = "正在收藏这一刻…"
        defer { isCapturing = false }
        var claimedDayKey: String?
        do {
            guard try await storage.hasCapacityForCapture() else {
                status = "存储空间不足，今日快门仍可使用。"
                return
            }
            let preDayKey = DayKeyProvider().key(for: clock.now)
            let preRevealAt = revealDate(after: clock.now)
            let hasPendingPersonalWork = (try? acrossTime.activePendingWork(todayKey: preDayKey)) != nil
            let isTogetherCapture = !hasPendingPersonalWork && TogetherCoordinator.shared.isPaired
            if isTogetherCapture && !TogetherCoordinator.shared.isCaptureFormatLocked {
                do {
                    try await TogetherCoordinator.shared.lockCaptureFormatForFirstShotIfNeeded()
                } catch {
                    status = "等待共同灵感与摄影形式同步，快门尚未使用。"
                    return
                }
            }
            let effectiveFormatStr = isTogetherCapture
                ? TogetherCoordinator.shared.effectiveCaptureFormat.wireCaptureFormat
                : captureFormat.rawValue
            let frozenTogetherSnapshot: CaptureContextSnapshot? = isTogetherCapture
                ? TogetherCoordinator.shared.makeCaptureContextSnapshot(
                    dayKey: preDayKey,
                    captureFormat: effectiveFormatStr,
                    capturedAt: clock.now,
                    personalRevealAt: preRevealAt
                )
                : nil
            if isTogetherCapture && frozenTogetherSnapshot == nil {
                status = "请先确认今日共同灵感，快门尚未使用。"
                return
            }
            let (claim, data) = try await gate.capture(using: camera)
            #if DEBUG
            CameraDebugTrace.record("capture received day=\(claim.dayKey)")
            #endif
            claimedDayKey = claim.dayKey
            let saved = try await storage.save(data: data)
            let revealAt = revealDate(after: claim.consumedAt)
            let archiveNumber = (try? artworks.nextArchiveNumber()) ?? 1
            let filmName = controls.filmPreset == .original ? nil : controls.filmPreset.title
            let snapshot = momentService.captureSnapshot(
                capturedAt: claim.consumedAt,
                cameraPosition: controls.cameraPosition,
                photoData: data,
                filmName: filmName,
                archiveNumber: archiveNumber
            )
            let artwork = Artwork(dayKey: claim.dayKey, originalName: saved.originalName,
                                  thumbnailName: saved.thumbnailName, capturedAt: claim.consumedAt,
                                  revealAt: revealAt, archiveNumber: archiveNumber)
            var snapshotMetadata = snapshot.metadata
            if let paperName = controls.filmPreset.filmProfile?.paperTemplate?.templateKind.displayName {
                var filmMeta = snapshotMetadata.filmMetadata ?? FilmArchiveMetadata()
                filmMeta.paperTemplateName = paperName
                snapshotMetadata.filmMetadata = filmMeta
            }
            artwork.momentData = try? JSONEncoder().encode(snapshotMetadata)
            var selectedAdjustments = controls.filmPreset.adjustments
            let hasNativePaper = controls.filmPreset.filmProfile?.paperTemplate != nil
            let paperSnap = AutoPaperPreferences.snapshot(filmHasNativePaper: hasNativePaper)
            selectedAdjustments.paperMode = paperSnap.paperMode.rawValue
            selectedAdjustments.autoPaperEnabled = paperSnap.autoPaperEnabled
            if let tplId = paperSnap.paperTemplateId {
                selectedAdjustments.autoPaperTemplateID = tplId
                if selectedAdjustments.paperProfileID == nil {
                    selectedAdjustments.paperProfileID = tplId
                }
            }
            if let filmID = selectedAdjustments.filmProfileID {
                let seedValue = UInt64.random(in: 1...UInt64(Int64.max))
                selectedAdjustments.filmSeed = seedValue
                if TemperatureResponseProfile.isSupportedPolaroid(filmID) {
                    let mode = SeasonalDevelopmentMode.from(raw: UserDefaults.standard.string(forKey: "seasonalDevelopmentMode"))
                    let reading = TemperatureProvider.shared.resolveTemperature(
                        mode: mode,
                        now: claim.consumedAt,
                        timeZone: .current,
                        location: snapshot.temporaryLocation
                    )
                    selectedAdjustments.developmentSnapshot = TemperatureDevelopmentEngine.resolve(
                        filmStockID: filmID,
                        mode: mode,
                        temperatureCelsius: reading.celsius,
                        temperatureSource: reading.source,
                        capturedAt: claim.consumedAt,
                        timezoneIdentifier: TimeZone.current.identifier,
                        developmentSeed: Int64(bitPattern: seedValue)
                    )
                }
            }
            if selectedAdjustments != ImageAdjustments() {
                artwork.adjustmentsData = try? JSONEncoder().encode(selectedAdjustments)
            }

            // Across Time handling (Day 1 or Day 2)
            var finalDisplayData: Data? = nil
            var effectiveRevealAt = revealAt
            if !isTogetherCapture, var pendingWork = activeAcrossTimeWork, pendingWork.state == .readyForSecond, let firstCap = pendingWork.firstCapture {
                let secondSeed = selectedAdjustments.filmSeed ?? UInt64.random(in: 1...UInt64(Int64.max))
                let secondCap = CaptureRecordSnapshot(
                    captureID: UUID().uuidString,
                    workID: pendingWork.workID,
                    frameIndex: 2,
                    capturedAt: claim.consumedAt,
                    effectiveDayID: claim.dayKey,
                    timeZoneIdentifier: TimeZone.current.identifier,
                    sourceImageName: saved.originalName,
                    thumbnailName: saved.thumbnailName,
                    revealAt: revealAt,
                    momentData: artwork.momentData,
                    developmentSnapshot: selectedAdjustments.developmentSnapshot,
                    filmProfileID: selectedAdjustments.filmProfileID,
                    paperProfileID: selectedAdjustments.paperProfileID,
                    filmSeed: secondSeed
                )
                pendingWork.secondCapture = secondCap
                pendingWork.secondCaptureDate = claim.dayKey
                pendingWork.state = .compositing
                pendingWork.updatedAt = claim.consumedAt
                try? acrossTime.save(work: pendingWork)

                if let firstBytes = try? await storage.image(named: firstCap.sourceImageName, thumbnail: false) {
                    let profile = controls.filmPreset.filmProfile
                    let composedData: Data?
                    if pendingWork.format == .halfFrame {
                        composedData = try? HalfFrameRenderer.render(
                            firstData: firstBytes,
                            secondData: data,
                            profile: profile,
                            firstSeed: firstCap.filmSeed ?? 1,
                            secondSeed: secondSeed,
                            firstSeasonalParams: firstCap.developmentSnapshot?.resolvedRenderParameters,
                            secondSeasonalParams: selectedAdjustments.developmentSnapshot?.resolvedRenderParameters,
                            firstDateLabel: Self.shortMonthDay(firstCap.capturedAt),
                            secondDateLabel: Self.shortMonthDay(claim.consumedAt),
                            isFullResolution: true
                        )
                    } else {
                        composedData = try? DoubleExposureRenderer.render(
                            firstData: firstBytes,
                            secondData: data,
                            profile: profile,
                            seed: secondSeed,
                            blendMode: pendingWork.blendMode,
                            seasonalParams: selectedAdjustments.developmentSnapshot?.resolvedRenderParameters,
                            isFullResolution: true
                        )
                    }
                    if let composedData, let savedFinal = try? await storage.save(data: composedData) {
                        artwork.originalName = savedFinal.originalName
                        artwork.thumbnailName = savedFinal.thumbnailName
                        artwork.workID = pendingWork.workID
                        artwork.frameIndex = 2
                        effectiveRevealAt = max(firstCap.revealAt, revealAt)
                        artwork.revealAt = effectiveRevealAt
                        pendingWork.finalImageName = savedFinal.originalName
                        pendingWork.finalThumbnailName = savedFinal.thumbnailName
                        pendingWork.finalRevealAt = effectiveRevealAt
                        pendingWork.finalDevelopmentSnapshot = selectedAdjustments.developmentSnapshot
                        pendingWork.state = .completed
                        pendingWork.updatedAt = claim.consumedAt
                        try? acrossTime.save(work: pendingWork)
                        finalDisplayData = composedData
                        UserDefaults.standard.set(CaptureFormat.single.rawValue, forKey: "selectedCaptureFormat")
                    } else {
                        pendingWork.state = .recoverableError
                        pendingWork.recoveryStage = "compositing"
                        try? acrossTime.save(work: pendingWork)
                    }
                }
            } else if !isTogetherCapture && captureFormat.isAcrossTime {
                let workID = UUID().uuidString
                let firstCap = CaptureRecordSnapshot(
                    captureID: UUID().uuidString,
                    workID: workID,
                    frameIndex: 1,
                    capturedAt: claim.consumedAt,
                    effectiveDayID: claim.dayKey,
                    timeZoneIdentifier: TimeZone.current.identifier,
                    sourceImageName: saved.originalName,
                    thumbnailName: saved.thumbnailName,
                    revealAt: revealAt,
                    momentData: artwork.momentData,
                    developmentSnapshot: selectedAdjustments.developmentSnapshot,
                    filmProfileID: selectedAdjustments.filmProfileID,
                    paperProfileID: selectedAdjustments.paperProfileID,
                    filmSeed: selectedAdjustments.filmSeed
                )
                let mode = inspiration?.preferredMode ?? .serendipity
                let work = AcrossTimeWork(
                    workID: workID,
                    format: captureFormat,
                    state: .waitingForSecond,
                    createdAt: claim.consumedAt,
                    updatedAt: claim.consumedAt,
                    firstCapture: firstCap,
                    secondCapture: nil,
                    firstCaptureDate: claim.dayKey,
                    secondCaptureDate: nil,
                    earliestSecondCaptureDate: AcrossTimeCoordinator.nextDayKey(after: claim.dayKey),
                    intervalType: .nextDay,
                    pairedPromptSnapshot: pairedSelection?.selected,
                    inspirationModeRaw: mode.rawValue,
                    filmProfileID: selectedAdjustments.filmProfileID,
                    paperProfileID: selectedAdjustments.paperProfileID,
                    filmSeed: selectedAdjustments.filmSeed
                )
                artwork.workID = workID
                artwork.frameIndex = 1
                try? acrossTime.save(work: work)
                activeAcrossTimeWork = work

                if captureFormat == .halfFrame {
                    finalDisplayData = try? HalfFrameRenderer.render(
                        firstData: data,
                        secondData: nil,
                        profile: controls.filmPreset.filmProfile,
                        firstSeed: selectedAdjustments.filmSeed ?? 1,
                        secondSeed: 1,
                        firstSeasonalParams: selectedAdjustments.developmentSnapshot?.resolvedRenderParameters,
                        secondSeasonalParams: nil,
                        firstDateLabel: Self.shortMonthDay(claim.consumedAt),
                        secondDateLabel: "NEXT FRAME",
                        isFullResolution: false
                    )
                }
            }

            let personalPrompt = try? inspiration?.today()
            let finalSnapshot: CaptureContextSnapshot = frozenTogetherSnapshot ?? CaptureContextSnapshot(
                schemaVersion: 1,
                dayKey: claim.dayKey,
                scope: "personal",
                promptId: personalPrompt?.selectedPrompt?.id ?? personalPrompt?.promptID ?? "personal",
                promptTitle: personalPrompt?.mode == .freestyle ? "无题" : (personalPrompt?.title ?? "今日作品"),
                englishTitle: personalPrompt?.selectedPrompt?.englishTitle,
                promptType: personalPrompt?.selectedPrompt?.themeType.rawValue ?? "poetry",
                catalogVersion: "1",
                visualSeed: 0,
                firstPrompt: nil,
                secondPrompt: nil,
                colorHexA: personalPrompt?.selectedPrompt?.visual?.colors?.first,
                colorHexB: personalPrompt?.selectedPrompt?.visual?.colors?.dropFirst().first,
                captureFormat: captureFormat.rawValue,
                captureSchedule: captureFormat.isAcrossTime ? "acrossDays" : "sameDay",
                inspirationMode: personalPrompt?.mode.rawValue ?? "serendipity",
                pairingId: nil,
                sessionId: nil,
                assignmentIndex: nil,
                assignedPrompt: nil,
                assignedColor: nil,
                frameIndex: artwork.frameIndex,
                exposureIndex: artwork.frameIndex,
                capturedAt: claim.consumedAt,
                personalRevealAt: effectiveRevealAt
            )
            artwork.captureContextData = try? JSONEncoder().encode(finalSnapshot)

            try artworks.insert(artwork)
            var backgroundTogetherStorage: PhotoStorageService? = nil
            if let tsSnap = frozenTogetherSnapshot,
               let sid = tsSnap.sessionId,
               let pid = tsSnap.pairingId {
                let delay = max(0, Int(effectiveRevealAt.timeIntervalSince(claim.consumedAt)))
                let renderMeta = TogetherPhotoRenderMeta.from(
                    adjustments: selectedAdjustments,
                    filmPresetId: FilmProfileCatalog.canonicalFilmId(selectedAdjustments.filmProfileID ?? controls.filmPreset.id)
                ).encodeCompactJSON()
                TogetherCoordinator.shared.stageLocalTogetherCapture(
                    sessionId: sid,
                    pairingId: pid,
                    assignmentIndex: tsSnap.assignmentIndex,
                    captureFormat: tsSnap.captureFormat,
                    localCaptureId: claim.dayKey,
                    originalImageName: saved.originalName,
                    revealDelaySeconds: delay,
                    renderMeta: renderMeta
                )
                backgroundTogetherStorage = storage
            }
            if let loc = snapshot.temporaryLocation {
                momentService.enrichAsynchronously(
                    artwork: artwork,
                    initialMetadata: snapshot.metadata,
                    location: loc,
                    artworks: artworks
                )
            }
            let pending = clock.now < effectiveRevealAt
            try gate.markSaved(dayKey: claim.dayKey, pendingReveal: pending)
            if pending {
                todayState = .pendingReveal
                imageData = nil
                instantDevelopStartAt = nil
                status = "作品将在今日 \(timeText(for: effectiveRevealAt)) 显影。"
                if UserDefaults.standard.bool(forKey: "notifyReveal") {
                    let center = UNUserNotificationCenter.current()
                    let content = UNMutableNotificationContent()
                    content.title = "今日灵光已显影"
                    content.body = "你的作品已经可以查看。"
                    let interval = max(effectiveRevealAt.timeIntervalSince(clock.now), 1)
                    let request = UNNotificationRequest(identifier: "reveal-\(claim.dayKey)", content: content,
                                                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false))
                    try? await center.add(request)
                }
            } else {
                todayState = .revealed
                if let finalDisplayData {
                    imageData = finalDisplayData
                    instantDevelopStartAt = clock.now
                } else if isTogetherCapture {
                    // Skip heavy full-film rendering before returning to Home on Together capture.
                    imageData = nil
                } else if selectedAdjustments.filmProfileID != nil {
                    imageData = (try? await processing.render(original: data, adjustments: selectedAdjustments)) ?? data
                    instantDevelopStartAt = clock.now
                } else if selectedAdjustments != ImageAdjustments() {
                    let preview = try? await processing.previewSource(from: data)
                    imageData = (try? await processing.render(original: preview ?? data, adjustments: selectedAdjustments)) ?? data
                } else {
                    imageData = data
                }
                status = "今日灵光已收藏。"
            }
            let chromaDayKey = claim.dayKey
            let chromaContext = acrossTime.context
            let chromaStorage = storage
            let chromaProcessing = processing
            Task.detached(priority: .utility) {
                _ = await ChromaCoordinator.shared.analyzeArtworkIfNeeded(
                    dayKey: chromaDayKey,
                    context: chromaContext,
                    storage: chromaStorage,
                    processing: chromaProcessing
                )
            }
            isReady = false
            motionLevel.stop()
            camera.stop()
            captureCompleted = true
            if let backgroundTogetherStorage {
                TogetherCoordinator.shared.kickoffBackgroundTogetherSync(storage: backgroundTogetherStorage)
            }
        } catch {
            #if DEBUG
            CameraDebugTrace.record("capture failed type=\(String(describing: type(of: error)))")
            #endif
            status = (error as? LocalizedError)?.errorDescription ?? "快门已按下，但作品未能成功保存。"
            let key = claimedDayKey ?? DayKeyProvider().key(for: clock.now)
            if (try? gate.record(for: key)) != nil {
                isReady = false
                imageData = nil
                todayState = .failedConsumed
                if claimedDayKey != nil {
                    try? gate.markFailed(dayKey: key, reason: "saveOrProcessing")
                }
                motionLevel.stop()
                camera.stop()
            }
            if case ShutterError.captureFailed = error {
                isReady = false
                motionLevel.stop()
                camera.stop()
            }
        }
    }

    func toggleFlash() {
        cycleFlash()
    }

    func cycleFlash() {
        let modes = capabilities.supportedFlashModes
        guard !modes.isEmpty else { return }
        if let index = modes.firstIndex(of: controls.flashMode) {
            controls.flashMode = modes[(index + 1) % modes.count]
        } else {
            controls.flashMode = modes[0]
        }
        flashEnabled = controls.flashMode == .on
        camera.setFlash(controls.flashMode.avMode)
    }

    func toggleGrid() {
        controls.gridEnabled.toggle()
        UserDefaults.standard.set(controls.gridEnabled, forKey: "cameraGridEnabled")
    }

    func toggleLevel() {
        controls.levelEnabled.toggle()
        if controls.levelEnabled && isReady {
            motionLevel.start()
        } else {
            motionLevel.stop()
        }
    }

    func togglePanel(_ panel: CameraParameterPanel) {
        controls.activePanel = (controls.activePanel == panel) ? nil : panel
    }

    func selectAdvancedTool(_ tool: CameraAdvancedTool) {
        controls.activeAdvancedTool = tool
    }

    func setZoom(_ factor: CGFloat) {
        guard isReady else { return }
        let clamped = capabilities.clampedDisplayZoom(factor)
        zoomFactor = clamped
        controls.zoomDisplayFactor = clamped
        camera.setZoom(displayFactor: clamped)
    }

    func focus(at devicePoint: CGPoint, lock: Bool) {
        guard isReady else { return }
        if lock {
            controls.isAutoExposure = true
            controls.isAutoFocus = true
            controls.aeAfLocked = true
        } else {
            controls.aeAfLocked = false
        }
        camera.focus(at: devicePoint, lock: lock)
    }

    func unlockAEAF() {
        controls.aeAfLocked = false
        camera.unlockAEAF()
    }

    func setExposureBias(_ bias: Float) {
        guard isReady else { return }
        let clamped = min(max(bias, capabilities.minEV), capabilities.maxEV)
        controls.isAutoExposure = true
        controls.aeAfLocked = false
        controls.evBias = clamped
        camera.setExposureBias(clamped)
    }

    func setFilmPreset(_ preset: CameraFilmPreset) {
        controls.filmPreset = preset
        CameraFilmPreset.save(preset)
        camera.setLiveFilmPreset(preset)
    }

    func setWhiteBalance(kelvin: Float?) {
        guard isReady else { return }
        if let kelvin {
            guard capabilities.supportsManualWhiteBalance else { return }
            let clamped = min(max(kelvin, 2500), 8000)
            if !controls.isAutoWhiteBalance && abs(controls.whiteBalanceKelvin - clamped) < 1 {
                return
            }
            controls.isAutoWhiteBalance = false
            controls.whiteBalanceKelvin = clamped
            camera.setWhiteBalance(kelvin: clamped)
        } else {
            if controls.isAutoWhiteBalance { return }
            controls.isAutoWhiteBalance = true
            camera.setWhiteBalance(kelvin: nil)
        }
    }

    func setManualExposure(iso: Float?, durationSeconds: Double?) {
        guard isReady else { return }
        if iso == nil && durationSeconds == nil {
            controls.isAutoExposure = true
            camera.setManualExposure(iso: nil, durationSeconds: nil)
            return
        }
        let targetISO = min(max(iso ?? controls.iso, capabilities.minISO), capabilities.maxISO)
        let targetSec = min(max(durationSeconds ?? controls.exposureDurationSeconds, capabilities.minExposureSeconds), capabilities.maxExposureSeconds)
        controls.isAutoExposure = false
        controls.aeAfLocked = false
        controls.iso = targetISO
        controls.exposureDurationSeconds = targetSec
        camera.setManualExposure(iso: targetISO, durationSeconds: targetSec)
    }

    func setManualFocus(lensPosition: Float?) {
        guard isReady else { return }
        if let lensPosition, capabilities.supportsManualFocus {
            let clamped = min(max(lensPosition, 0.0), 1.0)
            controls.isAutoFocus = false
            controls.aeAfLocked = false
            controls.lensPosition = clamped
            camera.setManualFocus(lensPosition: clamped)
        } else {
            controls.isAutoFocus = true
            camera.setManualFocus(lensPosition: nil)
        }
    }

    func setTimer(_ option: CameraTimerOption) {
        controls.timerOption = option
    }

    func switchCamera() async {
        guard isReady, !isCapturing, !isSwitchingCamera, capabilities.supportsFrontCamera else { return }
        isSwitchingCamera = true
        defer { isSwitchingCamera = false }
        let target: AVCaptureDevice.Position = (controls.cameraPosition == .back) ? .front : .back
        do {
            let newCaps = try await camera.switchCamera(to: target)
            capabilities = newCaps
            controls.resetForCameraSwitch(capabilities: newCaps)
            zoomFactor = controls.zoomDisplayFactor
            maximumZoomFactor = newCaps.maxDisplayZoom
            flashEnabled = controls.flashMode == .on
            camera.setZoom(displayFactor: zoomFactor)
            camera.setFlash(controls.flashMode.avMode)
            // Keep the transition cover until the new input replaces the last preview frame.
            try? await Task.sleep(for: .milliseconds(180))
        } catch {
            // Keep existing camera state if switch fails
        }
    }

    private func revealDate(after capturedAt: Date) -> Date {
        guard UserDefaults.standard.bool(forKey: "delayReveal") else { return capturedAt }
        let hour = UserDefaults.standard.object(forKey: "revealHour") as? Int ?? 20
        let minute = UserDefaults.standard.object(forKey: "revealMinute") as? Int ?? 0
        let calendar = Calendar.current
        guard let date = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: capturedAt), date > capturedAt else {
            return capturedAt
        }
        return date
    }

    private func captureGuidance() -> String {
        if let daily = try? inspiration?.today(), daily.mode == .choice, daily.selectedPrompt == nil {
            return "请先在灵光页确认一个命题，取景不会消耗今日快门。"
        }
        guard UserDefaults.standard.bool(forKey: "delayReveal") else {
            return "今日只有一次快门，请认真构图。"
        }
        let now = clock.now
        let revealAt = revealDate(after: now)
        let hour = UserDefaults.standard.object(forKey: "revealHour") as? Int ?? 20
        let minute = UserDefaults.standard.object(forKey: "revealMinute") as? Int ?? 0
        let scheduledTime = String(format: "%02d:%02d", hour, minute)
        if revealAt > now {
            return "今日只有一次快门。拍摄后将于今日 \(scheduledTime) 显影。"
        }
        return "今日只有一次快门。已过 \(scheduledTime)，拍摄后将立即显影。"
    }

    private func timeText(for date: Date) -> String {
        let components = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", components.hour ?? 0, components.minute ?? 0)
    }

    private func loadTodayArtwork(_ artwork: Artwork) async {
        do {
            let original = try await storage.image(named: artwork.originalName)
            let preview = try await processing.previewSource(from: original)
            let adjustments = artwork.adjustmentsData.flatMap { try? JSONDecoder().decode(ImageAdjustments.self, from: $0) }
                ?? ImageAdjustments()
            imageData = adjustments == ImageAdjustments()
                ? preview : try await processing.render(original: preview, adjustments: adjustments)
            status = "今日灵光已显影。"
        } catch {
            imageData = nil
            status = "今日快门已使用，但作品暂时无法读取。"
        }
    }

    private static func shortMonthDay(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MMM d"
        return f.string(from: date).uppercased()
    }
}

#if DEBUG
enum CameraDebugTrace {
    private static let queue = DispatchQueue(label: "luminous.debug.camera.trace")

    static func record(_ event: String) {
        queue.async {
            guard let directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return }
            let url = directory.appendingPathComponent("camera-debug-trace.txt")
            let timestamp = String(format: "%.3f", ProcessInfo.processInfo.systemUptime)
            let line = Data("\(timestamp) \(event)\n".utf8)
            var data = (try? Data(contentsOf: url)) ?? Data()
            if data.count > 64 * 1_024 { data = Data() }
            data.append(line)
            try? data.write(to: url, options: .atomic)
        }
    }
}
#endif
