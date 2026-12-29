package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import dev.svindland.stadig.swift.BridgeResult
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

/** What the table asks Swift for as it's typed in, sorted, scrolled and deleted from. */
@OptIn(ExperimentalCoroutinesApi::class)
class HistoryTableViewModelTest {
    private val dispatcher = UnconfinedTestDispatcher()
    private val world = PlanWorld(dispatcher)
    private val fake = world.fake
    private val golden = golden<HistoryTableScreen>("history-table.json")
    private val saved = SavedStateHandle()

    /** Five hundred sessions, the newest first. */
    private val there = (1..500).map { "session $it" }

    @BeforeTest
    fun setUp() {
        Dispatchers.setMain(dispatcher)
        val row = golden.rows.first()
        fake.historyTableNow = { request ->
            val found = there.filter { request.query in it }
            val rows = found.take(request.limit).map { id -> row.copy(row = row.row.copy(id = id)) }
            BridgeResult.Ok(golden.copy(rows = rows, matches = found.size, more = found.size > rows.size))
        }
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private val asked get() = fake.historyTableCalls.last()

    private fun shown(table: HistoryTableViewModel): List<String> {
        val screen = assertNotNull(table.state.value.screen)
        return screen.without(table.away.value).rows.map { it.row.id }
    }

    @Test
    fun theNewestTwoHundredAtFirst() =
        runTest {
            val table = HistoryTableViewModel(world.model, saved)
            world.show(this, table.state)
            assertEquals(HistoryTableRequest("", "date", descending = true, limit = 200), asked)
            assertEquals(HistorySort("date", descending = true), table.sort.value)
            assertEquals(there.take(200), shown(table))
        }

    @Test
    fun moreAsTheEndNears() =
        runTest {
            val table = HistoryTableViewModel(world.model, saved)
            world.show(this, table.state)
            repeat(4) { table.more() }
            assertEquals(listOf(200, 400, 600), fake.historyTableCalls.map { it.limit })
            assertEquals(there, shown(table))
        }

    /** What's found starts at the top again, however far down the table was. */
    @Test
    fun typingAsksFromTheTop() =
        runTest {
            val table = HistoryTableViewModel(world.model, saved)
            world.show(this, table.state)
            table.more()
            table.type("session 49")
            assertEquals(HistoryTableRequest("session 49", "date", descending = true, limit = 200), asked)
            assertEquals(there.filter { "session 49" in it }, shown(table))
            val calls = fake.historyTableCalls.size
            table.type("session 49")
            assertEquals(calls, fake.historyTableCalls.size)
        }

    @Test
    fun aHeadingSortsAndTurnsTheOrder() =
        runTest {
            val table = HistoryTableViewModel(world.model, saved)
            world.show(this, table.state)
            val sorts =
                listOf("name", "name", "name", "top", "date").map {
                    table.sort(it)
                    asked.column to asked.descending
                }
            val names = listOf("name" to false, "name" to true, "name" to false)
            assertEquals(names + listOf("top" to false, "date" to false), sorts)
            assertEquals(HistorySort("date", descending = false), table.sort.value)
        }

    /** The app was closed for room, and opened on the page again. */
    @Test
    fun itsAsItWasWhenTheAppIsMadeAgain() =
        runTest {
            val before = HistoryTableViewModel(world.model, saved)
            world.show(this, before.state)
            before.type("session")
            before.sort("minutes")
            before.more()
            val after = HistoryTableViewModel(world.model, saved)
            world.show(this, after.state)
            assertEquals(HistoryTableRequest("session", "minutes", descending = false, limit = 400), asked)
        }

    @Test
    fun whatsDeletedIsAwayAtOnce() =
        runTest {
            fake.batchNow = { BridgeResult.Ok(RecordAnswer(world.status(), done = true)) }
            val table = HistoryTableViewModel(world.model, saved)
            world.show(this, table.state)
            val rows = assertNotNull(table.state.value.screen).rows
            table.delete(rows.take(3))
            assertEquals(there.subList(3, 200), shown(table))
            val sent = fake.batchCalls.single().items
            assertEquals(there.take(3), sent.map { it.id })
        }
}
