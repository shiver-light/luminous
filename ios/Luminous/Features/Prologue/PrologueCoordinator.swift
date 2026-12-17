import Foundation
import Observation

enum PrologueCopy {
    static let brand = "LUMINOUS"
    static let headline = "每天，只有一次快门机会。"
    static let paragraph1 = "如同手里仅剩最后一张相纸。\n你无法预知，\n今天最好的时刻会在何时出现。"
    static let paragraph2 = "一点限制，让日常不再模糊。\n在等待与取舍里，\n为今天，留住真正珍贵的一刻。"
}

enum ProloguePresentationSource: Equatable, Sendable {
    case automatic
    case preview
}

enum PrologueDisplayState: Equatable, Sendable {
    case hidden
    case visible
    case dismissing
}

@MainActor @Observable
final class PrologueCoordinator {
    static let shared = PrologueCoordinator()

    private let defaults: UserDefaults
    private let enabledKey = "prologue_enabled_v1"
    private let lastDayKey = "last_prologue_day_key_v1"

    var isEnabled: Bool {
        didSet {
            defaults.set(isEnabled, forKey: enabledKey)
        }
    }

    var state: PrologueDisplayState = .hidden
    var source: ProloguePresentationSource = .automatic
    private var hasEvaluatedLaunch = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if defaults.object(forKey: enabledKey) == nil {
            defaults.set(true, forKey: enabledKey)
            self.isEnabled = true
        } else {
            self.isEnabled = defaults.bool(forKey: enabledKey)
        }
    }

    func evaluateOnLaunch(todayKey: String, isBlockedBySpecialFlow: Bool = false) {
        guard !hasEvaluatedLaunch else { return }
        hasEvaluatedLaunch = true
        guard isEnabled, !isBlockedBySpecialFlow else { return }
        let lastShown = defaults.string(forKey: lastDayKey)
        guard lastShown != todayKey else { return }
        defaults.set(todayKey, forKey: lastDayKey)
        source = .automatic
        state = .visible
    }

    func presentPreview() {
        source = .preview
        state = .visible
    }

    func markDismissed() {
        state = .hidden
    }
}
