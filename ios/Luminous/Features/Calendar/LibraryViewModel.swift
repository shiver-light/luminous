import Foundation
import Observation
import SwiftData
import Photos

struct YearMonth: Hashable, Comparable {
    let year: Int
    let month: Int

    init(year: Int, month: Int) {
        self.year = year
        self.month = month
    }

    init(date: Date, calendar: Calendar) {
        year = calendar.component(.year, from: date)
        month = calendar.component(.month, from: date)
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.year == rhs.year ? lhs.month < rhs.month : lhs.year < rhs.year
    }
}

struct CalendarMonthNavigation {
    private let clock: any Clock
    private let calendarProvider: () -> Calendar
    private var followsCurrentMonth = true
    private(set) var selected: YearMonth
    private(set) var pickerYear: Int

    init(clock: any Clock = SystemClock(), calendarProvider: @escaping () -> Calendar = { .current }) {
        self.clock = clock
        self.calendarProvider = calendarProvider
        let current = YearMonth(date: clock.now, calendar: calendarProvider())
        selected = current
        pickerYear = current.year
    }

    var calendar: Calendar { calendarProvider() }
    var now: Date { clock.now }
    var current: YearMonth { YearMonth(date: clock.now, calendar: calendar) }
    var isCurrentMonth: Bool { selected == current }
    var canAdvance: Bool { selected < current }
    var canAdvancePickerYear: Bool { pickerYear < current.year }
    var yearPageStart: Int { ((pickerYear - 1) / 12) * 12 + 1 }

    var selectedDate: Date {
        calendar.date(from: DateComponents(year: selected.year, month: selected.month, day: 1, hour: 12))!
    }

    mutating func shift(_ amount: Int) -> Bool {
        guard let date = calendar.date(byAdding: .month, value: amount, to: selectedDate) else { return false }
        let target = YearMonth(date: date, calendar: calendar)
        guard target.year >= 1, target <= current else { return false }
        selected = target
        pickerYear = target.year
        followsCurrentMonth = target == current
        return true
    }

    mutating func selectYear(_ year: Int) -> Bool {
        guard (1...current.year).contains(year) else { return false }
        pickerYear = year
        return true
    }

    mutating func stepPickerYear(_ amount: Int) -> Bool {
        selectYear(pickerYear + amount)
    }

    mutating func stepYearPage(_ amount: Int) -> Bool {
        let year = yearPageStart + amount * 12
        guard year >= 1, year <= current.year else { return false }
        pickerYear = year
        return true
    }

    mutating func selectMonth(_ month: Int) -> Bool {
        guard (1...12).contains(month) else { return false }
        let target = YearMonth(year: pickerYear, month: month)
        guard target <= current else { return false }
        selected = target
        followsCurrentMonth = target == current
        return true
    }

    mutating func returnToCurrentMonth() {
        selected = current
        pickerYear = current.year
        followsCurrentMonth = true
    }

    mutating func syncWithClock() {
        if followsCurrentMonth || selected > current {
            returnToCurrentMonth()
        } else if pickerYear > current.year {
            pickerYear = current.year
        }
    }
}

struct MonthLayout {
    let calendar: Calendar
    let monthStart: Date

    init(containing date: Date, calendar: Calendar = .current) {
        self.calendar = calendar
        monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: date))!
    }

    var dayCount: Int { calendar.range(of: .day, in: .month, for: monthStart)!.count }
    var leadingBlankCount: Int {
        (calendar.component(.weekday, from: monthStart) - calendar.firstWeekday + 7) % 7
    }
    var weekdaySymbols: [String] {
        (0..<7).map { calendar.veryShortStandaloneWeekdaySymbols[(calendar.firstWeekday - 1 + $0) % 7] }
    }
    func date(for day: Int) -> Date? {
        guard (1...dayCount).contains(day) else { return nil }
        return calendar.date(byAdding: .day, value: day - 1, to: monthStart)
    }
}

struct CalendarEntry {
    let dayKey: String
    let state: ShutterState
    let thumbnail: Data?
    var isUnfinishedAcrossTime: Bool = false
    var chroma: ChromaSignature? = nil
}

private struct PhotoEditHistory {
    let initial: ImageAdjustments
    private(set) var current: ImageAdjustments
    private var undoStack: [ImageAdjustments] = []
    private var redoStack: [ImageAdjustments] = []
    private var continuousStart: ImageAdjustments?

