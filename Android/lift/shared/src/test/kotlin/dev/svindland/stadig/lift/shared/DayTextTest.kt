package dev.svindland.stadig.lift.shared

import java.time.Instant
import java.time.ZoneId
import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/** Days in words, as iOS's Format.day makes them in the locale the app's words are in with the device's region. */
class DayTextTest {
    private val strings = XmlStrings()
    private val uk = Locale.UK
    private val us = Locale.US

    @Test
    fun aDayWithItsMonth() {
        assertEquals("Thu 10 Dec", DayText.day("2026-12-10", DAY_FIRST, uk))
        assertEquals("Thu, Dec 10", DayText.day("2026-12-10", MONTH_FIRST, us))
        assertEquals("Thu, 10 Dec", DayText.day("2026-12-10", DAY_FIRST_WITH_COMMA, Locale.forLanguageTag("en-NO")))
    }

    @Test
    fun aDayWithItsYear() {
        assertEquals("10 Dec 2026", DayText.date("2026-12-10", DAY_FIRST, uk))
        assertEquals("Dec 10, 2026", DayText.date("2026-12-10", MONTH_FIRST, us))
    }

    /** The phone's own shape for it, which has its clock's 24 hours or its AM and PM, where the person is. */
    @Test
    fun aMomentWhereThePersonIs() {
        val noonInOslo = Instant.parse("2026-12-16T11:00:00Z").toEpochMilli()
        val oslo = ZoneId.of("Europe/Oslo")
        assertEquals("16 Dec 2026, 12:00", DayText.moment(noonInOslo, oslo, "d MMM y, HH:mm", uk))
        assertEquals("Dec 16, 2026, 12:00 PM", DayText.moment(noonInOslo, oslo, "MMM d, y, h:mm a", us))
    }

    /** With no weekday: when the block ends, and the days under an estimate's line. */
    @Test
    fun aDayAndItsMonthAlone() {
        assertEquals("20 Dec", DayText.dayAndMonth("2026-12-20", DAY_FIRST, uk))
        assertEquals("Dec 20", DayText.dayAndMonth("2026-12-20", MONTH_FIRST, us))
        assertEquals("4 Nov", DayText.dayAndMonth("2026-11-04", DAY_FIRST_WITH_COMMA, Locale.forLanguageTag("en-NO")))
    }

    /** From a damaged record, as Swift writes them. The page they're on is drawn. */
    @Test
    fun aDayFarOutOfAnyCalendarIsStillWritten() {
        assertEquals("1 Feb 506713", DayText.date("506713-02-01", DAY_FIRST, uk))
        assertEquals("14 Dec", DayText.dayAndMonth("-5947-12-14", DAY_FIRST, uk))
        for (day in listOf("506713-02-01", "-5947-12-14", "7-01-01", "99999999999999-01-01", "nan")) {
            for (words in listOf(DayText.weekday(day, uk), DayText.weekdayName(day, uk), DayText.until(day, uk))) {
                assertTrue(words.isNotBlank(), day)
            }
        }
    }

    @Test
    fun theLastDayOfAPeriod() {
        assertEquals("Sun 20", DayText.until("2026-12-20", uk))
        assertEquals("Sun 20", DayText.until("2026-12-20", us))
    }

    @Test
    fun aWeekFromItsMondayToItsSunday() {
        assertEquals("7 Dec – 13 Dec", DayText.range("2026-12-07", "2026-12-13", strings, DAY_FIRST, uk))
        assertEquals("Dec 7 – Dec 13", DayText.range("2026-12-07", "2026-12-13", strings, MONTH_FIRST, us))
        assertEquals("28 Dec – 3 Jan", DayText.range("2026-12-28", "2027-01-03", strings, DAY_FIRST, uk))
    }

    @Test
    fun aWeekday() {
        assertEquals("Mon", DayText.weekday("2026-12-07", uk))
        assertEquals("Monday", DayText.weekdayName("2026-12-07", uk))
    }
}

/** What the phone's own shapes for a day and its month are: in the United Kingdom, in Norway, and in the United States. */
internal val DAY_FIRST = DayPatterns(dayAndMonth = "d MMM", weekday = "EEE d MMM", date = "d MMM y")
internal val DAY_FIRST_WITH_COMMA = DayPatterns(dayAndMonth = "d MMM", weekday = "EEE, d MMM", date = "d MMM y")
internal val MONTH_FIRST = DayPatterns(dayAndMonth = "MMM d", weekday = "EEE, MMM d", date = "MMM d, y")
