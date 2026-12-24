package dev.svindland.stadig.lift

import androidx.lifecycle.SavedStateHandle
import androidx.test.ext.junit.runners.AndroidJUnit4
import dev.svindland.stadig.lift.shared.AppProblem
import dev.svindland.stadig.lift.shared.CheckInDraftView
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.MobilityEntryView
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.lift.shared.SheetState
import dev.svindland.stadig.lift.shared.TodayScreen
import dev.svindland.stadig.lift.shared.TodaySheet
import dev.svindland.stadig.lift.shared.TodaySheetsViewModel
import dev.svindland.stadig.lift.shared.TodayViewModel
import dev.svindland.stadig.lift.shared.WeekQuestionsView
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.mapNotNull
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicLong

/**
 * Today's ViewModels over the real Swift app model in memory, with the sample lifter `-seedSampleData` gives it: what a tap sends is what
 * Swift takes, and the page shows it. The rules are Swift's tests'; the queues are the JVM's, over a fake.
 */
@RunWith(AndroidJUnit4::class)
class TodayAnswersDeviceTest {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    /** Each call is a second after the last, so a newer write is newer. */
    private val clock = AtomicLong(NOW)
    private val said = CopyOnWriteArrayList<AppProblem>()

    private val model =
        LiftAppModel(
            RealLiftAppBridge("", inMemory = true),
            { clock.addAndGet(SECOND) },
            MutableStateFlow("Europe/Oslo"),
            {},
            scope,
            RestAlarm.None,
            { true },
        )

    @After
    fun letGo() {
        model.close()
        scope.cancel()
    }

    /** The sample lifter on Wednesday 16 December 2026: last week's class unlogged, and a gym nobody asked about a sauna. */
    private suspend fun seed() {
        scope.launch { model.problem.filterNotNull().collect { said += it } }
        val arguments = LaunchArguments.parse(listOf("-seedSampleData", "-forgotClass", "-askRecovery"), debug = true)
        model.debugSession(checkNotNull(arguments.debugSession))
    }

    /** Today with its page showing: hidden, it asks Swift for nothing. */
    private fun today() = TodayViewModel(model, SavedStateHandle()).also { scope.launch { it.state.collect {} } }

    private suspend fun <T : Any> Flow<T?>.until(
        what: String,
        met: (T) -> Boolean,
    ): T =
        try {
            withTimeout(TIMEOUT) { mapNotNull { it }.first(met) }
        } catch (late: kotlinx.coroutines.TimeoutCancellationException) {
            throw AssertionError("$what never came; said: ${said.map { it.problem }}", late)
        }

    private suspend fun TodayViewModel.page(
        what: String,
        met: (TodayScreen) -> Boolean,
    ): TodayScreen = state.until(what) { state -> state.screen?.let(met) == true }.screen!!

    /** Waits for [state]'s sheet to be done with, and closes it, as the page does once it's down. */
    private suspend fun TodaySheetsViewModel.closeOnceDone(state: Flow<SheetState<*>?>) {
        state.until("The sheet being done") { it.done }
        close()
        assertNull(sheet.value)
    }

    @Test
    fun whatIsTappedOnTodayIsAnswered() =
        runBlocking(Dispatchers.Main) {
            seed()
            val today = today()
            val asked = today.page("The questions") { it.weekQuestions != null && it.recovery != null }
            val week = checkNotNull(asked.weekQuestions)
            val session = week.sessions.first()
            val missed = week.classes.first()

            // All of it before the page has caught up with any: a second tap on the same effort included, which undoes nothing.
            today.answerRecovery(listOf("sauna"))
            today.tapEffort(week.week, session.id, "hard")
            today.tapEffort(week.week, session.id, "hard")
            today.tapRecovered(week.week, "mostly")
            today.answerClass(week.week, missed.recurringID, missed.day, went = true)
            val answered =
                checkNotNull(
                    today.page("The class") { it.weekQuestions?.classes?.size == week.classes.size - 1 }.weekQuestions,
                )
            assertEquals("hard", answered.sessions.first { it.id == session.id }.effort)
            assertEquals("mostly", answered.recovered)
            assertNull(
                today.state.value.screen
                    ?.recovery,
            )

            // On a page that shows it, the same tap takes it back.
            today.tapEffort(week.week, session.id, "hard")
            today.page("The effort taken back") { page ->
                page.weekQuestions
                    ?.sessions
                    ?.first { it.id == session.id }
                    ?.let { it.effort == null } == true
            }

            // A deload nobody offers changes nothing, and holds up nothing behind it.
            today.deloadNow("deload-nobody-offered")
            today.putWeekAway(week.week)
            today.page("The week put away") { it.weekQuestions == null }
            assertEquals(emptyList<AppProblem>(), said)
        }