    init(_ initial: ImageAdjustments) {
        self.initial = initial
        current = initial
    }

    var canUndo: Bool { !undoStack.isEmpty || (continuousStart != nil && continuousStart != current) }
    var canRedo: Bool { !redoStack.isEmpty }
    var isChangingContinuously: Bool { continuousStart != nil }

    mutating func record(_ next: ImageAdjustments) {
        endContinuousChange()
        guard next != current else { return }
        undoStack.append(current)
        current = next
        redoStack.removeAll()
    }

    mutating func beginContinuousChange() {
        if continuousStart == nil { continuousStart = current }
    }

    mutating func updateContinuousChange(_ next: ImageAdjustments) {
        current = next
    }

    mutating func endContinuousChange() {
        guard let start = continuousStart else { return }
        if start != current {
            undoStack.append(start)
            redoStack.removeAll()
        }
        continuousStart = nil
    }

    mutating func undo() {
        endContinuousChange()
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(current)
        current = previous
    }

    mutating func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(current)
        current = next
    }
}

@MainActor @Observable
final class LibraryViewModel {
    private let gate: ShutterGate
    private let artworks: ArtworkRepository
    private let storage: PhotoStorageService
    private let processing = ImageProcessingService()
    private let clock: any Clock
    private let context: ModelContext
    private let inspiration: PromptService
    private let coordinator: AcrossTimeCoordinator
    private struct ThumbnailCacheKey: Hashable {
        let cacheVersion: Int = 2
        let dayKey: String
        let originalName: String
        let adjustmentsData: Data?
        let maxPixelSize: Int
    }

    private var visibleMonthPrefix: String
    private var previewSource: Data?
    private var previewVersion = 0
    private var refreshVersion = 0
    private var editHistory: PhotoEditHistory?
    private var thumbnailCache: [ThumbnailCacheKey: Data] = [:]

    var entries: [String: CalendarEntry] = [:]
    var acrossTimeWorksByDay: [String: AcrossTimeWork] = [:]
    var monthlyRepresentativeChroma: ChromaSignature?
    var monthlyColorDaysCount: Int = 0
    var yearChromaEntries: [String: ChromaSignature] = [:]
    var yearlyRepresentativeChroma: ChromaSignature?
    var yearlyColorDaysCount: Int = 0
    var selectedAcrossTimeWork: AcrossTimeWork?
    var selectedChroma: ChromaSignature?
    var selectedImage: Data?
    var selectedComposedFrames: [Data] = []
    var selectedComposedFrameLabels: [String] = []
    var selectedTogetherArchive: TogetherArchiveInfo? = nil
    var selectedPrompt = ""
    var selectedTheme: PhotoPrompt?
    var selectedTogetherContext: CaptureContextSnapshot?
    var selectedMode: InspirationMode = .serendipity
    var selectedArtwork: Artwork?
    var selectedMoment: MomentMetadata?
    var adjustments = ImageAdjustments()
    var errorMessage: String?
    var canUndo: Bool { editHistory?.canUndo ?? false }
    var canRedo: Bool { editHistory?.canRedo ?? false }

    init(container: ModelContainer, storage: PhotoStorageService, clock: any Clock = SystemClock(),
         inspiration: PromptService? = nil) {
        gate = ShutterGate(container: container, clock: clock)
        artworks = ArtworkRepository(context: container.mainContext)
        context = container.mainContext
        self.storage = storage
        self.clock = clock
        self.inspiration = inspiration ?? PromptService(context: container.mainContext, clock: clock)
        self.coordinator = AcrossTimeCoordinator(context: container.mainContext)
        visibleMonthPrefix = String(DayKeyProvider().key(for: clock.now).prefix(7))
    }

