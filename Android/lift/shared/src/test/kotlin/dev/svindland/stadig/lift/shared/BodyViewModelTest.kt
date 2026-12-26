package dev.svindland.stadig.lift.shared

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

/** Body's screen, and its check-ins while one is deleted. */
@OptIn(ExperimentalCoroutinesApi::class)
class BodyViewModelTest {
    private val dispatcher = UnconfinedTestDispatcher()
    private val world = PlanWorld(dispatcher)
    private val fake = world.fake
    private val golden = golden<BodyScreen>("body-screen.json")
    private val row = golden.checkIns.first()
    private val there = mutableListOf("third", "second", "first")

    @BeforeTest
    fun setUp() {
        Dispatchers.setMain(dispatcher)
        fake.bodyNow = { BridgeResult.Ok(golden.copy(checkIns = there.map { row.copy(id = it) })) }
        fake.recordNow = { request ->
            if (request.action == "delete") there.remove(request.id) else there.add(0, request.id)
            world.revision += 1
            BridgeResult.Ok(RecordAnswer(world.status(), done = true))
        }
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    /** What the page draws. */
    private fun shown(body: BodyViewModel): List<String> =
        assertNotNull(body.state.value.screen)
            .without(body.away.value)
            .checkIns
            .map { it.id }

    /** The row goes at the tap, and Undo at the root brings it back. */
    @Test
    fun aCheckInGoesAtOnceAndComesBack() =
        runTest {
            val body = BodyViewModel(world.model)
            world.show(this, body.state)
            val hold = CompletableDeferred<Unit>()
            fake.recordHold = hold
            body.delete("third")
            assertEquals(listOf("second", "first"), shown(body))
            hold.complete(Unit)
            assertEquals(listOf(RecordRequest("delete", "measurement", "third")), fake.recordCalls)
            assertEquals(listOf("second", "first"), shown(body))
            world.model.undo(assertNotNull(world.model.deleted.value))
            assertEquals(listOf("third", "second", "first"), shown(body))
        }

    @Test
    fun oneThatCouldntBeDeletedIsThereAgain() =
        runTest {
            val body = BodyViewModel(world.model)
            world.show(this, body.state)
            fake.recordAnswers += STORAGE
            body.delete("third")
            assertEquals(listOf("third", "second", "first"), shown(body))
            assertNotNull(world.model.problem.value)
        }

    /** What's there stays, with Try again over it. */
    @Test
    fun aReadThatFailedIsTriedAgain() =
        runTest {
            val body = BodyViewModel(world.model)
            world.show(this, body.state)
            fake.bodyAnswers += STORAGE
            world.moveOn()
            assertEquals(STORAGE.problem, body.state.value.problem)
            assertEquals(3, shown(body).size)
            body.retry()
            assertNull(body.state.value.problem)
        }
}
