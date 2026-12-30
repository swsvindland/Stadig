package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import dev.svindland.stadig.swift.BridgeProblem
import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** What's waiting on Today, the Weight tile and the day's mark, held to iOS's words (UpNextSection.swift, GlanceTiles.swift, TodayView.swift). */
class TodayMoreTextTest {
    private val strings: Strings = XmlStrings()
    private val us = Locale.US
    private val norway = Locale.forLanguageTag("nb-NO")
    private val catchUp = WeightFixtures.MORE.upNext[0]
    private val fits = WeightFixtures.MORE.upNext[1]
    private val decision = WeightFixtures.MORE.upNext[2]
    private val checkIn = WeightFixtures.MORE.upNext[3]
    private val weighed = checkNotNull(WeightFixtures.MORE.weight)

    private fun words(
        item: MacroUpNextItem,
        numbers: Locale = us,
    ) = TodayMoreText.words(item, strings, numbers, words = us)

    private fun actions(item: MacroUpNextItem) = TodayMoreText.actions(item, strings, us)

    @Test
    fun whatFitsTonight() {
        val onTarget = words(fits)
        assertEquals("What fits tonight", onTarget.title)
        assertEquals("Greek yogurt + Blueberries · 225 kcal · on target", onTarget.caption)
        assertEquals("Greek yogurt and Blueberries, 225 kcal, on target", onTarget.spoken)
        val leaves = words(fits.copy(onTarget = false))
        assertEquals("Greek yogurt + Blueberries · 225 kcal · leaves 1,035", leaves.caption)
        assertEquals("Greek yogurt and Blueberries, 225 kcal, leaves 1,035 kcal", leaves.spoken)
        val one = words(fits.copy(foods = fits.foods.take(1)))
        assertEquals("Greek yogurt · 225 kcal · on target", one.caption)
    }

    /** The engine's own. */
    @Test
    fun theOthersHaveSwiftsWords() {
        val words = words(catchUp)
        assertEquals("Yesterday is empty", words.title)
        assertEquals(catchUp.detail, words.caption)
        assertEquals(catchUp.detail, words.spoken)
    }

    /** What to do comes last in the line, and the doctor at its end, so it's never cut. */
    @Test
    fun theDoctorIsInTheLine() {
        val zinc = WeightFixtures.OVER_LIMIT.upNext.single()
        val from =
            "Most is from Zinc 50: take it every other day, or a lower strength. " +
                "Ask your doctor first if it was prescribed."
        assertEquals(UpNextWords("Zinc is over the safe upper limit", from, inFull = true), words(zinc))
        val limit = checkNotNull(zinc.overLimit).copy(source = null)
        assertEquals("The safe upper limit is 40 mg a day.", words(zinc.copy(overLimit = limit)).caption)
        val iodine = limit.copy(key = "iodine", label = "Iodine", upper = MacroQuantity(1_100.5, "µg"))
        assertEquals(
            "The safe upper limit is 1.100,5 µg a day.",
            words(zinc.copy(overLimit = iodine), Locale.GERMANY).caption,
        )
        assertEquals(listOf(UpNextAction("putAway", "Not now", "Not now: put Zinc away for a few days")), actions(zinc))
        assertEquals(emptyList(), actions(zinc.copy(overLimit = null)), "a row that can't say what about isn't drawn")
    }

    /** What follows a deload, and which goals have changed, are the point of their rows: neither is cut to two lines. */
    @Test
    fun whatThePlanHasToSay() {
        assertEquals(UpNextWords("You're there", "Your waist is at the finish line.", inFull = true), words(decision))
        val goals =
            decision.copy(
                kind = MacroUpNextKinds.GOALS_CHANGED,
                title = null,
                detail = "Now Bigger and stronger.",
            )
        assertEquals(UpNextWords("Goals changed", "Now Bigger and stronger.", inFull = true), words(goals))
        val check = goals.copy(kind = MacroUpNextKinds.PLAN_CHECK, detail = "The surplus comes down a little.")
        assertEquals(UpNextWords("Plan check", "The surplus comes down a little."), words(check))
        val ready = decision.copy(kind = MacroUpNextKinds.PLAN, title = "Your plan is ready", detail = "Have a look.")
        assertEquals(UpNextWords("Your plan is ready", "Have a look."), words(ready))
    }

    @Test
    fun theWeeksCheckIn() {
        val reason = "You're losing slower than planned, so calories come down a little."
        val today = words(checkIn)
        assertEquals("Weekly check-in", today.title)
        assertEquals("2,340 kcal a day −100. $reason", today.caption)
        assertEquals("2,340 kcal a day, 100 less. $reason", today.spoken)
        val more = words(checkIn.copy(change = 1_100))
        assertEquals(
            "2,340 kcal a day +1,100. $reason" to "2,340 kcal a day, 1,100 more. $reason",
            more.caption to more.spoken,
        )
        val holds = words(checkIn.copy(change = null))
        assertEquals(
            "2,340 kcal a day holds. $reason" to "2,340 kcal a day, holding. $reason",
            holds.caption to holds.spoken,
        )
        assertEquals("Weekly check-in · Monday", words(checkIn.copy(said = MacroCheckInDays.PAST)).title)
        assertEquals("Next week", words(checkIn.copy(said = MacroCheckInDays.NEXT_WEEK)).title)
    }