    func refresh(visibleMonth: Date? = nil) async {
        refreshVersion += 1
        let version = refreshVersion
        do {
            if let visibleMonth {
                visibleMonthPrefix = String(DayKeyProvider().key(for: visibleMonth).prefix(7))
            }
            var mapped: [String: CalendarEntry] = [:]
            let photos = Dictionary(uniqueKeysWithValues: try artworks.all().map { ($0.dayKey, $0) })
            let allWorks = (try? coordinator.fetchAllWorks()) ?? []
            var worksByID: [String: AcrossTimeWork] = [:]
            var worksByDay: [String: AcrossTimeWork] = [:]
            for w in allWorks {
                worksByID[w.workID] = w
                worksByDay[w.firstCaptureDate] = w
                if let secondDay = w.secondCaptureDate {
                    worksByDay[secondDay] = w
                }
            }
            for record in try gate.allRecords() {
                var state = record.state
                var thumbnail: Data?
                var isUnfinished = false
                var dayChroma: ChromaSignature?
                if let artwork = photos[record.dayKey], artwork.deletedAt == nil {
                    let linkedWork = artwork.workID.flatMap { worksByID[$0] } ?? worksByDay[record.dayKey]
                    let effectiveRevealAt = linkedWork?.finalRevealAt ?? artwork.revealAt
                    if let linkedWork, linkedWork.state.isPendingContinuation {
                        isUnfinished = true
                    }
                    if clock.now >= effectiveRevealAt {
                        if state == .pendingReveal {
                            try gate.markSaved(dayKey: record.dayKey, pendingReveal: false)
                            state = .revealed
                        }
                        if state == .revealed && record.dayKey.hasPrefix(visibleMonthPrefix) {
                            let targetPixelSize = 240
                            let thumbName = (linkedWork?.state == .completed ? (linkedWork?.finalThumbnailName ?? linkedWork?.finalImageName) : nil) ?? artwork.thumbnailName
                            let origName = (linkedWork?.state == .completed ? linkedWork?.finalImageName : nil) ?? artwork.originalName
                            let cacheKey = ThumbnailCacheKey(
                                dayKey: record.dayKey,
                                originalName: origName,
                                adjustmentsData: artwork.adjustmentsData,
                                maxPixelSize: targetPixelSize
                            )
                            if let cached = thumbnailCache[cacheKey] {
                                thumbnail = cached
                            } else if let source = try? await storage.image(named: thumbName, thumbnail: thumbName == artwork.thumbnailName) {
                                let savedAdjustments = artwork.adjustmentsData.flatMap {
                                    try? JSONDecoder().decode(ImageAdjustments.self, from: $0)
                                } ?? ImageAdjustments()
                                let rendered: Data
                                if linkedWork?.state != .completed && savedAdjustments != ImageAdjustments() {
                                    rendered = (try? await processing.renderCalendarThumbnail(
                                        original: source,
                                        adjustments: savedAdjustments,
                                        maxPixelSize: CGFloat(targetPixelSize)
                                    )) ?? source
                                } else {
                                    rendered = source
                                }
                                thumbnailCache[cacheKey] = rendered
                                thumbnail = rendered
                            }
                        }
                        if state == .revealed {
                            if linkedWork?.format == .halfFrame, linkedWork?.state == .completed {
                                if record.dayKey == linkedWork?.firstCaptureDate {
                                    dayChroma = linkedWork?.firstCapture?.chromaSignature ?? ChromaCoordinator.shared.signature(from: artwork.chromaData)
                                } else {
                                    dayChroma = linkedWork?.secondCapture?.chromaSignature ?? ChromaCoordinator.shared.signature(from: artwork.chromaData)
                                }
                            } else {
                                dayChroma = ChromaCoordinator.shared.signature(from: artwork.chromaData)
                            }
                        }
                    } else {
                        state = .pendingReveal
                    }
                }
                mapped[record.dayKey] = CalendarEntry(
                    dayKey: record.dayKey,
                    state: state,
                    thumbnail: thumbnail,
                    isUnfinishedAcrossTime: isUnfinished,
                    chroma: dayChroma
                )
            }
            guard !Task.isCancelled, version == refreshVersion else { return }
            entries = mapped
            acrossTimeWorksByDay = worksByDay
            let monthSigs = mapped.values
                .filter { $0.dayKey.hasPrefix(visibleMonthPrefix) && $0.state == .revealed }
                .compactMap(\.chroma)
            monthlyColorDaysCount = monthSigs.count
            monthlyRepresentativeChroma = ChromaAnalyzer.aggregate(signatures: monthSigs)
            errorMessage = nil

            let visibleRevealedKeys = mapped.values
                .filter { $0.dayKey.hasPrefix(visibleMonthPrefix) && $0.state == .revealed && $0.chroma == nil }
                .map(\.dayKey)
            if !visibleRevealedKeys.isEmpty {
                ChromaCoordinator.shared.scheduleBackfill(
                    context: context,
                    storage: storage,
                    processing: processing,
                    priorityDayKeys: visibleRevealedKeys
                )
            }
        } catch {
            if version == refreshVersion { errorMessage = "摄影日历暂时无法读取。" }
        }
    }

