package dev.svindland.stadig.macro.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull

/** What's said about choosing a phase, beside iOS's own words (PlanView.swift, MiniCutLength.swift). */
class ChooserTextTest {
    private val strings = XmlStrings()
    private val monthFirst = DayPatterns(dayAndMonth = "MMM d", weekdayAndDay = "EEE, MMM d")

    /** Swift's own names for the phases, a diet break too, which isn't in the list to choose from. */
    @Test
    fun everyPhaseSaysWhatItIs() {
        val said =
            mapOf(
                "cut" to "Lose fat steadily over a few months.",
                "miniCut" to "A short, hard cut of 2 to 6 weeks: for a trip, or to finish a long run.",
                "maintenance" to "Hold weight; train and recover well.",
                "dietBreak" to "Calories back to maintenance for a week or two inside a cut.",
                "reverseDiet" to "Raise calories gradually after a long diet while weight stays steady.",
                "recomp" to "Around maintenance with high protein: lose fat and build muscle slowly.",
                "leanBulk" to "A slow surplus to build muscle with little fat.",
            )
        for ((kind, words) in said) assertEquals(words, ChooserText.explanation(kind, strings))
        for (kind in PlanFixtures.CHOOSER.kinds) assertNotNull(ChooserText.explanation(kind.id, strings), kind.id)
        assertNull(ChooserText.explanation("somethingNew", strings))
    }

    @Test
    fun theListSaysWhoseTargetsItsPhaseHas() {
        assertEquals(
            "Your own choice over the recommendation. Targets still adapt each week from your logs and weigh-ins.",
            ChooserText.detail(PlanFixtures.CHOOSER, strings),
        )
        assertEquals(
            "Your own choice over the recommendation. Its targets take over from yours, and adapt each week from " +
                "your logs and weigh-ins.",
            ChooserText.detail(PlanFixtures.CHOOSER.copy(own = true), strings),
        )
    }

    @Test
    fun aMiniCutSaysWhenItEnds() {
        fun dates(
            length: MacroCutLength,
            patterns: DayPatterns = monthFirst,
            words: Locale = Locale.US,
        ) = ChooserText.dates(length, strings, patterns, words)
        val weeks = MacroCutLength("weeks.2", "2 weeks", end = "2027-01-01", trip = false, chosen = false)
        assertEquals("From today to Fri, Jan 1.", dates(weeks))
        val trip = weeks.copy(id = "trip", end = "2026-12-24", trip = true)
        assertEquals("From today to Thu, Dec 24, the day before your trip.", dates(trip))
        val dayFirst = DayPatterns(dayAndMonth = "d MMM", weekdayAndDay = "EEE d MMM")
        assertEquals("From today to Fri 1 Jan.", dates(weeks, dayFirst, Locale.UK))
    }
}