    @Test
    fun theButtons() {
        assertEquals(listOf(UpNextAction("catchUp", "Catch up", "Catch up on yesterday")), actions(catchUp))
        assertEquals(
            listOf(UpNextAction("log", "Log", "Log Greek yogurt, nonfat and Blueberries, 225 kcal")),
            actions(fits),
        )
        val protein = catchUp.copy(kind = MacroUpNextKinds.PROTEIN, actions = listOf(MacroUpNextActions.LOG))
        assertEquals(listOf(UpNextAction("log", "Log", "Log some protein")), actions(protein))
        assertEquals(
            listOf(
                UpNextAction("changeGoal", "Change goal", "Change your goal from Leaner to Bigger and stronger"),
                UpNextAction("notNow", "Not now", "Not now: keep your goals as they are"),
            ),
            actions(decision),
        )
        assertEquals(listOf(UpNextAction("gotIt", "Got it", "Put the check-in away")), actions(checkIn))
        val others =
            listOf(
                UpNextAction("review", "Review", "Review the plan change"),
                UpNextAction("seePlan", "See plan", "See the plan"),
                UpNextAction("keepCutting", "Keep cutting", "Keep cutting for one more block"),
                UpNextAction("replan", "Replan", "Replan for your goals now"),
            )
        assertEquals(others, actions(decision.copy(actions = others.map { it.does } + "newer")))
    }

    @Test
    fun beforeTodaysReading() {
        val day = MacroRelativeDay("2026-12-13", MacroRelativeDays.YESTERDAY)
        val tile = weighed.copy(kind = MacroWeightTiles.WEIGH_IN, weight = MacroWeight("82.3", "kg"), day = day)
        assertEquals("Last 82.3 kg, yesterday", TodayMoreText.last(tile, strings, us) { "yesterday" })
        assertEquals("Last 82,3 kg, yesterday", TodayMoreText.last(tile, strings, norway) { "yesterday" })
        assertEquals("Last 82.3 kg, Sat, Dec 12", TodayMoreText.last(tile, strings, us) { "Sat, Dec 12" })
        val first = tile.copy(weight = null, day = null)
        assertEquals("First thing, after the bathroom", TodayMoreText.last(first, strings, us) { "yesterday" })
    }

    @Test
    fun afterTodaysReading() {
        assertEquals("81.4 kg", TodayMoreText.weight(checkNotNull(weighed.weight), strings, us))
        assertEquals("−0.45 a week, slower than planned", TodayMoreText.pace(weighed, strings, us))
        assertEquals("−0,45 a week, slower than planned", TodayMoreText.pace(weighed, strings, norway))
        // The person's own targets have no pace to hold it to, and a trend takes some days.
        assertEquals("−0.45 a week", TodayMoreText.pace(weighed.copy(pace = null), strings, us))
        assertNull(TodayMoreText.pace(weighed.copy(weekly = null), strings, us))
    }

    @Test
    fun theDaysMark() {
        assertEquals("Done logging today?", TodayMoreText.dayStateTitle(isToday = true, strings))
        assertEquals("How complete is this day?", TodayMoreText.dayStateTitle(isToday = false, strings))
    }

    @Test
    fun whatTheWeighInCouldntDo() {
        fun said(tap: MacroTap?) = MacroProblem("weigh-in", BridgeProblem.Storage, tap, again = {})
        assertEquals("Couldn't load your weigh-ins.", TodayMoreText.failed(said(null), strings))
        assertEquals("Couldn't save that", TodayMoreText.failed(said(MacroTap(MacroDoing.SAVE, null)), strings))
        assertEquals("Couldn't delete that", TodayMoreText.failed(said(MacroTap(MacroDoing.DELETE, null)), strings))
        // One of the recent ones, beside what the sheet itself couldn't do.
        val row = "Sat, Dec 12, 81.4 kg"
        assertEquals("Couldn't save $row", TodayMoreText.failed(said(MacroTap(MacroDoing.SAVE, row)), strings))
        assertEquals("Couldn't delete $row", TodayMoreText.failed(said(MacroTap(MacroDoing.DELETE, row)), strings))
    }

    /** Setup's words without the field being one that can be left empty. */
    @Test
    fun whyAWeightIsRefused() {
        assertEquals("That doesn't look like a weight in lb. Check the number.", TodayMoreText.refused("lb", strings))
    }
}