    /**
     * Every question of the week but the last answered, and [last] tapped twice before the page has caught up. The sauna's answer goes
     * behind it, so the page that shows that in shows what became of both taps: with one taken back, the questions would be there again.
     */
    private suspend fun answerAllBut(
        recovered: Boolean,
        last: TodayViewModel.(WeekQuestionsView) -> Unit,
    ) {
        seed()
        val today = today()
        val asked = today.page("The questions") { it.weekQuestions != null && it.recovery != null }
        val week = checkNotNull(asked.weekQuestions)
        week.classes.forEach { today.answerClass(week.week, it.recurringID, it.day, went = false) }
        week.sessions.drop(if (recovered) 1 else 0).forEach { today.tapEffort(week.week, it.id, "aboutRight") }
        if (recovered) today.tapRecovered(week.week, "yes")
        today.page("All but the last") { page ->
            page.weekQuestions?.let { left ->
                val open = left.sessions.count { it.effort == null } + (if (left.recovered == null) 1 else 0)
                left.classes.isEmpty() && open == 1
            } == true
        }
        today.last(week)
        today.last(week)
        today.answerRecovery(listOf("sauna"))
        assertNull(today.page("The sauna") { it.recovery == null }.weekQuestions)
        assertEquals(emptyList<AppProblem>(), said)
    }

    @Test
    fun aDoubleTapOnTheWeeksLastEffortKeepsIt() =
        runBlocking(Dispatchers.Main) {
            answerAllBut(recovered = true) { tapEffort(it.week, it.sessions.first().id, "hard") }
        }

    @Test
    fun aDoubleTapOnHowTheWeekWentKeepsItWhenItsTheLast() =
        runBlocking(Dispatchers.Main) {
            answerAllBut(recovered = false) { tapRecovered(it.week, "mostly") }
        }

    /** Dates that give way, a banner's own sheet, End and Delete. A new vacation starts a week from today, so this one is moved. */
    @Test
    fun aVacationFromItsSheetToItsBanner() =
        runBlocking(Dispatchers.Main) {
            seed()
            val today = today()
            val sheets = TodaySheetsViewModel(model, SavedStateHandle())
            sheets.open(TodaySheet.LifeMode(periodID = null, choice = "vacation"))
            sheets.lifeMode.until("The sheet") { it.screen != null }
            // Saved with both dates still on their way.
            sheets.moveStart("2026-12-14")
            sheets.moveEnd("2026-12-20")
            sheets.saveLifeMode()
            val banner = today.page("The banner") { it.banners.isNotEmpty() }.banners.single()
            assertEquals("vacation" to "2026-12-20", banner.kind to banner.until)
            sheets.closeOnceDone(sheets.lifeMode)

            sheets.open(TodaySheet.LifeMode(periodID = banner.id, choice = null))
            val opened = sheets.lifeMode.until("The banner's sheet") { it.screen != null }.screen!!
            assertTrue(!opened.isNew && opened.canEnd)
            // The start past the end: the end gives way.
            sheets.moveStart("2026-12-22")
            val moved =
                sheets.lifeMode
                    .until(
                        "The end giving way",
                    ) { (it.screen?.until ?: "") >= "2026-12-22" }
                    .screen!!
            assertEquals("2026-12-22", moved.draft.start)
            assertTrue(checkNotNull(moved.draft.end) >= moved.draft.start)
            // Closed without Save, so none of that is kept.
            sheets.close()

            sheets.open(TodaySheet.LifeMode(periodID = banner.id, choice = null))
            sheets.lifeMode.until("The banner's sheet again") { it.screen != null }
            sheets.endLifeMode()
            // Ended yesterday, so this is the first week back, until it was never a vacation at all.
            today.page("The end") { it.banners.isEmpty() && it.reentry }
            sheets.closeOnceDone(sheets.lifeMode)
            sheets.open(TodaySheet.LifeMode(periodID = banner.id, choice = null))
            sheets.lifeMode.until("The ended one's sheet") { it.screen != null }
            sheets.deleteLifeMode()
            today.page("The vacation gone") { it.banners.isEmpty() && !it.reentry }
            sheets.closeOnceDone(sheets.lifeMode)
            assertEquals(emptyList<AppProblem>(), said)
        }

