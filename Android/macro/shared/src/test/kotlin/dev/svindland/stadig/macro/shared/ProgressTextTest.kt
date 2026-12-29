package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.swift.BridgeProblem
import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** Progress's sentences, word for word as iOS has them (ProgressTab.swift), from the numbers Swift sends. */
class ProgressTextTest {
    private val strings = XmlStrings()
    private val us = Locale.US
    private val monthFirst = DayPatterns(dayAndMonth = "MMM d", weekdayAndDay = "EEE, MMM d")
    private val norwegian = Locale.forLanguageTag("nb-NO")

    @Test
    fun theEyebrowSaysWhereThePlanIs() {
        assertEquals("Cut, week 2 of 4", ProgressText.eyebrow(ProgressFixtures.CUT.place, strings))
        assertEquals("Assessment, day 9 of 21", ProgressText.eyebrow(ProgressFixtures.ASSESSMENT.place, strings))
        assertEquals("Your trend", ProgressText.eyebrow(ProgressFixtures.OWN.place, strings))
        assertEquals("Your trend", ProgressText.eyebrow(null, strings))
        assertEquals("Your trend", ProgressText.eyebrow(MacroProgressPlace("somethingNew", "Cut", 1, 2), strings))
    }

    // The weight

    @Test
    fun aWeeksChangeHasItsSign() {
        val change = MacroWeight("-0.40", "kg")
        assertEquals("kg a week", ProgressText.aWeek(change, strings))
        assertEquals("−0.40 kg a week", ProgressText.weekly(change, strings, us))
        assertEquals("−0,40 kg a week", ProgressText.weekly(change, strings, norwegian))
        assertEquals("+0.25 lb a week", ProgressText.weekly(MacroWeight("+0.25", "lb"), strings, us))
    }

    private fun sentence(
        kind: String,
        locale: Locale = us,
        without: (MacroPaceSentence) -> MacroPaceSentence = { it },
    ) = ProgressText.sentence(
        without(
            MacroPaceSentence(
                kind,
                target = MacroWeight("80.5", "kg"),
                day = "2027-01-17",
                phase = "cut",
                rate = MacroWeight("-0.40", "kg"),
            ),
        ),
        strings,
        monthFirst,
        us,
        locale,
    )

    @Test
    fun everySentenceIsIOSs() {
        val said =
            mapOf(
                MacroPaceSentences.OWN_HOLDING_SO_FAR to
                    "Your own targets aim to hold steady, from maintenance so far.",
                MacroPaceSentences.OWN_HOLDING to "Holding steady, as your own targets aim to.",
                MacroPaceSentences.OWN_DRIFTING to "Drifting: your own targets aim to hold steady.",
                MacroPaceSentences.OWN_SO_FAR to
                    "Your own targets aim for about −0.40 kg a week, from maintenance so far.",
                MacroPaceSentences.OWN_ON_PACE to "On pace for your own targets: about −0.40 kg a week.",
                MacroPaceSentences.OWN_FASTER to "Faster than your own targets aim for, about −0.40 kg a week.",
                MacroPaceSentences.OWN_SLOWER to "Slower than your own targets aim for, about −0.40 kg a week.",
                MacroPaceSentences.OWN_OFF_COURSE to
                    "Going the other way from your own targets, which aim for about −0.40 kg a week.",
                MacroPaceSentences.SWINGS to
                    "The line is the trend; the dots are the scale's day-to-day swings, mostly water.",
                MacroPaceSentences.HOLDING to "Holding steady, as maintenance should.",
                MacroPaceSentences.DRIFTING to "Drifting: maintenance aims to hold steady.",
                MacroPaceSentences.ON_PACE to "On pace to reach 80.5 kg by Jan 17.",
                MacroPaceSentences.FASTER to "Ahead of the plan, which aims for 80.5 kg by Jan 17.",
                MacroPaceSentences.SLOWER to "Behind the plan, which aims for 80.5 kg by Jan 17.",
                MacroPaceSentences.OFF_COURSE to
                    "Going the wrong way for a cut: the plan aims for 80.5 kg by Jan 17.",
            )
        for ((kind, words) in said) assertEquals(words, sentence(kind))
        assertEquals("On pace to reach 80,5 kg by Jan 17.", sentence(MacroPaceSentences.ON_PACE, norwegian))
    }

