package dev.svindland.stadig.lift.exercise

import androidx.compose.runtime.mutableStateOf
import androidx.navigation3.runtime.NavBackStack
import androidx.navigation3.runtime.NavKey
import dev.svindland.stadig.lift.MainStacks
import dev.svindland.stadig.lift.MainTab
import dev.svindland.stadig.lift.PlanDayKey
import dev.svindland.stadig.lift.PlanKey
import dev.svindland.stadig.lift.SessionKey
import dev.svindland.stadig.lift.SummaryKey
import dev.svindland.stadig.lift.TodayKey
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

    private val today = NavBackStack<NavKey>(TodayKey)
    private val plan = NavBackStack<NavKey>(PlanKey)
    private val over = NavBackStack<NavKey>()
    private val stacks =
        MainStacks(mapOf(MainTab.TODAY to today, MainTab.PLAN to plan), over, mutableStateOf(MainTab.PLAN))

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
