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

struct PhotoPrompt: Codable, Equatable {
    let id: String
    let title: String
    let hint: String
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

    init(dayKey: String, prompt: PhotoPrompt, createdAt: Date) {
        self.dayKey = dayKey
        self.promptID = prompt.id
        self.title = prompt.title
        self.hint = prompt.hint
        self.createdAt = createdAt
        modeRaw = InspirationMode.serendipity.rawValue
        confirmedAt = createdAt
    }

    var prompt: PhotoPrompt { PhotoPrompt(id: promptID, title: title, hint: hint) }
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

@MainActor
final class PromptService {
    private let context: ModelContext
    private let clock: any Clock
    private let dayKeys: DayKeyProvider
    private let prompts: [PhotoPrompt]
    private let preferences: UserDefaults

    init(context: ModelContext, clock: any Clock = SystemClock(), dayKeys: DayKeyProvider = DayKeyProvider(),
         prompts: [PhotoPrompt]? = nil, preferences: UserDefaults = .standard) {
        self.context = context
        self.clock = clock
        self.dayKeys = dayKeys
        self.preferences = preferences
        if let prompts {
            self.prompts = prompts
        } else {
            if let url = Bundle.main.url(forResource: "prompts", withExtension: "json"),
               let data = try? Data(contentsOf: url),
               let decoded = try? JSONDecoder().decode([PhotoPrompt].self, from: data),
               decoded.count >= 365 {
                self.prompts = decoded
            } else {
                self.prompts = []
            }
        }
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
        let candidates: [PhotoPrompt]
        if mode == .choice {
            var ids = Set<String>()
            candidates = prompts.shuffled().filter { ids.insert($0.id).inserted }.prefix(3).map { $0 }
            guard candidates.count == 3 else { throw PromptError.unavailable }
        } else {
            candidates = []
        }
        let prompt: PhotoPrompt
        switch mode {
        case .serendipity:
            guard let chosen = prompts.randomElement() else { throw PromptError.unavailable }
            prompt = chosen
        case .choice, .freestyle:
            prompt = PhotoPrompt(id: "", title: "", hint: "")
        }
        let record = DailyPrompt(dayKey: key, prompt: prompt, createdAt: now)
        record.modeRaw = mode.rawValue
        record.candidatesData = mode == .choice ? try JSONEncoder().encode(candidates) : nil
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
        record.confirmedAt = clock.now
        do { try context.save() }
        catch { context.rollback(); throw error }
        return record
    }
}

@MainActor @Observable
final class InspirationViewModel {
    private let service: PromptService
    private let gate: ShutterGate
    private let artworks: ArtworkRepository?
    private let storage: PhotoStorageService?
    private let processing = ImageProcessingService()
    private let clock: any Clock
    private var refreshVersion = 0
    private var cachedDayKey: String?
    private var cachedOriginalName: String?
    private var cachedAdjustmentsData: Data?
    var prompt: PhotoPrompt?
    var mode: InspirationMode = .serendipity
    var candidates: [PhotoPrompt] = []
    var errorMessage: String?
    var shutterState: ShutterState?
    var todayDate: Date
    var todayImage: Data?
    var revealAt: Date?
    var isStatusKnown = false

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
        self.clock = clock
        todayDate = clock.now
    }

    func refresh() async {
        refreshVersion += 1
        let version = refreshVersion
        let now = clock.now
        let key = DayKeyProvider().key(for: now)
        do {
            let daily = try service.today()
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
            guard !Task.isCancelled, version == refreshVersion else { return }
            todayDate = now
            prompt = daily.selectedPrompt
            mode = daily.mode
            candidates = daily.candidates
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
