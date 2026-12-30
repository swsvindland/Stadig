package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** What the model tells the rounds with Health Connect, and what it does with Swift's answers to them. */
@OptIn(ExperimentalCoroutinesApi::class)
class HealthNewsTest {
    private lateinit var world: PlanWorld
    private val fake get() = world.fake
    private val model get() = world.model
    private val news = mutableListOf<HealthNews>()

    private fun TestScope.open() {
        world = PlanWorld(StandardTestDispatcher(testScheduler))
        backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) { model.healthNews.collect { news += it } }
        advanceUntilIdle()
    }

    private fun TestScope.told(): List<HealthNews> {
        advanceUntilIdle()
        return news.toList().also { news.clear() }
    }

    @Test
    fun whatIsFinishedOrDeletedIsTold() =
        runTest {
            open()
            fake.finishAnswers += BridgeResult.Ok(FinishResult(LiveFixtures.status(revision = 3), "session-1"))
            model.finish(FinishRequest("session-1", 3, 3, emptyList(), tappedMillis = 0))
            assertEquals(listOf(HealthNews.WRITES), told())
            fake.recordNow = { BridgeResult.Ok(RecordAnswer(world.status(), done = true)) }
            model.delete("session", "a")
            assertEquals(listOf(HealthNews.WRITES), told(), "Its delete")
            model.undo(checkNotNull(model.deleted.value))
            assertEquals(listOf(HealthNews.WRITES), told(), "Taken back")
        }

    /** Several at once are deleted, and brought back, by a call of their own. */
    @Test
    fun severalDeletedAreTold() =
        runTest {
            open()
            fake.batchNow = { BridgeResult.Ok(RecordAnswer(world.status(), done = true)) }
            val both = listOf(RecordItem("session", "a"), RecordItem("session", "b"))
            val request = RecordBatchRequest("delete", both, "batch")
            model.records(request)
            assertEquals(listOf(HealthNews.WRITES), told(), "Their delete")
            model.records(request.copy(action = "undo"))
            assertEquals(listOf(HealthNews.WRITES), told(), "Taken back")
            fake.batchNow = { STORAGE }
            model.records(request)
            assertEquals(emptyList(), told())
        }

    /** A body fat goes there with it. Each step of the sheet is an answer too, and only the one that saves is news. */
    @Test
    fun aMeasurementIsToldOnceItsSaved() =
        runTest {
            open()
            val sheet = golden<MeasurementScreen>("measurement-screen.json").copy(done = null)
            val request = MeasurementRequest(save = false, id = null, changed = null, text = null, draft = null)
            fake.measurementAnswers += BridgeResult.Ok(sheet)
            model.measurement(request)
            assertEquals(emptyList(), told())
            fake.measurementAnswers += BridgeResult.Ok(sheet.copy(done = world.status()))
            model.measurement(request.copy(save = true, draft = sheet.draft))
            assertEquals(listOf(HealthNews.WRITES), told())
        }

    @Test
    fun whatDidntWorkIsnt() =
        runTest {
            open()
            fake.finishAnswers += STORAGE
            model.finish(FinishRequest("session-1", 3, 3, emptyList(), tappedMillis = 0))
            fake.recordNow = { STORAGE }
            model.delete("session", "a")
            fake.restoreAnswers += BridgeResult.Ok(RestoreAnswer("This file isn't a Stadig backup.", 3, world.status()))
            model.restoreBackup("/cache/restore/picked")
            assertEquals(emptyList(), told())
        }

    /** What had been read of Health Connect went with the records there were. */
    @Test
    fun aRestoreAndAnEraseReadAgain() =
        runTest {
            open()
            fake.restoreAnswers += BridgeResult.Ok(RestoreAnswer(refused = null, records = 3, status = world.status()))
            model.restoreBackup("/cache/restore/picked")
            assertEquals(listOf(HealthNews.READ_AGAIN), told())
            fake.eraseAnswers += BridgeResult.Ok(world.status())
            model.debugErase()
            assertEquals(listOf(HealthNews.READ_AGAIN), told())
        }

    @Test
    fun itsOpenedOnceItsRead() =
        runTest {
            world = PlanWorld(StandardTestDispatcher(testScheduler))
            fake.statusAnswers += STORAGE
            var opened = false
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                model.opened()
                opened = true
            }
            advanceUntilIdle()
            assertFalse(opened)
            model.refresh()
            advanceUntilIdle()
            assertTrue(opened)
        }

    /** A reading can move the plan: the screens read again. */
    @Test
    fun theAnswersMoveTheStatus() =
        runTest {
            open()
            world.revision = 4
            fake.takeHealthAnswers += BridgeResult.Ok(world.status())
            model.takeHealth("{}")
            assertEquals(4, model.mark?.revision)
            // The values were taken though the workouts weren't saved.
            world.revision = 5
            fake.takeHealthAnswers += STORAGE
            model.takeHealth("{}")
            advanceUntilIdle()
            assertEquals(5, model.mark?.revision)
            world.revision = 6
            val answer = """{"status":${BridgeJson.encodeToString(world.status())},"keep":"off"}"""
            fake.healthAnswers += BridgeResult.Ok(HealthAnswer(answer))
            assertEquals(answer, (model.health("{}") as BridgeResult.Ok).value.json, "All of it is handed on")
            assertEquals(6, model.mark?.revision)
        }
}
