import Foundation

enum TimeExceptionQuoteCategory: String, Codable, Sendable {
    case classic
    case selfBirthday
    case partnerBirthday
    case sharedBirthday
}

struct TimeExceptionResolvedEntry: Equatable, Sendable {
    let dateKey: String           // "MM-dd" effective in current photography year
    let eggIds: [String]          // all merged sources, e.g. ["self_birthday", "egg_01"]
    let primaryEggId: String
    let category: TimeExceptionQuoteCategory
    let selfBirthdayMonth: Int?
    let selfBirthdayDay: Int?
    let partnerBirthdayMonth: Int?
    let partnerBirthdayDay: Int?
}

struct TimeExceptionBirthdayEffectiveState: Codable, Equatable, Sendable {
    var lastMonthDay: String?
    var effectiveFromDayKey: String?
    var clearedOnDayKey: String?
}

@MainActor
final class TimeExceptionDateResolver {
    static let shared = TimeExceptionDateResolver()

    private let defaults: UserDefaults
    private let selfEffectivePrefix = "te_self_bday_eff_v1_"
    private let partnerEffectivePrefix = "te_partner_bday_eff_v1_"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func syncSelfBirthdayEffectiveState(
        userId: String,
        month: Int?,
        day: Int?,
        todayKey: String
    ) {
        let key = "\(selfEffectivePrefix)\(userId)"
        var state = loadState(key: key)
        guard let month, let day, DisplayNameResolver.isValidBirthday(month: month, day: day) else {
            if state.lastMonthDay != nil {
                state.clearedOnDayKey = todayKey
            }
            state.lastMonthDay = nil
            state.effectiveFromDayKey = nil
            saveState(state, key: key)
            return
        }
        let monthDay = String(format: "%02d-%02d", month, day)
        if state.lastMonthDay != monthDay {
            let isFirstEver = (state.lastMonthDay == nil && state.clearedOnDayKey != todayKey)
            state.lastMonthDay = monthDay
            state.effectiveFromDayKey = isFirstEver ? todayKey : Self.nextDayKey(after: todayKey)
            saveState(state, key: key)
        }
    }

    func syncPartnerBirthdayEffectiveState(
        userId: String,
        pairingId: String?,
        month: Int?,
        day: Int?,
        shareBirthday: Bool,
        todayKey: String
    ) {
        let key = "\(partnerEffectivePrefix)\(userId)"
        guard let pairingId, !pairingId.isEmpty, shareBirthday,
              let month, let day, DisplayNameResolver.isValidBirthday(month: month, day: day) else {
            defaults.removeObject(forKey: key)
            return
        }
        var state = loadState(key: key)
        let scoped = "\(pairingId):\(String(format: "%02d-%02d", month, day))"
        if state.lastMonthDay != scoped {
            let isFirstForPairing = (state.lastMonthDay == nil || !(state.lastMonthDay?.hasPrefix("\(pairingId):") ?? false))
            state.lastMonthDay = scoped
            state.effectiveFromDayKey = isFirstForPairing ? todayKey : Self.nextDayKey(after: todayKey)
            saveState(state, key: key)
        }
    }

