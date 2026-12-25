package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.AppProblem
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull

/** What the model lets go of when a backup is restored or everything's erased: what it held about the records there were. */
@OptIn(ExperimentalCoroutinesApi::class)
class ForgetTest {
    private lateinit var world: PlanWorld
    private val fake get() = world.fake
    private val model get() = world.model

    /** With a tap that failed, and a session deleted. */
    private fun TestScope.open() {
        world = PlanWorld(StandardTestDispatcher(testScheduler))
        model
        advanceUntilIdle()
        fake.planTapAnswers += STORAGE
        model.tap(TAP)
        fake.recordNow = {
            world.revision += 1
            BridgeResult.Ok(RecordAnswer(world.status(), done = true))
        }
        model.delete("session", "a")
        advanceUntilIdle()
        assertNotNull(model.problem.value)
        assertNotNull(model.deleted.value)
    }

    private fun restored(refused: String? = null): BridgeResult<RestoreAnswer> {
        if (refused == null) world.revision += 1
        return BridgeResult.Ok(RestoreAnswer(refused, records = 3, world.status()))
    }

    private val revision get() = model.mark?.revision

    @Test
    fun aRestoreLetsGoOfWhatWasHeld() =
        runTest {
            open()
            fake.restoreAnswers += restored()
            val sent = fake.planTapCalls.size
            assertEquals(3, (model.restoreBackup("/cache/restore/picked") as BridgeResult.Ok).value.records)
            assertEquals(listOf("/cache/restore/picked"), fake.restoreCalls)
            assertNull(model.problem.value)
            assertNull(model.deleted.value)
            assertEquals(world.revision, revision)
            // Nothing of it is made again over what was restored.
            model.tryAgain()
            advanceUntilIdle()
            assertEquals(sent, fake.planTapCalls.size)
        }

    @Test
    fun aRestoreThatChangedNothingLeavesIt() =
        runTest {
            open()
            fake.restoreAnswers += restored(refused = "This file isn't a Stadig backup.")
            fake.restoreAnswers += STORAGE
            repeat(2) {
                model.restoreBackup("/cache/restore/picked")
                assertNotNull(model.problem.value)
                assertNotNull(model.deleted.value)
            }
        }

    /** It's in, so what was held is let go all the same, and the status is asked for by itself. */
    @Test
    fun aRestoreThatWasntReadBackIsIn() =
        runTest {
            open()
            world.revision += 1
            fake.restoreAnswers += BridgeResult.Ok(RestoreAnswer(refused = null, records = 3, status = null))
            model.restoreBackup("/cache/restore/picked")
            assertNull(model.problem.value)
            assertNull(model.deleted.value)
            advanceUntilIdle()
            assertEquals(world.revision, revision)
        }

    /** The session goes on, and a set of it that wasn't saved still isn't. */
    @Test
    fun aRestoreLeavesWhatTheSessionHasToSay() =
        runTest {
            open()
            val lost = AppProblem(BridgeProblem.Storage, write = true, inTheSession = true) {}
            model.heard(SessionNews.NotSaved(SessionWork.Logged("s"), on = null, lost, made = 1), itsPageShows = false)
            fake.restoreAnswers += restored()
            model.restoreBackup("/cache/restore/picked")
            assertEquals(lost, model.problem.value)
        }

    /** What was tapped before it is over: what's out isn't said if it fails, and what waits for that isn't sent. */
    @Test
    fun aTapOutDuringARestoreIsOver() =
        runTest {
            open()
            model.dismiss()
            val hold = CompletableDeferred<Unit>()
            fake.planTapHold = hold
            fake.planTapAnswers += STORAGE
            model.tap(TAP)
            advanceUntilIdle()
            model.tap(TAP.copy(on = false))
            val sent = fake.planTapCalls.size
            fake.restoreAnswers += restored()
            model.restoreBackup("/cache/restore/picked")
            // The same made since is another, with an answer of its own.
            val since = model.tap(TAP)
            advanceUntilIdle()
            assertEquals(sent + 1, fake.planTapCalls.size)
            assertEquals(TapState.Saved, since.state.value)
            hold.complete(Unit)
            advanceUntilIdle()
            assertNull(model.problem.value)
            assertEquals(sent + 1, fake.planTapCalls.size)
        }

    @Test
    fun anEraseIsTheEndOfTheSessionToo() =
        runTest {
            open()
            val lost = AppProblem(BridgeProblem.Storage, write = true, inTheSession = true) {}
            model.heard(SessionNews.NotSaved(SessionWork.Logged("s"), on = null, lost, made = 1), itsPageShows = false)
            fake.log.clear()
            fake.eraseAnswers += BridgeResult.Ok(world.status().copy(onboarded = false, revision = 9))
            model.debugErase()
            assertNull(model.problem.value)
            assertNull(model.deleted.value)
            assertEquals(9L, revision)
            assertEquals(listOf("debugErase", "alarm.cancel"), fake.log)
        }

    private companion object {
        val TAP = NO_ANSWER.copy(action = "prioritise", exerciseID = "leg-press", on = true)
    }
}
