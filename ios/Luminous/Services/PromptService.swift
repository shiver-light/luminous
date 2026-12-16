import Foundation
import Observation
import SwiftData

protocol Clock {
    var now: Date { get }
}

struct SystemClock: Clock {
    var now: Date { Date() }
}

struct DayKeyProvider {
    var calendar: Calendar?

    func key(for date: Date) -> String {
        let calendar = calendar ?? .current
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

enum ThemeType: String, CaseIterable, Codable {
    case poetry, character, color, colorPair, geometry, light, emotion, texture, symbol
    case perspective, constraint, narrative, contrast, object, walk

    var chineseName: String {
        switch self {
        case .poetry: "诗意"
        case .character: "单字"
        case .color: "色彩"
        case .colorPair: "双色"
        case .geometry: "几何"
        case .light: "光影"
        case .emotion: "情绪"
        case .texture: "质感"
        case .symbol: "符号"
        case .perspective: "视角"
        case .constraint: "限制"
        case .narrative: "故事"
        case .contrast: "关系"
        case .object: "物件"
        case .walk: "偶然的散步"
        }
    }

    var englishName: String {
        switch self {
        case .colorPair: "COLOR PAIR"
        case .walk: "A LITTLE FURTHER"
        default: rawValue.uppercased()
        }
    }

    var group: String {
        switch self {
        case .poetry: "poetry"
        case .color, .colorPair: "color"
        case .emotion: "emotion"
        case .geometry: "geometry"
        case .light: "light"
        case .constraint: "constraint"
        case .walk: "walk"
        case .texture: "texture"
        case .symbol: "symbol"
        case .narrative: "narrative"
        case .character, .perspective, .contrast, .object: "other"
        }
    }
}

struct ThemeVisual: Codable, Equatable {
    var colors: [String]?
    var colorNames: [String]?
    var geometry: String?
    var glyph: String?
    var style: String?
    var object: String?
    var kind: String?
    var subtype: String?
    var variant: String?
    var direction: String?
    var turnCount: Int?
    var distanceLevel: Int?
    var durationMinutes: Int?
    var targetSymbol: String?
    var visualSeed: Int?

    init(colors: [String]? = nil, colorNames: [String]? = nil, geometry: String? = nil, glyph: String? = nil,
         style: String? = nil, object: String? = nil, kind: String? = nil, subtype: String? = nil,
         variant: String? = nil, direction: String? = nil, turnCount: Int? = nil, distanceLevel: Int? = nil,
         durationMinutes: Int? = nil, targetSymbol: String? = nil, visualSeed: Int? = nil) {
        self.colors = colors
        self.colorNames = colorNames
        self.geometry = geometry
        self.glyph = glyph
        self.style = style
        self.object = object
        self.kind = kind
        self.subtype = subtype
        self.variant = variant
        self.direction = direction
        self.turnCount = turnCount
        self.distanceLevel = distanceLevel
        self.durationMinutes = durationMinutes
        self.targetSymbol = targetSymbol
        self.visualSeed = visualSeed
    }
}

struct PhotoPrompt: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let hint: String
    var type: String?
    var subtype: String?
    var englishTitle: String?
    var group: String?
    var visual: ThemeVisual?
    var isSpecial: Bool?
    var contentVersion: Int?

    init(id: String, title: String, hint: String, type: String? = nil, subtype: String? = nil,
         englishTitle: String? = nil, group: String? = nil,
         visual: ThemeVisual? = nil, isSpecial: Bool? = nil, contentVersion: Int? = nil) {
        self.id = id
        self.title = title
        self.hint = hint
        self.type = type
        self.subtype = subtype
        self.englishTitle = englishTitle
        self.group = group
        self.visual = visual
        self.isSpecial = isSpecial
        self.contentVersion = contentVersion
    }

    var themeType: ThemeType { ThemeType(rawValue: type ?? "") ?? .poetry }
    var categoryGroup: String { group ?? themeType.group }
}

enum ThemeCatalog {
    static let fallback: [PhotoPrompt] = [
        .init(id: "fallback-01", title: "平凡中的微光", hint: "寻找日常里悄悄亮起的地方。", type: "poetry"),
        .init(id: "fallback-02", title: "时间的褶皱", hint: "留意一件事物留下的岁月痕迹。", type: "poetry"),
        .init(id: "fallback-03", title: "枝叶的另一面", hint: "换一个方向，看看熟悉的轮廓。", type: "poetry")
    ]