    /** Rather than a sentence with a hole in it. */
    @Test
    fun aSentenceWithoutWhatItNamesIsntSaid() {
        assertNull(sentence("somethingNew"))
        assertNull(sentence(MacroPaceSentences.OWN_FASTER) { it.copy(rate = null) })
        assertNull(sentence(MacroPaceSentences.SLOWER) { it.copy(target = null) })
        assertNull(sentence(MacroPaceSentences.SLOWER) { it.copy(day = null) })
        assertNull(sentence(MacroPaceSentences.OFF_COURSE) { it.copy(phase = null) })
    }

    @Test
    fun misreadsAreCounted() {
        assertNull(ProgressText.misreads(0, strings))
        assertEquals(
            "1 reading far from the days around it left out as likely misreads.",
            ProgressText.misreads(1, strings),
        )
        assertEquals(
            "3 readings far from the days around them left out as likely misreads.",
            ProgressText.misreads(3, strings),
        )
    }

    @Test
    fun aRangeIsWrittenAndSpoken() {
        assertEquals(listOf("1M", "2M", "6M", "1Y"), MacroRange.entries.map { ProgressText.range(it, strings) })
        assertEquals(
            listOf("month", "2 months", "6 months", "year"),
            MacroRange.entries.map { ProgressText.rangeSpoken(it, strings) },
        )
        assertEquals(
            listOf("1 month", "2 months", "6 months", "1 year"),
            MacroRange.entries.map { ProgressText.rangeName(it, strings) },
        )
    }

    /** The picker says the range that was asked for, and the card's numbers can be the last one's for good. */
    @Test
    fun aRangeThatCouldntBeReadIsntTakenForTheOneShown() {
        fun said(
            picked: MacroRange,
            problem: BridgeProblem?,
            screen: MacroProgressScreen? = ProgressFixtures.CUT,
        ) = ProgressText.stillShows(MacroPageState(screen, problem), picked, strings)
        assertEquals("Still showing the last 2 months.", said(MacroRange.YEAR, BridgeProblem.Storage))
        assertEquals(
            "Still showing the last month.",
            said(MacroRange.YEAR, BridgeProblem.Storage, ProgressFixtures.CUT.copy(range = 30)),
        )
        assertNull(said(MacroRange.YEAR, problem = null), "It's on its way")
        assertNull(said(MacroRange.TWO_MONTHS, BridgeProblem.Storage), "What failed is what's shown")
        assertNull(said(MacroRange.YEAR, BridgeProblem.Storage, screen = null), "There's nothing to tell apart")
    }

    /** With a range picked that leaves it without a chart, the card without a picker would stay without one. */
    @Test
    fun aRangeWithoutAChartCanBeLeft() {
        val drawn = ProgressFixtures.CUT
        val bare = drawn.copy(weight = drawn.weight!!.copy(chart = null))
        for (range in MacroRange.entries) assertTrue(drawn.choosesRange(range), "$range")
        assertFalse(bare.choosesRange(MacroRange.TWO_MONTHS), "As on iOS, with nothing to choose between")
        for (range in MacroRange.entries - MacroRange.TWO_MONTHS) assertTrue(bare.choosesRange(range), "$range")
    }

