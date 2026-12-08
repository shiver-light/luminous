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

@Model
final class DailyPrompt {
    @Attribute(.unique) var dayKey: String
    var promptID: String
    var title: String
    var hint: String
    var createdAt: Date

    init(dayKey: String, prompt: PhotoPrompt, createdAt: Date) {
        self.dayKey = dayKey
        self.promptID = prompt.id
        self.title = prompt.title
        self.hint = prompt.hint
        self.createdAt = createdAt
    }

    var prompt: PhotoPrompt { PhotoPrompt(id: promptID, title: title, hint: hint) }
}

enum PromptError: LocalizedError {
    case unavailable
    var errorDescription: String? { "今日命题暂时无法读取，请稍后重试。" }
}

@MainActor
final class PromptService {
    private let context: ModelContext
    private let clock: any Clock
    private let dayKeys: DayKeyProvider
    private let prompts: [PhotoPrompt]

    init(context: ModelContext, clock: any Clock = SystemClock(), dayKeys: DayKeyProvider = DayKeyProvider(), prompts: [PhotoPrompt]? = nil) {
        self.context = context
        self.clock = clock
        self.dayKeys = dayKeys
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

    func today() throws -> DailyPrompt {
        let now = clock.now
        let key = dayKeys.key(for: now)
        let descriptor = FetchDescriptor<DailyPrompt>(predicate: #Predicate { $0.dayKey == key })
        if let existing = try context.fetch(descriptor).first { return existing }
        guard let prompt = prompts.randomElement() else { throw PromptError.unavailable }
        let record = DailyPrompt(dayKey: key, prompt: prompt, createdAt: now)
        context.insert(record)
        try context.save()
        return record
    }
}

@MainActor @Observable
final class InspirationViewModel {
    private let service: PromptService
    private let gate: ShutterGate
    private let clock: any Clock
    var prompt: PhotoPrompt?
    var errorMessage: String?
    var shutterState: ShutterState?

    var statusText: String {
        switch shutterState {
        case nil: "今日快门 1/1"
        case .pendingReveal: "今日快门已使用，等待显影"
        case .revealed: "今日快门已使用，作品已显影"
        case .failedConsumed: "快门已按下，但作品未能保存"
        case .deleted: "作品已删除，今日快门已使用"
        case .capturing, .processing: "今日快门已核销，正在处理"
        }
    }

    var actionTitle: String { shutterState == nil ? "去寻找灵光" : "查看今日状态" }

    init(service: PromptService, gate: ShutterGate, clock: any Clock = SystemClock()) {
        self.service = service
        self.gate = gate
        self.clock = clock
    }

    func refresh() async {
        do {
            prompt = try service.today().prompt
            shutterState = try await gate.record(for: DayKeyProvider().key(for: clock.now))?.state
            errorMessage = nil
        } catch {
            errorMessage = PromptError.unavailable.localizedDescription
        }
    }
}