    func loadYearChroma(year: Int) async {
        let prefix = String(format: "%04d-", year)
        let todayKey = DayKeyProvider().key(for: clock.now)
        let allArtworks = (try? artworks.all()) ?? []
        let allWorks = (try? coordinator.fetchAllWorks()) ?? []
        let worksByID = Dictionary(uniqueKeysWithValues: allWorks.map { ($0.workID, $0) })

        var mapped: [String: ChromaSignature] = [:]
        for art in allArtworks where art.deletedAt == nil && art.dayKey.hasPrefix(prefix) && art.dayKey <= todayKey {
            let linkedWork = art.workID.flatMap { worksByID[$0] }
            let effectiveReveal = linkedWork?.finalRevealAt ?? art.revealAt
            guard clock.now >= effectiveReveal else { continue }
            let sig: ChromaSignature?
            if linkedWork?.format == .halfFrame, linkedWork?.state == .completed {
                sig = (art.dayKey == linkedWork?.firstCaptureDate)
                    ? (linkedWork?.firstCapture?.chromaSignature ?? ChromaCoordinator.shared.signature(from: art.chromaData))
                    : (linkedWork?.secondCapture?.chromaSignature ?? ChromaCoordinator.shared.signature(from: art.chromaData))
            } else {
                sig = ChromaCoordinator.shared.signature(from: art.chromaData)
            }
            if let sig, sig.analysisStatus == .completed {
                mapped[art.dayKey] = sig
            }
        }
        yearChromaEntries = mapped
        yearlyColorDaysCount = mapped.count
        yearlyRepresentativeChroma = ChromaAnalyzer.aggregate(signatures: Array(mapped.values))
    }

