package dev.svindland.stadig.lift.shared

import java.time.Instant
import java.time.ZoneId
import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals

/** Days in words, as iOS's Format.day makes them in the locale the app's words are in with the device's region. */
class DayTextTest {
    private val strings = XmlStrings()
    private val uk = Locale.UK
    private val us = Locale.US

    @Test
    fun aDayWithItsMonth() {
        assertEquals("Thu 10 Dec", DayText.day("2026-12-10", DAY_FIRST, uk))
        assertEquals("Thu, Dec 10", DayText.day("2026-12-10", MONTH_FIRST, us))
        assertEquals("Thu 10 Dec", DayText.day("2026-12-10", DAY_FIRST, Locale.forLanguageTag("en-NO")))
    }

    @Test
    fun aDayWithItsYear() {
        assertEquals("10 Dec 2026", DayText.date("2026-12-10", uk))
        assertEquals("Dec 10, 2026", DayText.date("2026-12-10", us))
    }

    /** The phone's own shape for it, which has its clock's 24 hours or its AM and PM, where the person is. */
    @Test
    fun aMomentWhereThePersonIs() {
        val noonInOslo = Instant.parse("2026-12-16T11:00:00Z").toEpochMilli()
        val oslo = ZoneId.of("Europe/Oslo")
        assertEquals("16 Dec 2026, 12:00", DayText.moment(noonInOslo, oslo, "d MMM y, HH:mm", uk))
        assertEquals("Dec 16, 2026, 12:00 PM", DayText.moment(noonInOslo, oslo, "MMM d, y, h:mm a", us))
    }

    /** A picked day and time are a moment there; one the clocks skip is the hour after it. */
    @Test
    fun aPickedTimeIsAMoment() {
        val oslo = ZoneId.of("Europe/Oslo")
        assertEquals(Instant.parse("2026-12-15T17:30:00Z").toEpochMilli(), DayText.millis("2026-12-15", 18, 30, oslo))
        assertEquals(Instant.parse("2026-03-29T01:30:00Z").toEpochMilli(), DayText.millis("2026-03-29", 2, 30, oslo))
    }

    /** With no weekday: when the block ends, and the days under an estimate's line. */
    @Test
    fun aDayAndItsMonthAlone() {
        assertEquals("20 Dec", DayText.dayAndMonth("2026-12-20", DAY_FIRST, uk))
        assertEquals("Dec 20", DayText.dayAndMonth("2026-12-20", MONTH_FIRST, us))
        assertEquals("4 Nov", DayText.dayAndMonth("2026-11-04", DAY_FIRST, Locale.forLanguageTag("en-NO")))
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

    /** Their dates with a year are "7/12/2026", "07-Dec-2026" and "07 Dec 2026" in some versions of Java's data. This isn't made of those. */
    @Test
    fun aDayInNewZealandIndiaAndBelgium() {
        for (tag in listOf("en-NZ", "en-IN", "en-BE")) {
            val locale = Locale.forLanguageTag(tag)
            assertEquals("Mon 7 Dec", DayText.day("2026-12-07", DAY_FIRST, locale), tag)
            assertEquals("7 Dec", DayText.dayAndMonth("2026-12-07", DAY_FIRST, locale), tag)
            assertEquals("7 Dec – 13 Dec", DayText.range("2026-12-07", "2026-12-13", strings, DAY_FIRST, locale), tag)
        }
    }

    @Test
    fun aWeekday() {
        assertEquals("Mon", DayText.weekday("2026-12-07", uk))
        assertEquals("Monday", DayText.weekdayName("2026-12-07", uk))
    }
}

/** What the phone's own shape for a day and its month is in the United Kingdom and Norway, and in the United States. */
internal const val DAY_FIRST = "d MMM"
internal const val MONTH_FIRST = "MMM d"
