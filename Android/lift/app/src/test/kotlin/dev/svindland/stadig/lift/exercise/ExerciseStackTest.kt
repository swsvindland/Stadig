package dev.svindland.stadig.lift.exercise

import androidx.compose.runtime.mutableStateOf
import androidx.navigation3.runtime.NavBackStack
import androidx.navigation3.runtime.NavKey
import dev.svindland.stadig.lift.BodyKey
import dev.svindland.stadig.lift.HistoryKey
import dev.svindland.stadig.lift.MainStacks
import dev.svindland.stadig.lift.MainTab
import dev.svindland.stadig.lift.PhotosKey
import dev.svindland.stadig.lift.PlanDayKey
import dev.svindland.stadig.lift.PlanKey
import dev.svindland.stadig.lift.ProgressKey
import dev.svindland.stadig.lift.ProportionsKey
import dev.svindland.stadig.lift.RatingsKey
import dev.svindland.stadig.lift.ScoreKey
import dev.svindland.stadig.lift.SessionKey
import dev.svindland.stadig.lift.ShapeKey
import dev.svindland.stadig.lift.SummaryKey
import dev.svindland.stadig.lift.TodayKey
import dev.svindland.stadig.lift.tab
import org.junit.Assert.assertEquals
import org.junit.Test

/** An exercise's pages on their stack: which have Close and which have Back, that a double tap opens one, and when they go. */
class ExerciseStackTest {
    private val squat = ExerciseKey("barbell-back-squat")
    private val hack = ExerciseKey("hack-squat")

    private fun closes(
        key: ExerciseKey,
        vararg stack: NavKey,
    ) = stack.toList().closes(key)

    @Test
    fun theFirstOverASessionCloses() {
        assertEquals(true, closes(squat, TodayKey, SessionKey, squat))
        assertEquals("A substitute goes back", false, closes(hack, TodayKey, SessionKey, squat, hack))
        assertEquals("As one opened from a day does", false, closes(squat, TodayKey, squat))
    }

    /** Back's own gesture shows the page under the last while the last is still there. */
    @Test
    fun aPageSeenUnderTheLastHasItsOwn() {
        assertEquals(true, closes(squat, TodayKey, SessionKey, squat, hack))
        assertEquals(false, closes(hack, TodayKey, SessionKey, squat, hack, squat))
    }

    /** Two can stand in for each other, so the first one's page can be opened again further up. */
    @Test
    fun theSameOneAgainGoesBack() {
        assertEquals(false, closes(squat, TodayKey, SessionKey, squat, hack, squat))
    }

    /** A launch puts each page it opens on the stack of its tab. */
    @Test
    fun progresssPagesAreOnItsTab() {
        for (page in listOf(ProgressKey, ShapeKey, ScoreKey("agility"), RatingsKey, HistoryKey)) {
            assertEquals("$page", MainTab.PROGRESS, page.tab)
        }
        assertEquals("Over any of them", null, SessionKey.tab)
    }

    @Test
    fun bodysPagesAreOnItsTab() {
        for (page in listOf(BodyKey, ProportionsKey, PhotosKey)) assertEquals("$page", MainTab.BODY, page.tab)
    }

    private val today = NavBackStack<NavKey>(TodayKey)
    private val plan = NavBackStack<NavKey>(PlanKey)
    private val progress = NavBackStack<NavKey>(ProgressKey)
    private val over = NavBackStack<NavKey>()
    private val stacks =
        MainStacks(
            mapOf(MainTab.TODAY to today, MainTab.PLAN to plan, MainTab.PROGRESS to progress),
            over,
            mutableStateOf(MainTab.PLAN),
            isWide = mutableStateOf(false),
        )

    /** Two taps can both come before the page is there to cover what they're on. */
    @Test
    fun aSecondTapOpensNothing() {
        stacks.openOver(SessionKey)
        stacks.open(squat, from = SessionKey)
        stacks.open(squat, from = SessionKey)
        assertEquals(listOf(SessionKey, squat), over.toList())
        assertEquals("Not in the tab under them", listOf<NavKey>(PlanKey), plan.toList())
        assertEquals(squat, stacks.top)
    }

    @Test
    fun fromADayItOpensInItsTab() {
        val day = PlanDayKey("block", "day")
        stacks.open(day, from = PlanKey)
        stacks.open(squat, from = day)
        assertEquals(listOf(PlanKey, day, squat), plan.toList())
        stacks.back()
        assertEquals(day, stacks.top)
    }

    /** Open under Plan and from Progress too. Two taps on Back can both come before the page has gone, and the second is nobody's. */
    @Test
    fun closedTwiceItGoesFromItsOwnTabAlone() {
        stacks.open(squat, from = PlanKey)
        stacks.select(MainTab.PROGRESS)
        stacks.open(squat, from = ProgressKey)
        repeat(2) { stacks.close(squat) }
        assertEquals(ProgressKey, stacks.top)
        assertEquals("Plan's is as it was", listOf(PlanKey, squat), plan.toList())
        assertEquals("Progress stays", MainTab.PROGRESS, stacks.tab)
    }

    /** A lift, its substitute and the lift again: the first is still under them, and Back is to go there by the substitute. */
    @Test
    fun closedTwiceItLeavesTheOneFurtherDown() {
        val day = PlanDayKey("block", "day")
        for ((page, from) in listOf(day to PlanKey, squat to day, hack to squat, squat to hack)) stacks.open(page, from)
        repeat(2) { stacks.close(squat) }
        assertEquals(listOf(PlanKey, day, squat, hack), plan.toList())
    }

    /** From the rest's notification with the page of the lift that rests open, say. The session is the one that was there. */
    @Test
    fun theSessionIsShownWithoutTheExercisesOverIt() {
        val summary = SummaryKey("last")
        stacks.open(squat, from = PlanKey)
        stacks.openOver(summary)
        stacks.showSession()
        assertEquals("It opens", listOf(summary, SessionKey), over.toList())
        for (page in listOf(squat, hack)) stacks.openOver(page)
        repeat(2) { stacks.showSession() }
        assertEquals(listOf(summary, SessionKey), over.toList())
        assertEquals(SessionKey, stacks.top)
        assertEquals("Plan's stays", listOf(PlanKey, squat), plan.toList())
    }

    /** Back from one would be the session that's over. A summary stays, and so does what's in the tabs. */
    @Test
    fun theSessionsEndTakesItsExercisesToo() {
        val summary = SummaryKey("last")
        stacks.open(squat, from = PlanKey)
        for (page in listOf(SessionKey, squat, hack, summary)) stacks.openOver(page)
        stacks.closeSession()
        assertEquals(listOf<NavKey>(summary), over.toList())
        stacks.closeSession()
        assertEquals("There's none to close", listOf<NavKey>(summary), over.toList())
        assertEquals(listOf(PlanKey, squat), plan.toList())
    }
}
