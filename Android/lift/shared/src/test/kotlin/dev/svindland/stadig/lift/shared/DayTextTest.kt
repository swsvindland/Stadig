package dev.svindland.stadig.lift.shared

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
        assertEquals("Thu 10 Dec", DayText.day("2026-12-10", uk))
        assertEquals("Thu, Dec 10", DayText.day("2026-12-10", us))
        assertEquals("Thu 10 Dec", DayText.day("2026-12-10", Locale.forLanguageTag("en-NO")))
    }

    @Test
    fun aDayWithItsYear() {
        assertEquals("10 Dec 2026", DayText.date("2026-12-10", uk))
        assertEquals("Dec 10, 2026", DayText.date("2026-12-10", us))
    }

    @Test
    fun theLastDayOfAPeriod() {
        assertEquals("Sun 20", DayText.until("2026-12-20", uk))
        assertEquals("Sun 20", DayText.until("2026-12-20", us))
    }

    @Test
    fun aWeekFromItsMondayToItsSunday() {
        assertEquals("7 Dec – 13 Dec", DayText.range("2026-12-07", "2026-12-13", strings, uk))
        assertEquals("Dec 7 – Dec 13", DayText.range("2026-12-07", "2026-12-13", strings, us))
        assertEquals("28 Dec – 3 Jan", DayText.range("2026-12-28", "2027-01-03", strings, uk))
    }

    @Test
    fun aWeekday() {
        assertEquals("Mon", DayText.weekday("2026-12-07", uk))
        assertEquals("Monday", DayText.weekdayName("2026-12-07", uk))
    }
}