    static func load(bundle: Bundle = .main) -> [PhotoPrompt] {
        guard let url = bundle.url(forResource: "prompts", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let themes = try? JSONDecoder().decode([PhotoPrompt].self, from: data),
              validate(themes) else { return fallback }
        return themes
    }

    static func validate(_ themes: [PhotoPrompt]) -> Bool {
        guard themes.count >= 3, Set(themes.map(\.id)).count == themes.count else { return false }
        return themes.allSatisfy { theme in
            guard !theme.id.isEmpty, !theme.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !theme.hint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
            let colors = theme.visual?.colors ?? []
            return colors.allSatisfy { $0.range(of: "^#[0-9A-Fa-f]{6}$", options: .regularExpression) != nil }
        }
    }
}

struct ThemeSelectionConfig {
    static let groupWeights: [(String, Int)] = [
        ("poetry", 22), ("color", 14), ("emotion", 9), ("geometry", 10), ("light", 10),
        ("constraint", 9), ("walk", 6), ("texture", 5), ("symbol", 5), ("narrative", 5), ("other", 5)
    ]
    static let recentDayCount = 90
    static let specialPercent = 3
}

struct InspirationEngine {
    let themes: [PhotoPrompt]
    let randomIndex: (Int) -> Int

    func choose(
        count: Int,
        recentIDs: Set<String> = [],
        yesterdayType: ThemeType? = nil,
        recentWalkSubtypes: Set<String> = []
    ) -> [PhotoPrompt] {
        var chosen: [PhotoPrompt] = []
        for index in 0..<count {
            let excluded = recentIDs.union(chosen.map(\.id))
            var pool = themes.filter { !excluded.contains($0.id) && $0.isSpecial != true }
            if pool.isEmpty { pool = themes.filter { !chosen.map(\.id).contains($0.id) && $0.isSpecial != true } }
            if pool.isEmpty { pool = themes.filter { !chosen.map(\.id).contains($0.id) } }
            guard !pool.isEmpty else { break }
            if index == 0, bounded(100) < ThemeSelectionConfig.specialPercent {
                let specials = themes.filter { $0.isSpecial == true && !excluded.contains($0.id) }
                if !specials.isEmpty {
                    chosen.append(specials[bounded(specials.count)])
                    continue
                }
            }
            let distinct = pool.filter { candidate in !chosen.contains { $0.themeType == candidate.themeType } }
            if !distinct.isEmpty { pool = distinct }
            if yesterdayType == .walk {
                let nonWalk = pool.filter { $0.themeType != .walk }
                if !nonWalk.isEmpty { pool = nonWalk }
            } else if index == 0, let yesterdayType {
                let otherTypes = pool.filter { $0.themeType != yesterdayType }
                if !otherTypes.isEmpty { pool = otherTypes }
            }
            if !recentWalkSubtypes.isEmpty {
                let filteredWalk = pool.filter { candidate in
                    guard candidate.themeType == .walk else { return true }
                    let sub = candidate.subtype ?? candidate.visual?.subtype ?? ""
                    return !recentWalkSubtypes.contains(sub)
                }
                if filteredWalk.contains(where: { $0.themeType == .walk }) {
                    pool = filteredWalk
                }
            }
            chosen.append(weightedChoice(from: pool))
        }
        return chosen
    }

    private func weightedChoice(from pool: [PhotoPrompt]) -> PhotoPrompt {
        let groups = ThemeSelectionConfig.groupWeights.filter { pair in pool.contains { $0.categoryGroup == pair.0 } }
        let total = groups.reduce(0) { $0 + $1.1 }
        guard total > 0 else { return pool[bounded(pool.count)] }
        var position = bounded(total)
        for (group, weight) in groups {
            if position < weight {
                let options = pool.filter { $0.categoryGroup == group }
                return options[bounded(options.count)]
            }
            position -= weight
        }
        return pool[bounded(pool.count)]
    }

    private func bounded(_ upperBound: Int) -> Int { min(max(0, randomIndex(upperBound)), upperBound - 1) }
}

enum InspirationMode: String, CaseIterable, Codable {
    case serendipity, choice, freestyle

    var title: String {
        switch self {
        case .serendipity: "随机灵感"
        case .choice: "自选灵感"
        case .freestyle: "自由灵感"
        }
    }