    @Test
    fun anActivityLoggedForTheWeekAskedAbout() =
        runBlocking(Dispatchers.Main) {
            seed()
            val sheets = TodaySheetsViewModel(model, SavedStateHandle())
            val before = checkNotNull(model.mark).revision
            sheets.open(TodaySheet.LogActivity(declaredID = null, week = "2026-12-07"))
            sheets.activity.until("The sheet") { it.screen != null }
            sheets.editActivity { it.copy(type = "climbing") }
            sheets.editActivity { it.copy(intensity = 9, note = "Gikk på – 膝") }
            val screen = sheets.activity.until("Swift's word for the effort") { it.screen?.effort == "allOut" }.screen!!
            assertEquals(listOf("Endurance", "Strength"), screen.credits)
            assertEquals("Gikk på – 膝", screen.draft.note)
            sheets.saveActivity()
            model.marks.until("The save") { it.revision > before }
            sheets.closeOnceDone(sheets.activity)
            assertEquals(emptyList<AppProblem>(), said)
        }

    /** A hold Swift times, with a rating tapped as it starts; then a pick, its time and "Record it", with Save right behind them. */
    @Test
    fun aCheckInTakenAsFastAsItCanBeTapped() =
        runBlocking(Dispatchers.Main) {
            seed()
            val sheets = TodaySheetsViewModel(model, SavedStateHandle())

            fun CheckInDraftView.entry(test: String): MobilityEntryView = tests.single { it.test == test }

            suspend fun answered(
                what: String,
                met: (CheckInDraftView) -> Boolean,
            ) = sheets.checkIn.until(what) { state -> state.screen?.draft?.let(met) == true }.screen!!

            sheets.open(TodaySheet.CheckIn)
            answered("The sheet") { true }
            sheets.startHold("deepSquatHold")
            sheets.rate("toeTouch", 2)
            val running = answered("The hold") { it.entry("deepSquatHold").startedMillis != null }
            assertFalse("A running hold is saved", running.canSave)
            clock.addAndGet(HELD * SECOND)
            sheets.stopHold("deepSquatHold")
            val held = answered("What was held") { it.entry("deepSquatHold").held != null }.draft
            assertTrue(
                "Held ${held.entry("deepSquatHold").held}",
                checkNotNull(held.entry("deepSquatHold").held) >= HELD,
            )
            assertEquals(2, held.entry("toeTouch").rating)

            val before = checkNotNull(model.mark).revision
            sheets.pickBenchmark("row2k")
            sheets.setMinutes(7)
            sheets.setSeconds(5)
            sheets.recordIt(true)
            sheets.saveCheckIn()
            model.marks.until("The save") { it.revision > before }
            sheets.closeOnceDone(sheets.checkIn)

            // It opens on the benchmark that was recorded last.
            sheets.open(TodaySheet.CheckIn)
            val next = answered("The next check-in") { true }.draft
            assertEquals("row2k", next.benchmark)
            assertEquals(emptyList<AppProblem>(), said)
        }

    private companion object {
        /** 16 December 2026, 12:00 in Oslo. */
        const val NOW = 1_797_418_800_000L
        const val SECOND = 1_000L
        const val HELD = 40
        const val TIMEOUT = 60_000L
    }
}