    /** The last weigh-in is five weeks ago: a month has no chart, and two months have one. The picker is there all the way back. */
    @Test
    fun aRangeWithoutAChartKeepsThePickerOnTheWayBack() {
        val twoMonths = ProgressFixtures.CUT
        val month = twoMonths.copy(range = 30, weight = twoMonths.weight!!.copy(chart = null))
        val walk =
            listOf(
                Triple("A month is answered", MacroPageState(month, null), MacroRange.MONTH),
                Triple("Two months are tapped", MacroPageState(month, null), MacroRange.TWO_MONTHS),
                Triple("They can't be read", MacroPageState(month, BridgeProblem.Storage), MacroRange.TWO_MONTHS),
                Triple("They're tried again", MacroPageState(month, null), MacroRange.TWO_MONTHS),
                Triple("And answered", MacroPageState(twoMonths, null), MacroRange.TWO_MONTHS),
            )
        for ((step, state, picked) in walk) assertTrue(state.screen!!.choosesRange(picked), step)
        assertEquals("Still showing the last month.", ProgressText.stillShows(walk[2].second, walk[2].third, strings))
    }

    @Test
    fun theChartIsSpokenOverItsOwnRange() {
        fun spoken(
            screen: MacroProgressScreen,
            locale: Locale = us,
        ) = ProgressText.chart(screen, strings, locale)
        assertEquals("Weight over the last 2 months, from 81.5 to 82.5 kg", spoken(ProgressFixtures.CUT))
        assertEquals("Weight over the last year, from 81.5 to 82.5 kg", spoken(ProgressFixtures.CUT.copy(range = 365)))
        assertEquals("Weight over the last 2 months, from 81,5 to 82,5 kg", spoken(ProgressFixtures.CUT, norwegian))
        assertNull(spoken(ProgressFixtures.ASSESSMENT), "It has no chart")
    }

    // The calories

    private fun began(
        kind: String,
        day: String,
    ) = ProgressText.calories(
        ProgressFixtures.CUT.calories!!.copy(began = MacroPhaseBegan("Cut", kind, day)),
        strings,
        monthFirst,
        us,
    )

    @Test
    fun aPhaseThatBeganIsDated() {
        assertEquals("Cut began today", began(MacroBegan.TODAY, "2026-12-14"))
        assertEquals("Cut began yesterday", began(MacroBegan.YESTERDAY, "2026-12-13"))
        assertEquals("Cut began Wednesday", began(MacroBegan.WEEKDAY, "2026-12-09"))
        assertEquals("Cut began Dec 7", began(MacroBegan.DATE, "2026-12-07"))
        assertEquals(
            "Last 4 weeks",
            ProgressText.calories(ProgressFixtures.ASSESSMENT.calories!!, strings, monthFirst, us),
        )
    }

    @Test
    fun theLinesAreNamedWithTheirCalories() {
        val card = ProgressFixtures.CUT.calories!!
        assertEquals("Maintenance 2,540", ProgressText.maintenance(card, strings, us))
        assertEquals("Target 2,040", ProgressText.target(card, strings, us))
        assertNull(ProgressText.target(ProgressFixtures.FIRST_DAY.calories!!, strings, us))
    }

    @Test
    fun theBarsAreCountedForAScreenReader() {
        val card = ProgressFixtures.CUT.calories!!
        assertEquals(
            "Daily calories, last 4 weeks: 1 day logged in full, 1 in part",
            ProgressText.bars(card, strings),
        )
        assertEquals(
            "Daily calories, last 4 weeks: 24 days logged in full, 2 in part",
            ProgressText.bars(card.copy(full = 24, partial = 2), strings),
        )
    }

    // Discipline

    @Test
    fun disciplineSaysItsZone() {
        val card = ProgressFixtures.CUT.discipline!!
        assertEquals("92", ProgressText.discipline(card, strings, us))
        assertEquals("In the zone. Steady. There's no extra credit past 90%.", ProgressText.band(card, strings))
        assertEquals(
            "Logged 96% of days in the last four weeks. Unlogged days are unknown, not misses.",
            ProgressText.logged(card, strings),
        )
        val first = ProgressFixtures.FIRST_DAY.discipline!!
        assertEquals("–", ProgressText.discipline(first, strings, us))
        assertEquals("Nothing planned yet.", ProgressText.band(first, strings))
        assertNull(ProgressText.logged(first, strings))
    }
}