    func resolveEntry(
        calendarDayKey: String,
        todayKey: String,
        userId: String,
        userProfile: UserProfile,
        partnerProfile: PartnerProfile?,
        pairingId: String?,
        isPaired: Bool
    ) -> TimeExceptionResolvedEntry? {
        guard calendarDayKey.count >= 10 else { return nil }
        let targetMonthDay = String(calendarDayKey.suffix(5)) // "MM-dd"
        let currentYear = Int(todayKey.prefix(4)) ?? 2026

        syncSelfBirthdayEffectiveState(
            userId: userId,
            month: userProfile.birthdayMonth,
            day: userProfile.birthdayDay,
            todayKey: todayKey
        )
        syncPartnerBirthdayEffectiveState(
            userId: userId,
            pairingId: isPaired ? pairingId : nil,
            month: partnerProfile?.birthdayMonth,
            day: partnerProfile?.birthdayDay,
            shareBirthday: partnerProfile?.shareBirthday ?? false,
            todayKey: todayKey
        )

        var matchedEggIds: [String] = []
        if let fixedId = TimeExceptionSpecialDate.eggID(forCalendarDayKey: calendarDayKey) {
            matchedEggIds.append(fixedId)
        }

        var selfMatches = false
        if let sm = userProfile.birthdayMonth, let sd = userProfile.birthdayDay,
           DisplayNameResolver.isValidBirthday(year: userProfile.birthdayYear, month: sm, day: sd) {
            let effState = loadState(key: "\(selfEffectivePrefix)\(userId)")
            let isEffectiveToday = TimeExceptionPolicy.isUnlimited ||
                (effState.effectiveFromDayKey.map { todayKey >= $0 } ?? false)
            if isEffectiveToday {
                let effMD = Self.effectiveMonthDay(month: sm, day: sd, inYear: currentYear)
                if effMD == targetMonthDay {
                    selfMatches = true
                    matchedEggIds.append("self_birthday")
                }
            }
        }

        var partnerMatches = false
        if isPaired, let pp = partnerProfile, pp.hasSharedBirthday,
           let pm = pp.birthdayMonth, let pd = pp.birthdayDay {
            let effState = loadState(key: "\(partnerEffectivePrefix)\(userId)")
            let isEffectiveToday = TimeExceptionPolicy.isUnlimited ||
                (effState.effectiveFromDayKey.map { todayKey >= $0 } ?? false)
            if isEffectiveToday {
                let effMD = Self.effectiveMonthDay(month: pm, day: pd, inYear: currentYear)
                if effMD == targetMonthDay {
                    partnerMatches = true
                    matchedEggIds.append("partner_birthday")
                }
            }
        }

        guard !matchedEggIds.isEmpty else { return nil }

        let category: TimeExceptionQuoteCategory
        if selfMatches && partnerMatches,
           let sm = userProfile.birthdayMonth, let sd = userProfile.birthdayDay,
           let pm = partnerProfile?.birthdayMonth, let pd = partnerProfile?.birthdayDay,
           sm == pm && sd == pd {
            category = .sharedBirthday
        } else if selfMatches {
            category = .selfBirthday
        } else if partnerMatches {
            category = .partnerBirthday
        } else {
            category = .classic
        }

        let primaryEggId: String = switch category {
        case .sharedBirthday, .selfBirthday: "self_birthday"
        case .partnerBirthday: "partner_birthday"
        case .classic: matchedEggIds[0]
        }

        return TimeExceptionResolvedEntry(
            dateKey: targetMonthDay,
            eggIds: matchedEggIds,
            primaryEggId: primaryEggId,
            category: category,
            selfBirthdayMonth: userProfile.birthdayMonth,
            selfBirthdayDay: userProfile.birthdayDay,
            partnerBirthdayMonth: partnerProfile?.birthdayMonth,
            partnerBirthdayDay: partnerProfile?.birthdayDay
        )
    }

    static func effectiveMonthDay(month: Int, day: Int, inYear year: Int) -> String {
        if month == 2 && day == 29 && !isLeapYear(year) {
            return "02-28"
        }
        return String(format: "%02d-%02d", month, day)
    }

    static func isLeapYear(_ year: Int) -> Bool {
        (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0)
    }

    static func nextDayKey(after dayKey: String) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        guard let date = f.date(from: dayKey),
              let next = Calendar(identifier: .gregorian).date(byAdding: .day, value: 1, to: date) else {
            return dayKey
        }
        return f.string(from: next)
    }

    private func loadState(key: String) -> TimeExceptionBirthdayEffectiveState {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode(TimeExceptionBirthdayEffectiveState.self, from: data) else {
            return TimeExceptionBirthdayEffectiveState()
        }
        return decoded
    }

    private func saveState(_ state: TimeExceptionBirthdayEffectiveState, key: String) {
        if let data = try? JSONEncoder().encode(state) {
            defaults.set(data, forKey: key)
        }
    }
}

struct SharedBirthdayQuoteEntry: Codable, Equatable, Sendable {
    let id: String
    let language: String
    let type: String
    let lines: [String]
    let author: String?
    let work: String
}

struct SharedBirthdayQuotesCatalog: Codable, Sendable {
    let version: Int
    let category: String
    let quotes: [SharedBirthdayQuoteEntry]
}

