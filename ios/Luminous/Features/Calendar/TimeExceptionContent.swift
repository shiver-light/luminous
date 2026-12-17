import Foundation

enum TimeExceptionLanguage: String, Codable {
    case simplifiedChinese, traditionalChinese, japanese, english, french
}

enum TimeExceptionTypeStyle: String, Codable {
    case short, medium, long
}

struct TimeExceptionMonologue: Identifiable, Equatable {
    let id: String
    let text: String
    let attribution: String
    let language: TimeExceptionLanguage
    let style: TimeExceptionTypeStyle
    let preferredLineBreaks: String
    var authorAttribution: String? = nil
    var workAttribution: String? = nil

    var isOriginal: Bool { attribution == "L" }

    static let all: [Self] = [
        .init(id: "01", text: "不如我哋由頭嚟過。", attribution: "春光乍泄", language: .traditionalChinese,
              style: .short, preferredLineBreaks: "不如我哋由頭嚟過。"),
        .init(id: "02", text: "Meet me in Montauk.", attribution: "Eternal Sunshine of the Spotless Mind", language: .english,
              style: .short, preferredLineBreaks: "Meet me in Montauk."),
        .init(id: "03", text: "今度は今度。今は今。", attribution: "PERFECT DAYS", language: .japanese,
              style: .short, preferredLineBreaks: "今度は今度。\n今は今。"),
        .init(id: "04", text: "Pas de souvenirs. Pas de projets.", attribution: "La Jetée", language: .french,
              style: .medium, preferredLineBreaks: "Pas de souvenirs.\nPas de projets."),
        .init(id: "05", text: "没有人知道今天发生过两次。", attribution: "L", language: .simplifiedChinese,
              style: .medium, preferredLineBreaks: "没有人知道\n今天发生过两次。"),
        .init(id: "06", text: "今天，可以再发生一次。", attribution: "L", language: .simplifiedChinese,
              style: .short, preferredLineBreaks: "今天，可以再发生一次。"),
        .init(id: "07", text: "世界刚刚走了一会儿神。", attribution: "L", language: .simplifiedChinese,
              style: .short, preferredLineBreaks: "世界刚刚走了一会儿神。"),
        .init(id: "08", text: "我们在时间之外见面。", attribution: "L", language: .simplifiedChinese,
              style: .short, preferredLineBreaks: "我们在时间之外见面。"),
        .init(id: "09", text: "为了寻找你，我搬进鸟的眼睛，经常盯着路过的风。", attribution: "路边野餐", language: .simplifiedChinese,
              style: .long, preferredLineBreaks: "为了寻找你，\n我搬进鸟的眼睛，\n经常盯着路过的风。"),
        .init(id: "10", text: "如果有多一張船飛，你會唔會同我一齊走？", attribution: "花樣年華", language: .traditionalChinese,
              style: .long, preferredLineBreaks: "如果有多一張船飛，\n你會唔會同我一齊走？"),
        .init(id: "11", text: "Baby, you are gonna miss that plane.", attribution: "Before Sunset", language: .english,
              style: .medium, preferredLineBreaks: "Baby, you are gonna\nmiss that plane."),
        .init(id: "12", text: "如果记忆也是一个罐头的话，我希望这一罐罐头不会过期。", attribution: "重庆森林", language: .simplifiedChinese,
              style: .long, preferredLineBreaks: "如果记忆也是一个罐头的话，\n我希望这一罐罐头不会过期。")
    ]
}

struct TimeExceptionDismissal: Identifiable, Equatable {
    let id: String
    let text: String

    static let all: [Self] = [
        .init(id: "01", text: "Forgot it."),
        .init(id: "02", text: "Nevermind."),
        .init(id: "03", text: "Let it be."),
        .init(id: "04", text: "As it was."),
        .init(id: "05", text: "Not this time."),
        .init(id: "06", text: "Let it go.")
    ]
}

struct TimeExceptionSelection: Equatable {
    let monologue: TimeExceptionMonologue
    let dismissal: TimeExceptionDismissal
}

struct TimeExceptionShuffleBagState: Codable, Equatable {
    var poolVersion: Int
    var poolIDs: [String]
    var remainingIDs: [String]
    var lastDisplayedID: String?
}

struct TimeExceptionShuffleBag {
    let storageKey: String
    let version: Int
    let ids: [String]
    let defaults: UserDefaults
    let randomIndex: (Int) -> Int

