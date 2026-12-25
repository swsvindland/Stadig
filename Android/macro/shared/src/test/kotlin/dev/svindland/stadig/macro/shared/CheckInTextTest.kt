package dev.svindland.stadig.macro.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals

/** What's said about the week's check-in, beside iOS's own words (PlanView.swift, WeekQuestions.swift). */
class CheckInTextTest {
    private val strings = XmlStrings()
    private val monthFirst = DayPatterns(dayAndMonth = "MMM d", weekdayAndDay = "EEE, MMM d")

    private fun title(
        next: MacroNextCheckIn,
        patterns: DayPatterns = monthFirst,
        words: Locale = Locale.US,
    ) = CheckInText.next(next, strings, patterns, words)

    @Test
    fun theNextOneIsSaidByHowNearItIs() {
        val sunday = MacroNextCheckIn("2026-12-20", MacroNextCheckIns.WEEK, keepsYours = false)
        assertEquals("Check-in Sunday", title(sunday))
        assertEquals("Check-in today", title(sunday.copy(on = MacroNextCheckIns.TODAY)))
        val later = MacroNextCheckIn("2026-12-28", MacroNextCheckIns.LATER, keepsYours = false)
        assertEquals("Check-in Mon, Dec 28", title(later))
        val dayFirst = DayPatterns(dayAndMonth = "d MMM", weekdayAndDay = "EEE d MMM")
        assertEquals("Check-in Mon 28 Dec", title(later, dayFirst, Locale.UK))
        // One a newer Swift would say in another way still has its day.
        assertEquals("Check-in Mon, Dec 28", title(later.copy(on = "someday")))
    }

    @Test
    fun whatItDoesToTheTargets() {
        val next = checkNotNull(PlanFixtures.RUNNING.nextCheckIn)
        assertEquals("Targets adjust to your trend", CheckInText.does(next, strings))
        assertEquals(
            "Learns your maintenance; keeps your targets",
            CheckInText.does(next.copy(keepsYours = true), strings),
        )
    }

    @Test
    fun aChipSaysItsQuestion() {
        val question = checkNotNull(PlanFixtures.CHECK_INS.rows[0].questions).questions.first()
        assertEquals(
            listOf("How hungry: Not really", "How hungry: Some", "How hungry: A lot", "How hungry: All the time"),
            question.choices.map { CheckInText.spoken(question, it, strings) },
        )
    }

    @Test
    fun aLongListSaysHowMuchOfItIsThere() {
        val some = PlanFixtures.CHECK_INS
        assertEquals(
            "The last 8",
            CheckInText.howMany(some.copy(rows = List(8) { some.rows[0] }, more = true), strings),
        )
        assertEquals(null, CheckInText.howMany(some.copy(more = false), strings))
    }
}
