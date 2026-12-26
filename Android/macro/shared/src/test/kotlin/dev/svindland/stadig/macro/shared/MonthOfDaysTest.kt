package dev.svindland.stadig.macro.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** The month that foods are taken to days of. December 2026 begins on a Tuesday. */
class MonthOfDaysTest {
    @Test
    fun aMonthBeginsOnItsOwnWeekday() {
        val month = MonthOfDays.of("2026-12-14", Locale.US)
        assertEquals("2026-12-01", month.first)
        assertEquals(listOf("S", "M", "T", "W", "T", "F", "S"), month.weekdays)
        assertEquals(listOf(null, null, "2026-12-01"), month.weeks[0].take(3))
        assertEquals(listOf("2026-12-31", null, null), month.weeks.last().drop(4))
        assertEquals(31, month.weeks.flatten().count { it != null })
        assertEquals(setOf(7), month.weeks.map { it.size }.toSet())
    }

    @Test
    fun aWeekBeginsWhereTheLocaleHasItBegin() {
        val month = MonthOfDays.of("2026-12-14", Locale.UK)
        assertEquals(listOf("M", "T", "W", "T", "F", "S", "S"), month.weekdays)
        assertNull(month.weeks[0][0])
        assertEquals("2026-12-01", month.weeks[0][1])
    }

    /** One that fills its weeks has none that's empty. */
    @Test
    fun februaryCanBeFourWholeWeeks() {
        val month = MonthOfDays.of("2027-02-28", Locale.UK)
        assertEquals(4, month.weeks.size)
        assertEquals(listOf("2027-02-01", "2027-02-28"), month.weeks.flatten().let { listOf(it.first(), it.last()) })
    }

    @Test
    fun theMonthsAroundItGoOverTheYearsEnd() {
        val december = MonthOfDays.of("2026-12-31", Locale.US)
        assertEquals("2027-01-01", december.next)
        assertEquals("2026-12-01", MonthOfDays.of(december.next, Locale.US).previous)
    }
}