    init(storageKey: String, version: Int = 1, ids: [String], defaults: UserDefaults = .standard,
         randomIndex: @escaping (Int) -> Int = { Int.random(in: 0..<$0) }) {
        self.storageKey = storageKey
        self.version = version
        self.ids = ids
        self.defaults = defaults
        self.randomIndex = randomIndex
    }

    func nextID() -> String? {
        var uniqueIDs = Set<String>()
        let validIDs = ids.filter { uniqueIDs.insert($0).inserted }
        guard !validIDs.isEmpty else { return nil }
        let stored = defaults.data(forKey: storageKey).flatMap { try? JSONDecoder().decode(TimeExceptionShuffleBagState.self, from: $0) }
        var state = stored ?? .init(poolVersion: version, poolIDs: validIDs, remainingIDs: [], lastDisplayedID: nil)
        if state.poolVersion != version || state.poolIDs != validIDs {
            let stillValid = Set(validIDs)
            var seen = Set<String>()
            state.remainingIDs = state.remainingIDs.filter { stillValid.contains($0) && seen.insert($0).inserted }
            let newIDs = validIDs.filter { !state.poolIDs.contains($0) && !seen.contains($0) }
            state.remainingIDs += newIDs
            state.poolVersion = version
            state.poolIDs = validIDs
            if let last = state.lastDisplayedID, !stillValid.contains(last) { state.lastDisplayedID = nil }
        }
        if state.remainingIDs.isEmpty {
            state.remainingIDs = shuffled(validIDs)
            if state.remainingIDs.count > 1, state.remainingIDs[0] == state.lastDisplayedID,
               let alternative = state.remainingIDs.indices.first(where: { state.remainingIDs[$0] != state.lastDisplayedID }) {
                state.remainingIDs.swapAt(0, alternative)
            }
        }
        let next = state.remainingIDs.removeFirst()
        state.lastDisplayedID = next
        if let data = try? JSONEncoder().encode(state) { defaults.set(data, forKey: storageKey) }
        return next
    }

    private func shuffled(_ values: [String]) -> [String] {
        var result = values
        guard result.count > 1 else { return result }
        for index in stride(from: result.count - 1, through: 1, by: -1) {
            let draw = min(max(randomIndex(index + 1), 0), index)
            result.swapAt(index, draw)
        }
        return result
    }
}

struct TimeExceptionContentStore {
    let defaults: UserDefaults
    let monologueRandomIndex: (Int) -> Int
    let dismissalRandomIndex: (Int) -> Int

    init(defaults: UserDefaults = .standard,
         monologueRandomIndex: @escaping (Int) -> Int = { Int.random(in: 0..<$0) },
         dismissalRandomIndex: @escaping (Int) -> Int = { Int.random(in: 0..<$0) }) {
        self.defaults = defaults
        self.monologueRandomIndex = monologueRandomIndex
        self.dismissalRandomIndex = dismissalRandomIndex
    }

    static func nextForPresentation() -> TimeExceptionSelection {
        // A launch-only preview override keeps UI tests independent of the real shuffle bags.
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-timeExceptionPreviewQuoteID"),
           arguments.indices.contains(index + 1),
           let quoteIndex = Int(arguments[index + 1]), TimeExceptionMonologue.all.indices.contains(quoteIndex) {
            let dismissalIndex: Int
            if let phraseIndex = arguments.firstIndex(of: "-timeExceptionPreviewDismissalID"),
               arguments.indices.contains(phraseIndex + 1),
               let parsed = Int(arguments[phraseIndex + 1]), TimeExceptionDismissal.all.indices.contains(parsed) {
                dismissalIndex = parsed
            } else {
                dismissalIndex = 0
            }
            return .init(monologue: TimeExceptionMonologue.all[quoteIndex],
                         dismissal: TimeExceptionDismissal.all[dismissalIndex])
        }
        return Self().next()
    }

    func next() -> TimeExceptionSelection {
        let quoteID = TimeExceptionShuffleBag(storageKey: "timeException.monologueBag", ids: TimeExceptionMonologue.all.map(\.id),
                                              defaults: defaults, randomIndex: monologueRandomIndex).nextID()
        let dismissalID = TimeExceptionShuffleBag(storageKey: "timeException.dismissalBag", ids: TimeExceptionDismissal.all.map(\.id),
                                                  defaults: defaults, randomIndex: dismissalRandomIndex).nextID()
        return .init(monologue: TimeExceptionMonologue.all.first { $0.id == quoteID } ?? TimeExceptionMonologue.all[0],
                     dismissal: TimeExceptionDismissal.all.first { $0.id == dismissalID } ?? TimeExceptionDismissal.all[0])
    }
}