@MainActor
enum TimeExceptionTextResolver {
    private static let bagKey = "te_birthday_shuffle_bag_v2"
    private static let lastIdKey = "te_birthday_last_id_v2"
    private static let legacyCleanedKey = "te_birthday_v2_migrated"

    private static let fallbackQuote = SharedBirthdayQuoteEntry(
        id: "BIRTHDAY_01",
        language: "zh-Hans",
        type: "literature",
        lines: ["这世界之所以会有无主的东西，", "就因为有人失去了记忆。"],
        author: "王小波",
        work: "万寿寺"
    )

    static func loadSharedCatalog() -> SharedBirthdayQuotesCatalog? {
        guard let url = Bundle.main.url(forResource: "time_exception_quotes", withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        return try? JSONDecoder().decode(SharedBirthdayQuotesCatalog.self, from: data)
    }

    static func nextBirthdayQuote(defaults: UserDefaults = .standard) -> SharedBirthdayQuoteEntry {
        migrateLegacyQuoteCacheIfNeeded(defaults: defaults)
        let quotes = loadSharedCatalog()?.quotes ?? [fallbackQuote]
        guard !quotes.isEmpty else { return fallbackQuote }
        let byId = Dictionary(uniqueKeysWithValues: quotes.map { ($0.id, $0) })

        var bag = (defaults.stringArray(forKey: bagKey) ?? []).filter { byId[$0] != nil }
        let lastId = defaults.string(forKey: lastIdKey)
        if bag.isEmpty {
            var ids = quotes.map(\.id).shuffled()
            if ids.count > 1, let lastId, ids.first == lastId {
                ids.swapAt(0, 1)
            }
            bag = ids
        }

        let nextId = bag.removeFirst()
        defaults.set(bag, forKey: bagKey)
        defaults.set(nextId, forKey: lastIdKey)
        return byId[nextId] ?? fallbackQuote
    }

    static func monologue(from entry: SharedBirthdayQuoteEntry) -> TimeExceptionMonologue {
        let joined = entry.lines.joined(separator: "\n")
        let lang: TimeExceptionLanguage = switch entry.language {
        case "zh-Hant": .traditionalChinese
        case "en": .english
        default: .simplifiedChinese
        }
        let style: TimeExceptionTypeStyle = if entry.lines.count >= 4 || joined.count >= 40 {
            .long
        } else if entry.lines.count >= 3 || joined.count >= 28 {
            .medium
        } else {
            .short
        }
        let attribution: String
        var authorAttr: String? = nil
        var workAttr: String? = nil
        if lang == .english, let author = entry.author, !author.isEmpty {
            authorAttr = author
            workAttr = entry.work
            attribution = "\(author)\n\(entry.work)"
        } else if let author = entry.author, !author.isEmpty {
            attribution = "\(author)《\(entry.work)》"
        } else {
            attribution = "《\(entry.work)》"
        }
        return TimeExceptionMonologue(
            id: entry.id,
            text: joined,
            attribution: attribution,
            language: lang,
            style: style,
            preferredLineBreaks: joined,
            authorAttribution: authorAttr,
            workAttribution: workAttr
        )
    }

    static func resolveSelection(
        entry: TimeExceptionResolvedEntry,
        defaults: UserDefaults = .standard
    ) -> TimeExceptionSelection {
        if entry.category == .classic {
            return TimeExceptionContentStore.nextForPresentation()
        }
        let chosen = nextBirthdayQuote(defaults: defaults)
        let base = TimeExceptionContentStore.nextForPresentation()
        return TimeExceptionSelection(monologue: monologue(from: chosen), dismissal: base.dismissal)
    }

    private static func migrateLegacyQuoteCacheIfNeeded(defaults: UserDefaults) {
        guard !defaults.bool(forKey: legacyCleanedKey) else { return }
        let dict = defaults.dictionaryRepresentation()
        for key in dict.keys {
            if key.hasPrefix("te_first_discovery_v1_") || key.hasPrefix("te_last_template_v1_") {
                defaults.removeObject(forKey: key)
            }
        }
        defaults.set(true, forKey: legacyCleanedKey)
    }
}
