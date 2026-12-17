import Foundation

struct UserProfile: Codable, Equatable, Sendable {
    var nickname: String?
    var birthdayYear: Int?
    var birthdayMonth: Int?
    var birthdayDay: Int?
    var shareBirthday: Bool
    var revision: Int64
    var updatedAt: String?

    init(
        nickname: String? = nil,
        birthdayYear: Int? = nil,
        birthdayMonth: Int? = nil,
        birthdayDay: Int? = nil,
        shareBirthday: Bool = false,
        revision: Int64 = 0,
        updatedAt: String? = nil
    ) {
        self.nickname = nickname
        self.birthdayYear = birthdayYear
        self.birthdayMonth = birthdayMonth
        self.birthdayDay = birthdayDay
        self.shareBirthday = shareBirthday && birthdayMonth != nil && birthdayDay != nil
        self.revision = revision
        self.updatedAt = updatedAt
    }

    var hasBirthday: Bool {
        guard let m = birthdayMonth, let d = birthdayDay else { return false }
        return DisplayNameResolver.isValidBirthday(year: birthdayYear, month: m, day: d)
    }
}

struct PartnerProfile: Codable, Equatable, Sendable {
    let nickname: String?
    let birthdayYear: Int?
    let birthdayMonth: Int?
    let birthdayDay: Int?
    let shareBirthday: Bool

    var hasSharedBirthday: Bool {
        guard shareBirthday, let m = birthdayMonth, let d = birthdayDay else { return false }
        return DisplayNameResolver.isValidBirthday(year: birthdayYear, month: m, day: d)
    }
}

enum DisplayNameResolver {
    private static let invalidPlaceholders: Set<String> = [
        "未有名姓", "未设置", "Anonymous", "Unknown", "null", "undefined"
    ]

    static func sanitizeNickname(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !invalidPlaceholders.contains(trimmed) else {
            return nil
        }
        return String(trimmed.prefix(24))
    }

    static func profileDisplayName(_ nickname: String?) -> String {
        sanitizeNickname(nickname) ?? "未有名姓"
    }

    static func partnerProfileDisplayName(_ nickname: String?) -> String {
        sanitizeNickname(nickname) ?? "未有名姓"
    }

    static func homeSelfLabel(_ nickname: String?) -> String {
        sanitizeNickname(nickname) ?? "我"
    }

    static func homePartnerLabel(_ nickname: String?) -> String {
        sanitizeNickname(nickname) ?? "你"
    }

    static func artworkSigner(_ nickname: String?, bothUnnamed: Bool, fallbackIndex: String) -> String {
        if let clean = sanitizeNickname(nickname) {
            return clean
        }
        return bothUnnamed ? fallbackIndex : "未有名姓"
    }

    static func isValidBirthday(year: Int? = nil, month: Int, day: Int) -> Bool {
        guard (1...12).contains(month), (1...31).contains(day) else { return false }
        if let year, !(1900...2100).contains(year) { return false }
        return day <= daysInMonth(month, year: year)
    }

    static func daysInMonth(_ month: Int, year: Int? = nil) -> Int {
        switch month {
        case 2:
            if let year {
                let leap = (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0)
                return leap ? 29 : 28
            }
            return 29
        case 4, 6, 9, 11: return 30
        default: return 31
        }
    }

    static func formatNumericBirthday(year: Int? = nil, month: Int?, day: Int?) -> String {
        guard let month, let day, isValidBirthday(year: year, month: month, day: day) else {
            return "未设置"
        }
        if let year {
            return String(format: "%04d 年 %02d 月 %02d 日", year, month, day)
        }
        return String(format: "%02d 月 %02d 日", month, day)
    }

    static func formatChineseBirthday(month: Int, day: Int) -> String {
        "\(chineseNumber(month))月\(chineseNumber(day))日"
    }

    private static func chineseNumber(_ value: Int) -> String {
        let digits = ["零", "一", "二", "三", "四", "五", "六", "七", "八", "九"]
        if value <= 0 { return "\(value)" }
        if value < 10 { return digits[value] }
        if value == 10 { return "十" }
        if value < 20 { return "十\(digits[value % 10])" }
        let tens = value / 10
        let ones = value % 10
        if ones == 0 {
            return "\(digits[tens])十"
        }
        return "\(digits[tens])十\(digits[ones])"
    }
}
