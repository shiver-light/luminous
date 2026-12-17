package app.luminous.core.auth

import kotlinx.serialization.Serializable

@Serializable
data class UserProfile(
    val nickname: String? = null,
    val birthdayYear: Int? = null,
    val birthdayMonth: Int? = null,
    val birthdayDay: Int? = null,
    val shareBirthday: Boolean = false,
    val revision: Long = 0L,
    val updatedAt: String? = null,
) {
    val hasBirthday: Boolean
        get() = birthdayMonth != null &&
            birthdayDay != null &&
            DisplayNameResolver.isValidBirthday(birthdayMonth, birthdayDay, birthdayYear)
}

@Serializable
data class PartnerProfile(
    val nickname: String? = null,
    val birthdayYear: Int? = null,
    val birthdayMonth: Int? = null,
    val birthdayDay: Int? = null,
    val shareBirthday: Boolean = false,
) {
    val hasSharedBirthday: Boolean
        get() = shareBirthday &&
            birthdayMonth != null &&
            birthdayDay != null &&
            DisplayNameResolver.isValidBirthday(birthdayMonth, birthdayDay, birthdayYear)
}

object DisplayNameResolver {
    private val invalidPlaceholders = setOf(
        "未有名姓", "未设置", "Anonymous", "Unknown", "null", "undefined",
    )

    fun sanitizeNickname(raw: String?): String? {
        val trimmed = raw?.trim() ?: return null
        if (trimmed.isEmpty() || trimmed in invalidPlaceholders) return null
        return trimmed.take(24)
    }

    fun profileDisplayName(nickname: String?): String =
        sanitizeNickname(nickname) ?: "未有名姓"

    fun partnerProfileDisplayName(nickname: String?): String =
        sanitizeNickname(nickname) ?: "未有名姓"

    fun homeSelfLabel(nickname: String?): String =
        sanitizeNickname(nickname) ?: "我"

    fun homePartnerLabel(nickname: String?): String =
        sanitizeNickname(nickname) ?: "你"

    fun artworkSigner(nickname: String?, bothUnnamed: Boolean, fallbackIndex: String): String {
        val clean = sanitizeNickname(nickname)
        if (clean != null) return clean
        return if (bothUnnamed) fallbackIndex else "未有名姓"
    }

    fun isValidBirthday(month: Int, day: Int, year: Int? = null): Boolean {
        if (year != null && year !in 1900..2100) return false
        return month in 1..12 && day in 1..daysInMonth(month, year)
    }

    fun daysInMonth(month: Int, year: Int? = null): Int = when (month) {
        2 -> if (year != null) {
            val leap = (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0)
            if (leap) 29 else 28
        } else 29
        4, 6, 9, 11 -> 30
        else -> 31
    }

    fun formatNumericBirthday(month: Int?, day: Int?, year: Int? = null): String {
        if (month == null || day == null || !isValidBirthday(month, day, year)) return "未设置"
        return if (year != null) {
            "%04d 年 %02d 月 %02d 日".format(year, month, day)
        } else {
            "%02d 月 %02d 日".format(month, day)
        }
    }

    fun formatChineseBirthday(month: Int, day: Int): String =
        "${chineseNumber(month)}月${chineseNumber(day)}日"

    private fun chineseNumber(value: Int): String {
        val digits = listOf("零", "一", "二", "三", "四", "五", "六", "七", "八", "九")
        return when {
            value <= 0 -> value.toString()
            value < 10 -> digits[value]
            value == 10 -> "十"
            value < 20 -> "十${digits[value % 10]}"
            value % 10 == 0 -> "${digits[value / 10]}十"
            else -> "${digits[value / 10]}十${digits[value % 10]}"
        }
    }
}
