import Foundation

/// Loads the 100 Half Frame and 100 Double Exposure paired prompts and maintains
/// format-specific deterministic daily selections without refresh-by-switching.
@MainActor
final class PairedPromptRepository {
    static let shared = PairedPromptRepository()

    struct DailySelection: Codable, Equatable {
        let dayKey: String
        let format: CaptureFormat
        let modeRaw: String
        var candidates: [PairedPrompt]
        var selected: PairedPrompt?
        var confirmed: Bool
    }

    private let defaults: UserDefaults
    private let halfFramePrompts: [PairedPrompt]
    private let doubleExposurePrompts: [PairedPrompt]

    private let cacheKeyPrefix = "acrossTime_dailySelection_"
    private let historyKeyPrefix = "acrossTime_recentIds_"

    init(defaults: UserDefaults = .standard, bundle: Bundle = .main) {
        self.defaults = defaults
        self.halfFramePrompts = Self.loadCatalog(named: "half_frame", bundle: bundle)
        self.doubleExposurePrompts = Self.loadCatalog(named: "double_exposure", bundle: bundle)
    }

    func prompts(for format: CaptureFormat) -> [PairedPrompt] {
        switch format {
        case .halfFrame: return halfFramePrompts
        case .doubleExposure: return doubleExposurePrompts
        case .single: return []
        }
    }

    func selection(for dayKey: String, format: CaptureFormat, mode: InspirationMode) -> DailySelection {
        guard format.isAcrossTime else {
            return DailySelection(dayKey: dayKey, format: format, modeRaw: mode.rawValue, candidates: [], selected: nil, confirmed: true)
        }
        let storageKey = "\(cacheKeyPrefix)\(dayKey)_\(format.rawValue)_\(mode.rawValue)"
        if let data = defaults.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode(DailySelection.self, from: data) {
            return decoded
        }

        if mode == .freestyle {
            let free = DailySelection(dayKey: dayKey, format: format, modeRaw: mode.rawValue, candidates: [], selected: nil, confirmed: true)
            persist(free, forKey: storageKey)
            return free
        }

        let catalog = prompts(for: format)
        let recent = Set(defaults.stringArray(forKey: "\(historyKeyPrefix)\(format.rawValue)") ?? [])
        var pool = catalog.filter { !recent.contains($0.id) }
        if pool.count < 3 { pool = catalog }

        if mode == .choice {
            let picked = pickDistinct(from: pool, count: 3)
            let sel = DailySelection(dayKey: dayKey, format: format, modeRaw: mode.rawValue, candidates: picked, selected: nil, confirmed: false)
            persist(sel, forKey: storageKey)
            return sel
        } else {
            let picked = pickDistinct(from: pool, count: 1).first
            let sel = DailySelection(dayKey: dayKey, format: format, modeRaw: mode.rawValue, candidates: [], selected: picked, confirmed: true)
            if let picked { recordUsed(id: picked.id, format: format) }
            persist(sel, forKey: storageKey)
            return sel
        }
    }

    @discardableResult
    func confirmChoice(dayKey: String, format: CaptureFormat, promptID: String) -> DailySelection? {
        let storageKey = "\(cacheKeyPrefix)\(dayKey)_\(format.rawValue)_\(InspirationMode.choice.rawValue)"
        var current = selection(for: dayKey, format: format, mode: .choice)
        guard !current.confirmed, let match = current.candidates.first(where: { $0.id == promptID }) else {
            return nil
        }
        current.selected = match
        current.confirmed = true
        recordUsed(id: match.id, format: format)
        persist(current, forKey: storageKey)
        return current
    }

    /// Used only by the explicit Time Exception debug reroll before first capture.
    func rerollForDebug(dayKey: String, format: CaptureFormat, mode: InspirationMode) -> DailySelection {
        let storageKey = "\(cacheKeyPrefix)\(dayKey)_\(format.rawValue)_\(mode.rawValue)"
        defaults.removeObject(forKey: storageKey)
        return selection(for: dayKey, format: format, mode: mode)
    }

    func clearAllSelections(for dayKey: String) {
        let prefix = "\(cacheKeyPrefix)\(dayKey)_"
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(prefix) {
            defaults.removeObject(forKey: key)
        }
    }

    private func pickDistinct(from pool: [PairedPrompt], count: Int) -> [PairedPrompt] {
        var remaining = pool.shuffled()
        var chosen: [PairedPrompt] = []
        while chosen.count < count && !remaining.isEmpty {
            let usedTypes = Set(chosen.map(\.visualType))
            if let idx = remaining.firstIndex(where: { !usedTypes.contains($0.visualType) }) {
                chosen.append(remaining.remove(at: idx))
            } else {
                chosen.append(remaining.removeFirst())
            }
        }
        return chosen
    }

    private func recordUsed(id: String, format: CaptureFormat) {
        let key = "\(historyKeyPrefix)\(format.rawValue)"
        var arr = defaults.stringArray(forKey: key) ?? []
        arr.removeAll { $0 == id }
        arr.insert(id, at: 0)
        if arr.count > 90 { arr = Array(arr.prefix(90)) }
        defaults.set(arr, forKey: key)
    }

    private func persist(_ sel: DailySelection, forKey key: String) {
        if let data = try? JSONEncoder().encode(sel) {
            defaults.set(data, forKey: key)
        }
    }

    private static func loadCatalog(named name: String, bundle: Bundle) -> [PairedPrompt] {
        guard let url = bundle.url(forResource: name, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let items = try? JSONDecoder().decode([PairedPrompt].self, from: data) else {
            return []
        }
        return items
    }
}
