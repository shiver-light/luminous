package app.luminous.features.journal

import app.luminous.core.time.Clock
import app.luminous.core.time.SystemClock
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.ZoneId

data class YearMonthKey(
    val year: Int,
    val month: Int,
) : Comparable<YearMonthKey> {
    override fun compareTo(other: YearMonthKey): Int =
        if (year != other.year) year.compareTo(other.year) else month.compareTo(other.month)

    fun dayKey(day: Int): String =
        String.format("%04d-%02d-%02d", year, month, day)

    fun daysInMonth(): Int =
        java.time.YearMonth.of(year, month).lengthOfMonth()

    fun firstDayLeadingEmptyCells(firstDayOfWeek: DayOfWeek = DayOfWeek.SUNDAY): Int {
        val firstDate = LocalDate.of(year, month, 1)
        return (firstDate.dayOfWeek.value - firstDayOfWeek.value + 7) % 7
    }

    companion object {
        fun from(date: LocalDate): YearMonthKey = YearMonthKey(date.year, date.monthValue)
    }
}

class CalendarMonthNavigation(
    private val clock: Clock = SystemClock,
    private val zoneProvider: () -> ZoneId = { ZoneId.systemDefault() },
) {
    private var followsCurrentMonth = true
    var selected: YearMonthKey = currentMonth()
        private set
    var pickerYear: Int = selected.year
        private set

    fun currentMonth(): YearMonthKey =
        YearMonthKey.from(clock.now().atZone(zoneProvider()).toLocalDate())

    val isCurrentMonth: Boolean
        get() = selected == currentMonth()

    val canAdvance: Boolean
        get() = selected < currentMonth()

    fun shift(months: Long): Boolean {
        val base = java.time.YearMonth.of(selected.year, selected.month).plusMonths(months)
        val target = YearMonthKey(base.year, base.monthValue)
        val current = currentMonth()
        if (target.year < 1 || target > current) return false
        selected = target
        pickerYear = target.year
        followsCurrentMonth = target == current
        return true
    }

    fun selectMonth(year: Int, month: Int): Boolean {
        if (year < 1 || month !in 1..12) return false
        val target = YearMonthKey(year, month)
        val current = currentMonth()
        if (target > current) return false
        selected = target
        pickerYear = year
        followsCurrentMonth = target == current
        return true
    }

    fun returnToCurrentMonth() {
        val current = currentMonth()
        selected = current
        pickerYear = current.year
        followsCurrentMonth = true
    }

    fun syncWithClock() {
        val current = currentMonth()
        if (followsCurrentMonth || selected > current) {
            returnToCurrentMonth()
        } else if (pickerYear > current.year) {
            pickerYear = current.year
        }
    }
}