    var englishName: String { rawValue.capitalized }
    var symbol: String {
        switch self {
        case .serendipity: "sparkle"
        case .choice: "square.grid.2x2"
        case .freestyle: "scribble.variable"
        }
    }
    var summary: String {
        switch self {
        case .serendipity: "每天一个意外相遇的命题"
        case .choice: "从三个命题中选定今日方向"
        case .freestyle: "把今天交给自己的直觉"
        }
    }
}

@Model
final class DailyPrompt {
    @Attribute(.unique) var dayKey: String
    var promptID: String
    var title: String
    var hint: String
    var createdAt: Date
    var modeRaw: String?
    var candidatesData: Data?
    var confirmedAt: Date?
    var selectedThemeData: Data?

    init(dayKey: String, prompt: PhotoPrompt, createdAt: Date) {
        self.dayKey = dayKey
        self.promptID = prompt.id
        self.title = prompt.title
        self.hint = prompt.hint
        self.createdAt = createdAt
        modeRaw = InspirationMode.serendipity.rawValue
        confirmedAt = createdAt
    }

    var prompt: PhotoPrompt {
        (selectedThemeData.flatMap { try? JSONDecoder().decode(PhotoPrompt.self, from: $0) }) ??
        PhotoPrompt(id: promptID, title: title, hint: hint, type: ThemeType.poetry.rawValue)
    }
    var mode: InspirationMode { InspirationMode(rawValue: modeRaw ?? "") ?? .serendipity }
    var candidates: [PhotoPrompt] { (candidatesData.flatMap { try? JSONDecoder().decode([PhotoPrompt].self, from: $0) }) ?? [] }
    var selectedPrompt: PhotoPrompt? {
        if mode == .freestyle || (mode == .choice && confirmedAt == nil) { return nil }
        return prompt
    }
}

enum PromptError: LocalizedError {
    case unavailable, notCandidate, alreadyConfirmed, selectionRequired
    var errorDescription: String? {
        switch self {
        case .unavailable: "今日命题暂时无法读取，请稍后重试。"
        case .notCandidate: "所选命题不属于今日候选。"
        case .alreadyConfirmed: "今日命题已确认，不能更换。"
        case .selectionRequired: "请先确认今日自选命题，快门尚未使用。"
        }
    }
}

#if DEBUG
enum DebugThemeResetError: LocalizedError {
    case shutterConsumed, freestyle

    var errorDescription: String? {
        switch self {
        case .shutterConsumed: "今日已拍摄。请先重置今日快门与作品，才能重抽主题。"
        case .freestyle: "自由灵感没有每日主题，无需重抽。"
        }
    }
}
#endif

@MainActor
final class PromptService {
    let context: ModelContext
    private let clock: any Clock
    private let dayKeys: DayKeyProvider
    private let prompts: [PhotoPrompt]
    private let preferences: UserDefaults
    private let randomIndex: (Int) -> Int

    init(context: ModelContext, clock: any Clock = SystemClock(), dayKeys: DayKeyProvider = DayKeyProvider(),
         prompts: [PhotoPrompt]? = nil, preferences: UserDefaults = .standard,
         randomIndex: @escaping (Int) -> Int = { Int.random(in: 0..<$0) }) {
        self.context = context
        self.clock = clock
        self.dayKeys = dayKeys
        self.preferences = preferences
        self.randomIndex = randomIndex
        self.prompts = prompts ?? ThemeCatalog.load()
    }

    var preferredMode: InspirationMode {
        InspirationMode(rawValue: preferences.string(forKey: "inspirationMode") ?? "") ?? .serendipity
    }

    func setPreferredMode(_ mode: InspirationMode) {
        preferences.set(mode.rawValue, forKey: "inspirationMode")
    }

