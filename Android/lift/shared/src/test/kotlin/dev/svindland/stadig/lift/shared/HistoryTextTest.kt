package dev.svindland.stadig.lift.shared

import java.time.ZoneId
import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals

/** The sentences of History and of a session in full, each iOS's own English (ProgressTab.swift). */
class HistoryTextTest {
    private val strings = XmlStrings()
    private val uk = Locale.UK
    private val patterns = HistoryPatterns("MMMM y", "EEEE d", "HH:mm", ZoneId.of("Europe/Oslo"))
    private val month = golden<HistoryScreen>("history-screen.json").months.first()
    private val session = month.rows.first { it.kind == "session" }
    private val activity = month.rows.first { it.kind == "activity" }
    private val detail = golden<SessionDetailScreen>("session-detail.json")

    @Test
    fun oneSessionIsSingular() {
        assertEquals("2 sessions · 2 activities", HistoryText.counts(2, 2, strings))
        assertEquals("1 session · 1 activity", HistoryText.counts(1, 1, strings))
        assertEquals("0 sessions · 0 activities", HistoryText.counts(0, 0, strings))
        assertEquals(
            "18:00 · 60 min · 1 set",
            HistoryText.row(session.copy(sets = 1, device = null), patterns, strings, uk),
        )
        assertEquals("14 work sets across 5 exercises", HistoryText.everySet(14, 5, strings))
        assertEquals("1 work set across 1 exercise", HistoryText.everySet(1, 1, strings))
    }

    /** With what it was done on when that isn't this phone, and with the app an activity came from. */
    @Test
    fun aRowReadsAsIOSWritesIt() {
        assertEquals("18:00 · 60 min · 3 sets · Apple Watch", HistoryText.row(session, patterns, strings, uk))
        assertEquals("18:00 · 60 min · 3 sets", HistoryText.row(session.copy(device = null), patterns, strings, uk))
        assertEquals(
            "17:30 · 60 min · effort 7 · Health Connect (Rock Log)",
            HistoryText.row(activity, patterns, strings, uk),
        )
        assertEquals(
            "17:30 · 60 min · effort 7 · Health Connect",
            HistoryText.row(activity.copy(source = ""), patterns, strings, uk),
            "One without a name there",
        )
        assertEquals(
            "17:30 · 60 min · effort 7",
            HistoryText.row(activity.copy(source = null), patterns, strings, uk),
        )
    }

    /** By the person's own clock, where the phone is now. */
    @Test
    fun aTimeIsThePhones() {
        val there = patterns.copy(time = "h:mm a", zone = ZoneId.of("America/New_York"))
        assertEquals("12:00 pm · 60 min · 3 sets · Apple Watch", HistoryText.row(session, there, strings, uk))
    }

    @Test
    fun aRowIsSaidWhole() {
        assertEquals(
            "Tuesday 15, Upper A, 18:00, 60 min, 3 sets, Apple Watch",
            HistoryText.rowSpoken(session, patterns, strings, uk),
        )
    }

    @Test
    fun aMonthHasItsYear() {
        assertEquals("December 2026", HistoryText.month(month, patterns, uk))
        assertEquals("12", DayText.number("2026-11-12", uk))
    }

    @Test
    fun aSessionsDayIsOverItsTitle() {
        val days = DayPatterns("d MMM", "EEE d MMM", "d MMM y")
        assertEquals("History · Thu 12 Nov", HistoryText.eyebrow("2026-11-12", strings, days, uk))
    }

    @Test
    fun cardioIsWhatWasDone() {
        assertEquals(
            listOf("Level 8 · 120 floors · 15 min · avg 142 bpm", "10 min"),
            detail.cardio.map { HistoryText.cardio(it, strings) },
        )
    }

    /** Without a thermometer's reading there's the time alone. */
    @Test
    fun theSaunaIsItsMinutes() {
        val sauna = DetailHeatView("Sauna", 12.5, temperature = 80, fahrenheit = false, rating = null)
        assertEquals("12.5 min at 80°C", HistoryText.heat(sauna, strings, uk))
        val hot = sauna.copy(minutes = 12.0, temperature = 176, fahrenheit = true)
        assertEquals("12 min at 176°F", HistoryText.heat(hot, strings, uk))
        assertEquals("12,5 min", HistoryText.heat(sauna.copy(temperature = null), strings, Locale.GERMANY))
    }
}
