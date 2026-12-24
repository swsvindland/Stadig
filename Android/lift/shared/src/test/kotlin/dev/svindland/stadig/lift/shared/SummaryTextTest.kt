package dev.svindland.stadig.lift.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals

/** The summary's words from the facts Swift sends, held to what iOS's SessionSummaryView.swift writes for the same facts. */
class SummaryTextTest {
    private val strings = XmlStrings()
    private val uk = Locale.UK

    private fun screen(
        minutes: Int = 50,
        underPlan: Int? = 3,
        sets: Int = 14,
        plannedSets: Int? = 18,
    ) = LiveFixtures.summary().copy(minutes = minutes, underPlan = underPlan, sets = sets, plannedSets = plannedSets)

    // SessionSummaryView.swift:131.
    @Test
    fun minutesCompareWithThePlan() {
        assertEquals("3 under plan", SummaryText.minutesLine(screen(underPlan = 3), strings))
        assertEquals("2 over plan", SummaryText.minutesLine(screen(underPlan = -2), strings))
        assertEquals("on plan", SummaryText.minutesLine(screen(underPlan = 0), strings))
        assertEquals("minutes", SummaryText.minutesLine(screen(underPlan = null), strings))
        assertEquals("minute", SummaryText.minutesLine(screen(minutes = 1, underPlan = null), strings))
    }

    @Test
    fun setsCompareWithThePlan() {
        assertEquals("sets · all 18 done", SummaryText.setsLine(screen(sets = 18), strings))
        assertEquals("sets · all 18 done", SummaryText.setsLine(screen(sets = 20), strings))
        assertEquals("sets · 14 of 18", SummaryText.setsLine(screen(sets = 14), strings))
        assertEquals("sets", SummaryText.setsLine(screen(plannedSets = null), strings))
        assertEquals("sets", SummaryText.setsLine(screen(plannedSets = 0), strings))
        assertEquals("set", SummaryText.setsLine(screen(sets = 1, plannedSets = null), strings))
    }

    // SessionSummaryView.swift:141, with a true minus sign.
    @Test
    fun liftedComparesWithLastTime() {
        assertEquals("lifted · +4%", SummaryText.liftedLine(4, strings))
        assertEquals("lifted · −3%", SummaryText.liftedLine(-3, strings))
        assertEquals("lifted · same as last time", SummaryText.liftedLine(0, strings))
        assertEquals("lifted", SummaryText.liftedLine(null, strings))
    }

    @Test
    fun whatWasLiftedHasItsUnitAndDigits() {
        assertEquals("6.9", SummaryText.lifted(LiftedView(6.9, LiftedUnit.Tonnes, 1), uk))
        assertEquals("6,9", SummaryText.lifted(LiftedView(6.9, LiftedUnit.Tonnes, 1), Locale.GERMANY))
        assertEquals("t", SummaryText.liftedUnit(LiftedView(6.9, LiftedUnit.Tonnes, 1), strings))
        assertEquals("kg", SummaryText.liftedUnit(LiftedView(850.0, LiftedUnit.Kilograms, 0), strings))
        assertEquals("k lb", SummaryText.liftedUnit(LiftedView(15.2, LiftedUnit.ThousandPounds, 1), strings))
        assertEquals("lb", SummaryText.liftedUnit(LiftedView(850.0, LiftedUnit.Pounds, 0), strings))
    }

    @Test
    fun disciplineIsAWholePercent() {
        assertEquals("73%", SummaryText.discipline(0.73, uk))
    }

    private fun moved(
        amount: Double?,
        reps: Int?,
    ) = MovedView(name = "Squat", before = 90.0, after = 92.0, bestAmount = amount, bestReps = reps)

    // SessionSummaryView.swift:232.
    @Test
    fun anEstimateNamesTheSetBehindIt() {
        assertEquals("Est. 1RM · 70 × 9 best set", SummaryText.bestCaption(moved(70.0, 9), strings, uk))
        assertEquals("Est. 1RM · 9 best set", SummaryText.bestCaption(moved(null, 9), strings, uk))
        assertEquals("Est. 1RM", SummaryText.bestCaption(moved(null, null), strings, uk))
    }

    private fun strength(points: Int) =
        StrengthMoveView(
            before = 40,
            after = 44,
            gain = 4,
            level = "Intermediate",
            points = points,
            nextLevel = "Advanced",
            lowerName = "Intermediate",
            lowerScore = 40,
            upperName = "Advanced",
            upperScore = 60,
            fromFraction = 0.2,
            toFraction = 0.4,
        )

    @Test
    fun strengthSaysHowFarToTheNextLevel() {
        assertEquals("Intermediate · 1 point to Advanced", SummaryText.strengthCaption(strength(1), strings))
        assertEquals("Intermediate · 16 points to Advanced", SummaryText.strengthCaption(strength(16), strings))
        assertEquals("+4 today", SummaryText.strengthGain(strength(1), strings))
        assertEquals("Intermediate 40", SummaryText.score("Intermediate", 40, strings))
    }

    @Test
    fun theNextSessionIsNamedWithItsDay() {
        // 2026-12-11 is a Friday.
        assertEquals("Next: Lower B on Friday", SummaryText.next("Lower B", "2026-12-11", strings, uk))
        assertEquals("Next: Lower B", SummaryText.next("Lower B", null, strings, uk))
        assertEquals("Next: Lower B on vendredi", SummaryText.next("Lower B", "2026-12-11", strings, Locale.FRANCE))
    }

    // iOS's EEEdMMM skeleton: the session's own day, in the locale's order.
    @Test
    fun theEyebrowNamesTheDayItWasDone() {
        // 2026-12-10 is a Thursday.
        assertEquals(
            "Upper A · done · Thu 10 Dec",
            SummaryText.eyebrow("Upper A", "2026-12-10", strings, DAY_FIRST, uk),
        )
        assertEquals(
            "Upper A · done · Thu, Dec 10",
            SummaryText.eyebrow("Upper A", "2026-12-10", strings, MONTH_FIRST, Locale.US),
        )
    }

    // SessionSummaryView.swift:171: unit: model.gym.unit.symbol
    @Test
    fun theEstimatesUnitIsTheGymsSymbol() {
        assertEquals("kg", SummaryText.unit(WeightUnit.Kg, strings))
        assertEquals("lb", SummaryText.unit(WeightUnit.Lb, strings))
    }

    // SessionSummaryView.swift:196: Text("\(before) →")
    @Test
    fun whatItWasIsFollowedByAnArrow() {
        assertEquals("98.4 →", SummaryText.movedBefore("98.4", strings))
        assertEquals("40 →", SummaryText.movedBefore("40", strings))
    }

    // P52: numbers keep the device's locale.
    @Test
    fun estimatesAndLoadsUseTheLocalesMark() {
        val no = Locale.forLanguageTag("nb-NO")
        assertEquals("98,4", SummaryText.estimate(98.4, no))
        assertEquals("Est. 1RM · 72,5 × 9 best set", SummaryText.bestCaption(moved(72.5, 9), strings, no))
    }
}