    func today() throws -> DailyPrompt {
        let now = clock.now
        let key = dayKeys.key(for: now)
        let descriptor = FetchDescriptor<DailyPrompt>(predicate: #Predicate { $0.dayKey == key })
        if let existing = try context.fetch(descriptor).first { return existing }
        let mode = preferredMode
        let history = try context.fetch(FetchDescriptor<DailyPrompt>())
            .filter { $0.dayKey < key }
            .sorted { $0.dayKey > $1.dayKey }
        let recentIDs = Set(history.prefix(ThemeSelectionConfig.recentDayCount).compactMap { $0.selectedPrompt?.id })
        let recentWalkSubtypes = Set(
            history.compactMap { $0.selectedPrompt }
                .filter { $0.themeType == .walk }
                .prefix(3)
                .compactMap { $0.subtype ?? $0.visual?.subtype }
        )
        let engine = InspirationEngine(themes: prompts, randomIndex: randomIndex)
        let candidates = mode == .choice ? engine.choose(count: 3, recentIDs: recentIDs,
                                                          yesterdayType: history.first?.selectedPrompt?.themeType,
                                                          recentWalkSubtypes: recentWalkSubtypes) : []
        if mode == .choice, candidates.count != 3 { throw PromptError.unavailable }
        let prompt: PhotoPrompt
        switch mode {
        case .serendipity:
            guard let chosen = engine.choose(count: 1, recentIDs: recentIDs,
                                             yesterdayType: history.first?.selectedPrompt?.themeType,
                                             recentWalkSubtypes: recentWalkSubtypes).first else {
                throw PromptError.unavailable
            }
            prompt = chosen
        case .choice, .freestyle:
            prompt = PhotoPrompt(id: "", title: "", hint: "")
        }
        let record = DailyPrompt(dayKey: key, prompt: prompt, createdAt: now)
        record.modeRaw = mode.rawValue
        record.candidatesData = mode == .choice ? try JSONEncoder().encode(candidates) : nil
        record.selectedThemeData = mode == .serendipity ? try JSONEncoder().encode(prompt) : nil
        record.confirmedAt = mode == .choice ? nil : now
        context.insert(record)
        do { try context.save() }
        catch { context.rollback(); throw error }
        return record
    }

    func confirm(candidateID: String) throws -> DailyPrompt {
        let record = try today()
        guard record.mode == .choice, record.confirmedAt == nil else { throw PromptError.alreadyConfirmed }
        guard let candidate = record.candidates.first(where: { $0.id == candidateID }) else { throw PromptError.notCandidate }
        record.promptID = candidate.id
        record.title = candidate.title
        record.hint = candidate.hint
        record.selectedThemeData = try JSONEncoder().encode(candidate)
        record.confirmedAt = clock.now
        do { try context.save() }
        catch { context.rollback(); throw error }
        return record
    }

    #if DEBUG
    func regenerateTodayForDebug() throws -> DailyPrompt {
        let record = try today()
        let key = dayKeys.key(for: clock.now)
        let consumed = try context.fetch(FetchDescriptor<ShutterRecord>(predicate: #Predicate { $0.dayKey == key })).first != nil
        guard !consumed else { throw DebugThemeResetError.shutterConsumed }
        guard record.mode != .freestyle else { throw DebugThemeResetError.freestyle }

        let history = try context.fetch(FetchDescriptor<DailyPrompt>())
            .filter { $0.dayKey < key }
            .sorted { $0.dayKey > $1.dayKey }
        var excluded = Set(history.prefix(ThemeSelectionConfig.recentDayCount).compactMap { $0.selectedPrompt?.id })
        excluded.formUnion(record.candidates.map(\.id))
        if let currentID = record.selectedPrompt?.id { excluded.insert(currentID) }
        let engine = InspirationEngine(themes: prompts, randomIndex: randomIndex)
        let generated = engine.choose(count: record.mode == .choice ? 3 : 1,
                                      recentIDs: excluded,
                                      yesterdayType: history.first?.selectedPrompt?.themeType)
        guard generated.count == (record.mode == .choice ? 3 : 1) else { throw PromptError.unavailable }
        if record.mode == .choice {
            record.promptID = ""
            record.title = ""
            record.hint = ""
            record.selectedThemeData = nil
            record.candidatesData = try JSONEncoder().encode(generated)
            record.confirmedAt = nil
        } else {
            let selected = generated[0]
            record.promptID = selected.id
            record.title = selected.title
            record.hint = selected.hint
            record.selectedThemeData = try JSONEncoder().encode(selected)
            record.confirmedAt = clock.now
        }
        do { try context.save() }
        catch { context.rollback(); throw error }
        return record
    }
    #endif
}

@MainActor @Observable
final class InspirationViewModel {
    private let service: PromptService
    private let gate: ShutterGate
    private let artworks: ArtworkRepository?
    private let storage: PhotoStorageService?
    private let processing = ImageProcessingService()
    private let coordinator: AcrossTimeCoordinator
    private let clock: any Clock
    private var refreshVersion = 0
    private var cachedDayKey: String?
    private var cachedOriginalName: String?
    private var cachedAdjustmentsData: Data?
    var prompt: PhotoPrompt?
    var mode: InspirationMode = .serendipity
    var candidates: [PhotoPrompt] = []
    var captureFormat: CaptureFormat = CaptureFormat(rawValue: UserDefaults.standard.string(forKey: "selectedCaptureFormat") ?? "") ?? .single
    var activeAcrossTimeWork: AcrossTimeWork?
    var pairedSelection: PairedPromptRepository.DailySelection?
    var unfinishedHalfFrameImage: Data?
    var todayChroma: ChromaSignature?
    var todayCaptureContext: CaptureContextSnapshot?
    var errorMessage: String?
    var shutterState: ShutterState?
    var todayDate: Date
    var todayKey: String
    var todayCapturedAt: Date?
    var todayImage: Data?
    var revealAt: Date?
    var isStatusKnown = false

    var isFormatLocked: Bool {
        if activeAcrossTimeWork != nil { return true }
        if shutterState != nil { return true }
        if captureFormat.isAcrossTime, mode == .choice, pairedSelection?.confirmed == true {
            return true
        }
        return false
    }

    var statusText: String {
        switch shutterState {
        case nil: mode == .choice && prompt == nil ? "确认一个命题后，可使用今日唯一快门" : "今日快门 1/1"
        case .pendingReveal:
            if let revealAt {
                "今日快门已使用，预计 \(revealAt.formatted(date: .omitted, time: .shortened)) 显影"
            } else {
                "今日快门已使用，等待显影"
            }
        case .revealed: "今日快门已使用，作品已显影"
        case .failedConsumed: "快门已按下，但作品未能保存"
        case .deleted: "作品已删除，今日快门已使用"
        case .capturing, .processing: "今日快门已核销，正在处理"
        }
    }

    var actionTitle: String { shutterState == nil ? "去寻找灵光" : "查看今日状态" }

    init(service: PromptService, gate: ShutterGate, artworks: ArtworkRepository? = nil,
         storage: PhotoStorageService? = nil, clock: any Clock = SystemClock()) {
        self.service = service
        self.gate = gate
        self.artworks = artworks
        self.storage = storage
        self.coordinator = AcrossTimeCoordinator(context: service.context)
        self.clock = clock
        todayDate = clock.now
        todayKey = DayKeyProvider().key(for: clock.now)
    }

    func selectCaptureFormat(_ format: CaptureFormat) async {
        guard !isFormatLocked else { return }
        captureFormat = format
        UserDefaults.standard.set(format.rawValue, forKey: "selectedCaptureFormat")
        await refresh()
    }

    func confirmPairedCandidate(id: String) async {
        let key = DayKeyProvider().key(for: clock.now)
        pairedSelection = PairedPromptRepository.shared.confirmChoice(dayKey: key, format: captureFormat, promptID: id)
        await refresh()
    }

    func finalizeUnfinishedAsSingle() async {
        guard let work = activeAcrossTimeWork else { return }
        do {
            _ = try coordinator.finalizeAsSingle(workID: work.workID, now: clock.now)
            captureFormat = .single
            UserDefaults.standard.set(CaptureFormat.single.rawValue, forKey: "selectedCaptureFormat")
            await refresh()
        } catch {
            errorMessage = "保留单幅作品失败。"
        }
    }

    func refresh() async {
        refreshVersion += 1
        let version = refreshVersion
        let now = clock.now
        let key = DayKeyProvider().key(for: now)
        do {
            let daily = try service.today()
            let pendingWork = try? coordinator.activePendingWork(todayKey: key)
            let resolvedFormat: CaptureFormat
            let resolvedPairedSelection: PairedPromptRepository.DailySelection?
            if let pendingWork {
                resolvedFormat = pendingWork.format
                resolvedPairedSelection = nil
            } else {
                resolvedFormat = CaptureFormat(rawValue: UserDefaults.standard.string(forKey: "selectedCaptureFormat") ?? "") ?? .single
                resolvedPairedSelection = resolvedFormat.isAcrossTime
                    ? PairedPromptRepository.shared.selection(for: key, format: resolvedFormat, mode: daily.mode)
                    : nil
            }
            var state = try gate.record(for: key)?.state
            let artwork = try artworks?.record(for: key)
            var preview: Data?
            var previewError: String?
            if let artwork, artwork.deletedAt == nil {
                if now < artwork.revealAt {
                    state = .pendingReveal
                } else if state == .pendingReveal {
                    state = .revealed
                }
                if state == .revealed {
                    let savedAdjustmentsData = artwork.adjustmentsData
                    if cachedDayKey == key, cachedOriginalName == artwork.originalName,
                       cachedAdjustmentsData == savedAdjustmentsData, let todayImage {
                        preview = todayImage
                    } else if let storage {
                        do {
                            let original = try await storage.image(named: artwork.originalName)
                            let source = try await processing.previewSource(from: original)
                            let adjustments = savedAdjustmentsData.flatMap {
                                try? JSONDecoder().decode(ImageAdjustments.self, from: $0)
                            } ?? ImageAdjustments()
                            preview = adjustments == ImageAdjustments()
                                ? source : try await processing.render(original: source, adjustments: adjustments)
                        } catch {
                            previewError = "今日作品暂时无法读取。"
                        }
                    } else {
                        previewError = "照片存储暂时不可用。"
                    }
                }
            }
            var halfFrameUnfinishedPreview: Data?
            if let pendingWork,
               pendingWork.format == .halfFrame,
               let first = pendingWork.firstCapture,
               now >= first.revealAt,
               let storage {
                if let firstData = try? await storage.image(named: first.sourceImageName) {
                    let profile = pendingWork.filmProfileID.flatMap { FilmProfileCatalog.profile(id: $0) }
                    let firstSeasonal = first.developmentSnapshot?.resolvedRenderParameters
                    let df = DateFormatter()
                    df.locale = Locale(identifier: "en_US_POSIX")
                    df.dateFormat = "MMM dd"
                    let label = df.string(from: first.capturedAt).uppercased()
                    halfFrameUnfinishedPreview = try? HalfFrameRenderer.render(
                        firstData: firstData,
                        secondData: nil,
                        profile: profile,
                        firstSeed: first.filmSeed ?? 1,
                        secondSeed: 2,
                        firstSeasonalParams: firstSeasonal,
                        secondSeasonalParams: nil,
                        firstDateLabel: label,
                        secondDateLabel: nil,
                        isFullResolution: false
                    )
                }
            }
            var resolvedChroma: ChromaSignature?
            if state == .revealed, let artwork, artwork.deletedAt == nil {
                resolvedChroma = ChromaCoordinator.shared.signature(from: artwork.chromaData)
                if resolvedChroma == nil, let storage {
                    Task { [context = service.context, storage, processing] in
                        _ = await ChromaCoordinator.shared.analyzeArtworkIfNeeded(
                            dayKey: key,
                            context: context,
                            storage: storage,
                            processing: processing
                        )
                    }
                }
            }
            guard !Task.isCancelled, version == refreshVersion else { return }
            todayDate = now
            todayKey = key
            todayCapturedAt = artwork?.capturedAt
            prompt = daily.selectedPrompt
            mode = daily.mode
            candidates = daily.candidates
            captureFormat = resolvedFormat
            activeAcrossTimeWork = pendingWork
            pairedSelection = resolvedPairedSelection
            unfinishedHalfFrameImage = halfFrameUnfinishedPreview
            todayChroma = resolvedChroma
            todayCaptureContext = artwork?.captureContextData.flatMap {
                try? JSONDecoder().decode(CaptureContextSnapshot.self, from: $0)
            }
            shutterState = state
            todayImage = preview
            revealAt = artwork?.revealAt
            isStatusKnown = true
            errorMessage = previewError
            if state == .revealed, preview != nil, let artwork {
                cachedDayKey = key
                cachedOriginalName = artwork.originalName
                cachedAdjustmentsData = artwork.adjustmentsData
            } else {
                cachedDayKey = nil
                cachedOriginalName = nil
                cachedAdjustmentsData = nil
            }
        } catch {
            guard version == refreshVersion else { return }
            todayDate = now
            prompt = nil
            candidates = []
            shutterState = nil
            todayImage = nil
            revealAt = nil
            isStatusKnown = false
            errorMessage = "今日状态暂时无法读取。"
            cachedDayKey = nil
            cachedOriginalName = nil
            cachedAdjustmentsData = nil
        }
    }

    func confirm(candidateID: String) async {
        do {
            _ = try service.confirm(candidateID: candidateID)
            await refresh()
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "今日命题确认失败。"
        }
    }
}
