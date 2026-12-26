package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull

/** How much of the history is asked for and when, and what a delete does to the list before Swift has answered. */
@OptIn(ExperimentalCoroutinesApi::class)
class HistoryViewModelTest {
    private val dispatcher = UnconfinedTestDispatcher()
    private val world = PlanWorld(dispatcher)
    private val fake = world.fake
    private val golden = golden<HistoryScreen>("history-screen.json")
    private val row =
        golden.months
            .first()
            .rows
            .first()

    /** The ids there are, newest first: a hundred and thirty sessions. */
    private val there = (1..130).map { "session $it" }.toMutableList()

    /** The history as Swift has it when it's asked for [limit]. */
    private fun page(limit: Int): HistoryScreen {
        val rows = there.take(limit).map { row.copy(id = it) }
        return golden.copy(
            sessions = there.size,
            activities = 0,
            months = listOf(golden.months.first().copy(count = there.size, rows = rows)),
            more = there.size > limit,
        )
    }

    @BeforeTest
    fun setUp() {
        Dispatchers.setMain(dispatcher)
        fake.historyNow = { BridgeResult.Ok(page(it)) }
        fake.recordNow = { request ->
            if (request.action == "delete") there.remove(request.id) else there.add(0, request.id)
            world.revision += 1
            BridgeResult.Ok(RecordAnswer(world.status(), done = true))
        }
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private val saved = SavedStateHandle()

    private fun history() = HistoryViewModel(world.model, saved)

    /** What the page draws. */
    private fun shown(history: HistoryViewModel): List<String> =
        assertNotNull(history.state.value.screen)
            .without(history.away.value)
            .months
            .flatMap { it.rows }
            .map { it.id }

    @Test
    fun sixtyMoreAsTheEndNears() =
        runTest {
            val history = history()
            world.show(this, history.state)
            history.more()
            assertEquals(120, shown(history).size)
            history.more()
            assertEquals(there, shown(history))
            history.more()
            assertEquals(listOf(60, 120, 180), fake.historyCalls, "there are no more")
        }

    /** The last of them were the last asked for, so only Swift's word says there are no more. */
    @Test
    fun anEndOnARoundNumberIsTheEnd() =
        runTest {
            there.subList(120, there.size).clear()
            val history = history()
            world.show(this, history.state)
            history.more()
            assertEquals(120, shown(history).size)
            history.more()
            assertEquals(listOf(60, 120), fake.historyCalls)
        }

    /** Swift refuses to send more, and that would be a problem to say. */
    @Test
    fun noMoreThanSwiftSends() =
        runTest {
            there += (there.size + 1..5_100).map { "session $it" }
            saved["history.limit"] = 4_980
            val history = history()
            world.show(this, history.state)
            repeat(3) { history.more() }
            assertEquals(listOf(4_980, 5_000), fake.historyCalls)
            assertEquals(5_000, shown(history).size)
        }

    @Test
    fun askingTwiceAsksOnce() =
        runTest {
            val history = history()
            world.show(this, history.state)
            val hold = CompletableDeferred<Unit>()
            fake.historyHold = hold
            history.more()
            history.more()
            hold.complete(Unit)
            assertEquals(listOf(60, 120), fake.historyCalls)
            assertEquals(120, shown(history).size)
        }

    /** The place in the list is kept when the app is closed for room, and would be past the end of a list of sixty. */
    @Test
    fun howManyIsKept() =
        runTest {
            val history = history()
            world.show(this, history.state)
            history.more()
            world.show(this, history().state)
            assertEquals(listOf(60, 120, 120), fake.historyCalls)
        }

    /** Older ones that couldn't be read: what there is stays, Try again asks for as many, and the list's end doesn't by itself. */
    @Test
    fun olderOnesThatFailAreAskedForAgain() =
        runTest {
            val history = history()
            world.show(this, history.state)
            fake.historyAnswers += STORAGE
            history.more()
            assertEquals(STORAGE.problem, history.state.value.problem)
            assertEquals(60, shown(history).size)
            history.more()
            assertEquals(listOf(60, 120), fake.historyCalls)
            history.retry()
            assertEquals(listOf(60, 120, 120), fake.historyCalls)
            assertEquals(120, shown(history).size)
            assertNull(history.state.value.problem)
        }

    /** The row goes at the tap; what Swift has comes after, with the way back at the root. */
    @Test
    fun aDeleteOffersUndo() =
        runTest {
            val history = history()
            world.show(this, history.state)
            val hold = CompletableDeferred<Unit>()
            fake.recordHold = hold
            history.delete(row.copy(id = "session 2"))
            assertEquals(listOf("session 1", "session 3"), shown(history).take(2))
            assertNull(world.model.deleted.value)
            hold.complete(Unit)
            assertEquals(listOf(RecordRequest("delete", "session", "session 2")), fake.recordCalls)
            assertEquals(
                "session 2",
                world.model.deleted.value
                    ?.id,
            )
            assertEquals(listOf("session 1", "session 3"), shown(history).take(2))
        }

    @Test
    fun anActivityIsDeletedAsOne() =
        runTest {
            val history = history()
            world.show(this, history.state)
            history.delete(row.copy(kind = "activity", id = "session 3"))
            assertEquals(listOf(RecordRequest("delete", "activity", "session 3")), fake.recordCalls)
        }

    @Test
    fun undoPullsAgain() =
        runTest {
            val history = history()
            world.show(this, history.state)
            history.delete(row.copy(id = "session 1"))
            assertEquals(2, fake.historyCalls.size)
            world.model.undo(assertNotNull(world.model.deleted.value))
            assertEquals(3, fake.historyCalls.size)
            assertEquals(listOf("session 1", "session 2"), shown(history).take(2))
        }

    /** The row is back, and the root says it wasn't saved. */
    @Test
    fun aFailedDeleteOffersNothing() =
        runTest {
            val history = history()
            world.show(this, history.state)
            fake.recordAnswers += STORAGE
            history.delete(row.copy(id = "session 1"))
            assertNull(world.model.deleted.value)
            assertNotNull(world.model.problem.value)
            assertEquals(listOf("session 1", "session 2"), shown(history).take(2))
            world.model.tryAgain()
            assertEquals("session 2", shown(history).first())
        }

    /** One that Swift won't delete is back, and one that was gone already stays away: the list that's read again says which. */
    @Test
    fun aRefusedDeleteHasTheListReadAgain() =
        runTest {
            val history = history()
            world.show(this, history.state)
            fake.recordNow = {
                world.revision += 1
                BridgeResult.Ok(RecordAnswer(world.status(), done = false))
            }
            history.delete(row.copy(id = "session 1"))
            assertEquals(listOf("session 1", "session 2"), shown(history).take(2))
            there.remove("session 1")
            history.delete(row.copy(id = "session 1"))
            assertEquals(listOf("session 2", "session 3"), shown(history).take(2))
            assertEquals(3, fake.historyCalls.size)
            assertNull(world.model.deleted.value)
        }

    /** What's left out is still deleted, though the list hasn't been read since. */
    @Test
    fun anUndoThatFailsLeavesItOut() =
        runTest {
            val history = history()
            val shown = world.show(this, history.state)
            shown.cancel()
            history.delete(row.copy(id = "session 1"))
            fake.recordAnswers += STORAGE
            world.model.undo(assertNotNull(world.model.deleted.value))
            assertEquals("session 2", shown(history).first())
        }

    @Test
    fun aMonthWithNoneLeftGoes() {
        val rows = golden.months.flatMap { it.rows }
        assertEquals(emptyList(), golden.without(rows.map { it.id }.toSet()).months)
        val one = golden.without(setOf(rows.first().id)).months.flatMap { it.rows }
        assertEquals(rows.drop(1), one)
        assertEquals(golden, golden.without(setOf("another")))
    }

    /** A session's page asks for its own, and again once something has been saved. */
    @Test
    fun aSessionsPageAsksForItsOwn() =
        runTest {
            val detail = golden<SessionDetailScreen>("session-detail.json")
            fake.detailNow = { BridgeResult.Ok(detail.copy(id = it)) }
            val page = SessionDetailViewModel(world.model, "a")
            world.show(this, page.state)
            assertEquals(PageState(detail.copy(id = "a"), null), page.state.value)
            fake.detailAnswers += STORAGE
            world.moveOn()
            assertEquals(PageState(detail.copy(id = "a"), STORAGE.problem), page.state.value)
            page.retry()
            assertEquals(listOf("a", "a", "a"), fake.detailCalls)
            assertNull(page.state.value.problem)
        }
}