    func open(dayKey: String) async {
        previewVersion += 1
        let version = previewVersion
        selectedImage = nil
        selectedComposedFrames = []
        selectedComposedFrameLabels = []
        selectedTogetherArchive = nil
        selectedArtwork = nil
        selectedAcrossTimeWork = nil
        selectedChroma = nil
        selectedTheme = nil
        selectedTogetherContext = nil
        selectedMoment = nil
        previewSource = nil
        editHistory = nil
        do {
            guard let artwork = try artworks.record(for: dayKey),
                  artwork.deletedAt == nil else { return }
            let linkedWork = artwork.workID.flatMap { try? coordinator.work(forID: $0) }
                ?? (try? coordinator.work(forDayKey: dayKey))
            let effectiveRevealAt = linkedWork?.finalRevealAt ?? artwork.revealAt
            guard clock.now >= effectiveRevealAt else { return }
            selectedArtwork = artwork
            selectedAcrossTimeWork = linkedWork
            let prompt = try context.fetch(FetchDescriptor<DailyPrompt>(predicate: #Predicate { $0.dayKey == dayKey })).first
            selectedMode = prompt?.mode ?? .serendipity
            if let ctxData = artwork.captureContextData,
               let ctxSnap = try? JSONDecoder().decode(CaptureContextSnapshot.self, from: ctxData) {
                selectedPrompt = ctxSnap.promptTitle
                if ctxSnap.scope == "together" {
                    selectedTheme = nil
                    selectedTogetherContext = ctxSnap
                    if linkedWork == nil,
                       (ctxSnap.captureFormat == "halfFrame" || ctxSnap.captureFormat == "doubleExposure"),
                       TogetherArtworkComposer.manifest(forDayKey: dayKey) == nil {
                        if TogetherCoordinator.shared.togetherSession == nil {
                            await TogetherCoordinator.shared.loadOrCreateDayContext()
                        } else {
                            await TogetherCoordinator.shared.composeTogetherArtworkIfReady()
                        }
                    }
                } else {
                    selectedTheme = prompt?.selectedPrompt
                }
            } else if let paired = linkedWork?.pairedPromptSnapshot {
                selectedTheme = nil
                selectedPrompt = paired.title
            } else {
                selectedTheme = prompt?.selectedPrompt
                selectedPrompt = selectedMode == .freestyle ? "无题" : prompt?.title ?? "当日命题"
            }
            adjustments = (artwork.adjustmentsData.flatMap { try? JSONDecoder().decode(ImageAdjustments.self, from: $0) }) ?? ImageAdjustments()
            let togetherManifest = linkedWork == nil ? TogetherArtworkComposer.manifest(forDayKey: dayKey) : nil
            let composedName = (togetherManifest?.composedOriginalName.isEmpty == false) ? togetherManifest?.composedOriginalName : nil
            let imageNameToLoad = (linkedWork?.state == .completed ? linkedWork?.finalImageName : nil)
                ?? composedName
                ?? artwork.originalName
            let original = try await storage.image(named: imageNameToLoad)
            if let mData = artwork.momentData,
               let decoded = try? JSONDecoder().decode(MomentMetadata.self, from: mData) {
                selectedMoment = decoded
            } else {
                let exif = EXIFExtractor.extract(from: original)
                selectedMoment = MomentMetadata(
                    archiveNumber: artwork.archiveNumber,
                    capturedAt: artwork.capturedAt,
                    captureTimeSource: .artworkTimestamp,
                    timeZoneIdentifier: TimeZone.current.identifier,
                    cameraEXIF: exif,
                    filmMetadata: FilmArchiveMetadata(
                        capturedFilmName: nil,
                        currentFilmName: resolvedFilmName(from: adjustments)
                    )
                )
            }
            let source = try await processing.previewSource(from: original)
            guard version == previewVersion else { return }
            previewSource = source
            let isComposedTogether = TogetherCaptureMode.parse(togetherManifest?.captureFormat)?.isComposedFormat == true
            let rendered = (adjustments == ImageAdjustments() || isComposedTogether)
                ? source
                : try await processing.render(original: source, adjustments: adjustments)
            if version == previewVersion {
                selectedImage = rendered
                if linkedWork == nil,
                   let manifest = togetherManifest,
                   let raw1 = TogetherArtworkComposer.loadOriginalFrame(atPath: manifest.role01Path),
                   let raw2 = TogetherArtworkComposer.loadOriginalFrame(atPath: manifest.role02Path) {
                    let styled1 = await TogetherArtworkComposer.renderStyledFrame(
                        rawData: raw1,
                        metaJSON: manifest.role01RenderMeta,
                        processing: processing
                    )
                    let styled2 = await TogetherArtworkComposer.renderStyledFrame(
                        rawData: raw2,
                        metaJSON: manifest.role02RenderMeta,
                        processing: processing
                    )
                    if version == previewVersion {
                        if isComposedTogether {
                            selectedComposedFrames = [rendered, styled1, styled2]
                            selectedComposedFrameLabels = ["01 共同作品", "02 第一张原片", "03 第二张原片"]
                        } else {
                            let myId = TogetherCoordinator.shared.cachedUserId
                            let mineIsRole02 = (myId != nil && manifest.role02UserId == myId)
                            let myFrame = mineIsRole02 ? styled2 : styled1
                            let partnerFrame = mineIsRole02 ? styled1 : styled2
                            selectedComposedFrames = [myFrame, partnerFrame]
                            selectedComposedFrameLabels = ["01 / ME", "02 / YOU"]
                        }
                        selectedTogetherArchive = TogetherArchiveInfo.build(
                            manifest: manifest,
                            composedData: isComposedTogether ? rendered : nil,
                            role01Data: styled1,
                            role02Data: styled2
                        )
                    }
                }
            }
            if let existing = ChromaCoordinator.shared.signature(from: artwork.chromaData) {
                if version == previewVersion { selectedChroma = existing }
            } else if let analyzed = await ChromaCoordinator.shared.analyzeArtworkIfNeeded(
                dayKey: dayKey,
                context: context,
                storage: storage,
                processing: processing
            ), version == previewVersion {
                selectedChroma = analyzed
            }
        } catch {
            errorMessage = "作品暂时无法读取，原图可能已丢失。"
        }
    }

    @discardableResult func applyAdjustments() async -> Bool {
        guard let artwork = selectedArtwork else { return false }
        do {
            try artworks.updateAdjustments(artwork, data: JSONEncoder().encode(adjustments))
            await updatePreview()
            await refresh()
            return true
        } catch {
            errorMessage = "图像调整未能保存。"
            return false
        }
    }

    func beginEditing() {
        guard selectedArtwork != nil, editHistory == nil else { return }
        editHistory = PhotoEditHistory(adjustments)
        errorMessage = nil
    }

    func toggleFilm() {
        guard var history = editHistory else { return }
        var next = adjustments
        next.film.toggle()
        history.record(next)
        editHistory = history
        adjustments = next
    }

    func beginContinuousAdjustment() {
        guard var history = editHistory else { return }
        history.beginContinuousChange()
        editHistory = history
    }

    func setAdjustment(_ keyPath: WritableKeyPath<ImageAdjustments, Double>, to value: Double) {
        guard var history = editHistory else { return }
        var next = adjustments
        next[keyPath: keyPath] = value
        if history.isChangingContinuously {
            history.updateContinuousChange(next)
        } else {
            history.record(next)
        }
        editHistory = history
        adjustments = next
    }

    func endContinuousAdjustment() {
        guard var history = editHistory else { return }
        history.endContinuousChange()
        editHistory = history
    }

    func undoAdjustment() {
        guard var history = editHistory else { return }
        history.undo()
        editHistory = history
        adjustments = history.current
    }

    func redoAdjustment() {
        guard var history = editHistory else { return }
        history.redo()
        editHistory = history
        adjustments = history.current
    }

    func resetAdjustments() {
        guard var history = editHistory else { return }
        history.record(ImageAdjustments())
        editHistory = history
        adjustments = history.current
    }

    func cancelEditing() {
        guard let history = editHistory else { return }
        adjustments = history.initial
        editHistory = nil
    }

    func saveEditing() async -> Bool {
        guard var history = editHistory else { return false }
        history.endContinuousChange()
        editHistory = history
        guard await applyAdjustments() else { return false }
        editHistory = nil
        return true
    }

    func updatePreview() async {
        guard let source = previewSource else { return }
        previewVersion += 1
        let version = previewVersion
        let current = adjustments
        do {
            let data = current == ImageAdjustments() ? source : try await processing.render(original: source, adjustments: current)
            guard !Task.isCancelled, version == previewVersion else { return }
            selectedImage = data
            errorMessage = nil
        } catch is CancellationError {
            return
        } catch {
            if version == previewVersion { errorMessage = "作品预览暂时不可用。" }
        }
    }

    func preview(original: Bool) async {
        guard let source = previewSource else { return }
        previewVersion += 1
        let version = previewVersion
        do {
            let current = adjustments
            let data = original || current == ImageAdjustments()
                ? source : try await processing.render(original: source, adjustments: current)
            if version == previewVersion { selectedImage = data }
        } catch {
            if version == previewVersion { errorMessage = "作品预览暂时不可用。" }
        }
    }

    func export(original: Bool) async -> URL? {
        guard let artwork = selectedArtwork else { return nil }
        do {
            let imageNameToExport = (selectedAcrossTimeWork?.state == .completed ? selectedAcrossTimeWork?.finalImageName : nil) ?? artwork.originalName
            let source = try await storage.image(named: imageNameToExport)
            let data = (selectedAcrossTimeWork?.state == .completed || original || adjustments == ImageAdjustments())
                ? source : try await processing.render(original: source, adjustments: adjustments)
            let exportBaseName: String?
            if let work = selectedAcrossTimeWork, work.state == .completed {
                let d1 = work.firstCaptureDate.replacingOccurrences(of: "-", with: "")
                let d2 = (work.secondCaptureDate ?? artwork.dayKey).replacingOccurrences(of: "-", with: "")
                let prefix = work.format == .halfFrame ? "Luminous_HalfFrame" : "Luminous_DoubleExposure"
                exportBaseName = "\(prefix)_\(d1)_\(d2)"
            } else {
                exportBaseName = nil
            }
            let url = try await storage.export(data: data, fileName: exportBaseName)
            if UserDefaults.standard.bool(forKey: "saveToLibrary") {
                let authorization = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
                if authorization == .authorized || authorization == .limited {
                    do {
                        try await PHPhotoLibrary.shared().performChanges {
                            PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: url)
                        }
                    } catch {
                        errorMessage = "作品已导出，但未能保存到系统相册。"
                    }
                } else {
                    errorMessage = "未获得相册写入权限，作品仍可通过分享导出。"
                }
            }
            return url
        } catch {
            errorMessage = "作品导出失败。"
            return nil
        }
    }

    func deleteSelected() async {
        guard let artwork = selectedArtwork else { return }
        do {
            try artworks.markDeleted(artwork, at: clock.now)
            thumbnailCache = thumbnailCache.filter { $0.key.dayKey != artwork.dayKey }
            try gate.markDeleted(dayKey: artwork.dayKey)
            try await storage.delete(SavedPhoto(originalName: artwork.originalName, thumbnailName: artwork.thumbnailName))
            selectedArtwork = nil
            selectedImage = nil
        selectedComposedFrames = []
            selectedComposedFrameLabels = []
            selectedTogetherArchive = nil
            selectedMoment = nil
            previewSource = nil
            editHistory = nil
            previewVersion += 1
            await refresh()
        } catch {
            errorMessage = "作品删除未完成，请稍后重试。"
        }
    }

    var archiveNumberText: String? {
        guard let num = selectedArtwork?.archiveNumber ?? selectedMoment?.archiveNumber else { return nil }
        return String(format: "No.%03d", num)
    }

    var currentFilmTitle: String? {
        resolvedFilmName(from: adjustments) ?? selectedMoment?.filmMetadata?.currentFilmName
    }

    private func resolvedFilmName(from adj: ImageAdjustments) -> String? {
        if let snapshot = adj.renderedParametersSnapshot {
            return snapshot.name
        }
        if let profileID = adj.filmProfileID, let profile = FilmProfileCatalog.profile(id: profileID) {
            return profile.name
        }
        if adj.film { return "胶片" }
        return nil
    }

    @discardableResult func resetTodayThemeForDebug() async -> Bool {
        do {
            let key = DayKeyProvider().key(for: clock.now)
            if try coordinator.activePendingWork(todayKey: key) != nil {
                errorMessage = "已拍下第一张跨日作品，请先保留为单幅或重置后再重选主题。"
                return false
            }
            if TogetherCoordinator.shared.isPaired {
                try await TogetherCoordinator.shared.resetTogetherPrompt(for: key)
            }
            let regenerated = try inspiration.regenerateTodayForDebug()
            PairedPromptRepository.shared.clearAllSelections(for: key)
            let format = CaptureFormat(rawValue: UserDefaults.standard.string(forKey: "selectedCaptureFormat") ?? "") ?? .single
            if format.isAcrossTime {
                _ = PairedPromptRepository.shared.rerollForDebug(dayKey: key, format: format, mode: regenerated.mode)
            }
            errorMessage = nil
            await refresh(visibleMonth: clock.now)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    @discardableResult func resetTodayForDebug() async -> Bool {
        #if DEBUG
        CameraDebugTrace.record("debug reset begin")
        #endif
        let key = DayKeyProvider().key(for: clock.now)
        do {
            let artwork = try artworks.record(for: key)
            let record = try context.fetch(FetchDescriptor<ShutterRecord>(predicate: #Predicate { $0.dayKey == key })).first
            if record?.state == .capturing || record?.state == .processing {
                errorMessage = "今日照片仍在处理，请稍后重试。"
                return false
            }
            if TogetherCoordinator.shared.isPaired {
                do {
                    try await TogetherCoordinator.shared.resetMyTogetherShutter(for: key)
                } catch {
                    errorMessage = "双人快门撤回失败，请检查网络后重试。"
                    return false
                }
            }
            if let artwork { context.delete(artwork) }
            if let record { context.delete(record) }
            ChromaCoordinator.shared.invalidate(dayKey: key)
            try coordinator.handleDayReset(dayKey: key, now: clock.now)
            do { try context.save() }
            catch { context.rollback(); throw error }
            #if DEBUG
            CameraDebugTrace.record("debug reset database saved")
            #endif
            if let artwork {
                try await storage.deleteIfPresentForDebug(
                    SavedPhoto(originalName: artwork.originalName, thumbnailName: artwork.thumbnailName))
            }
            #if DEBUG
            CameraDebugTrace.record("debug reset files removed")
            #endif
            selectedArtwork = nil
            selectedImage = nil
        selectedComposedFrames = []
            selectedComposedFrameLabels = []
            selectedTogetherArchive = nil
            await refresh(visibleMonth: clock.now)
            #if DEBUG
            CameraDebugTrace.record("debug reset completed")
            #endif
            return true
        } catch {
            #if DEBUG
            CameraDebugTrace.record("debug reset failed type=\(String(describing: type(of: error)))")
            #endif
            errorMessage = "今日调试重置未完成，请检查作品与快门状态。"
            return false
        }
    }
}
