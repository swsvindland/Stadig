package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.AppProblem
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue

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

    /** The backup can have it changed since it was deleted here. One whose delete is still out is away for as long as that is. */
    @Test
    fun aListLeavesNothingOutAfterARestore() =
        runTest {
            open()
            assertEquals(setOf("a"), model.away.value)
            val hold = CompletableDeferred<Unit>()
            fake.recordHold = hold
            model.delete("session", "b")
            fake.restoreAnswers += restored()
            model.restoreBackup("/cache/restore/picked")
            assertEquals(setOf("b"), model.away.value)
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals(setOf("b"), model.away.value)
        }

    /** A sheet that couldn't be saved keeps what was in it, to save it when it's tried again: it's told that it won't be. */
    @Test
    fun whoeverSaidItFailedIsTold() =
        runTest {
            open()
            var told = 0
            model.say("a sheet", AppProblem(BridgeProblem.Storage, write = true, letGo = { told += 1 }) {})
            fake.restoreAnswers += restored()
            model.restoreBackup("/cache/restore/picked")
            assertEquals(1, told)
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

    /** A set that isn't in, which the root says as the session's page isn't up. */
    private fun loseASet(): AppProblem {
        model.unsaved.sessionIs("a session")
        val set =
            checkNotNull(model.unsaved.does(SessionRequest.of(SessionActions.LOG, itemID = "i", setID = "s"), now = 0))
        model.unsaved.answered(set, STORAGE)
        return checkNotNull(set.problem)
    }

    /** The session goes on, and a set of it that wasn't saved still isn't. */
    @Test
    fun aRestoreLeavesWhatTheSessionHasToSay() =
        runTest {
            open()
            val lost = loseASet()
            fake.restoreAnswers += restored()
            model.restoreBackup("/cache/restore/picked")
            assertSame(lost, model.problem.value)
        }

    /** Swift has one thread, so what's tapped while a restore runs goes in after it, on the restored records: the last tap counts. */
    @Test
    fun aTapOutDuringARestoreIsAnswered() =
        runTest {
            open()
            model.dismiss()
            val sent = fake.planTapCalls.size
            val hold = CompletableDeferred<Unit>()
            fake.planTapHold = hold
            model.tap(TAP)
            advanceUntilIdle()
            val last = model.tap(TAP.copy(on = false))
            fake.restoreAnswers += restored()
            model.restoreBackup("/cache/restore/picked")
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals(listOf(true, false), fake.planTapCalls.drop(sent).map { it.on })
            assertEquals(TapState.Saved, last.state.value)
        }

    /** Settings' own taps go as Plan's do: this one had failed, and was being tried again. */
    @Test
    fun aSettingOutDuringARestoreIsAnswered() =
        runTest {
            open()
            model.dismiss()
            fake.settingAnswers += STORAGE
            model.set(SETTING)
            advanceUntilIdle()
            val hold = CompletableDeferred<Unit>()
            fake.sheetHold = hold
            fake.settingAnswers += STORAGE
            model.tryAgain()
            advanceUntilIdle()
            fake.restoreAnswers += restored()
            model.restoreBackup("/cache/restore/picked")
            assertNull(model.problem.value)
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals(listOf(SETTING, SETTING), fake.settingCalls)
            assertNotNull(model.problem.value)
        }

    /** A photo that wasn't kept, and is being tried again: its picture is held here alone, and would be gone with nothing said. */
    @Test
    fun aPhotoOutDuringARestoreIsAnswered() =
        runTest {
            open()
            model.dismiss()
            fake.addPhotoAnswers += List(2) { STORAGE }
            model.keepPhoto(PhotoRequest("p", "front")) { byteArrayOf(1) }
            advanceUntilIdle()
            val hold = CompletableDeferred<Unit>()
            fake.addPhotoHold = hold
            model.tryAgain()
            advanceUntilIdle()
            fake.restoreAnswers += restored()
            model.restoreBackup("/cache/restore/picked")
            assertNull(model.problem.value)
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals(2, fake.addPhotoCalls.size)
            assertTrue(assertNotNull(model.problem.value).canTryAgain)
        }

    /** Its answer comes after the restore, so its failure is news, also of one that had failed before and was tried again. Erasing is the same. */
    @Test
    fun whatFailsAfterARestoreIsSaid() {
        for (erase in listOf(false, true)) {
            runTest {
                open()
                val tapHold = CompletableDeferred<Unit>()
                fake.planTapHold = tapHold
                fake.planTapAnswers += STORAGE
                model.tryAgain()
                advanceUntilIdle()
                if (erase) {
                    fake.eraseAnswers += BridgeResult.Ok(world.status())
                    model.debugErase()
                } else {
                    fake.restoreAnswers += restored()
                    model.restoreBackup("/cache/restore/picked")
                }
                assertNull(model.problem.value)
                tapHold.complete(Unit)
                advanceUntilIdle()
                assertNotNull(model.problem.value)
                // And the same of a delete.
                model.dismiss()
                fake.recordAnswers += STORAGE
                model.delete("session", "b")
                advanceUntilIdle()
                val recordHold = CompletableDeferred<Unit>()
                fake.recordHold = recordHold
                fake.recordAnswers += STORAGE
                model.tryAgain()
                advanceUntilIdle()
                fake.restoreAnswers += restored()
                model.restoreBackup("/cache/restore/picked")
                assertNull(model.problem.value)
                recordHold.complete(Unit)
                advanceUntilIdle()
                assertNotNull(model.problem.value)
            }
        }
    }

    /** Several at once are a tap as one is: these had failed, and were being tried again. */
    @Test
    fun severalOutDuringARestoreAreAnswered() =
        runTest {
            open()
            model.dismiss()
            fake.batchAnswers += List(2) { STORAGE }
            model.delete(listOf(RecordItem("session", "b"), RecordItem("activity", "c")))
            advanceUntilIdle()
            val hold = CompletableDeferred<Unit>()
            fake.recordHold = hold
            model.tryAgain()
            advanceUntilIdle()
            fake.restoreAnswers += restored()
            model.restoreBackup("/cache/restore/picked")
            assertNull(model.problem.value)
            assertEquals(setOf("b", "c"), model.away.value)
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals(2, fake.batchCalls.size)
            assertNotNull(model.problem.value)
            assertEquals(emptySet(), model.away.value)
        }

    /** The records go in whether or not the page that asked is still there, and then none of the rest may stay. */
    @Test
    fun itGoesOnWithoutWhoeverAsked() {
        for (erase in listOf(false, true)) {
            runTest {
                open()
                val hold = CompletableDeferred<Unit>()
                fake.sheetHold = hold
                if (erase) {
                    fake.eraseAnswers += BridgeResult.Ok(world.status().copy(revision = 9))
                } else {
                    fake.restoreAnswers +=
                        restored()
                }
                val page = launch { if (erase) model.debugErase() else model.restoreBackup("/cache/restore/picked") }
                advanceUntilIdle()
                assertNotNull(model.problem.value)
                page.cancel()
                hold.complete(Unit)
                advanceUntilIdle()
                assertNull(model.problem.value)
                assertNull(model.deleted.value)
                assertEquals(if (erase) 9 else world.revision, revision)
            }
        }
    }

    /** What the person is told before a restore: only of what they did, and what trying again could still save. */
    @Test
    fun aRestoreSaysWhatItGivesUp() =
        runTest {
            open()
            assertTrue(model.restoreLetsGo)
            model.dismiss()
            assertFalse(model.restoreLetsGo)
            // The session's own stays, a read is only a read, and what Swift refuses would never be saved.
            loseASet()
            model.say("a page", AppProblem(BridgeProblem.Storage, write = false) {})
            model.say("a sheet", AppProblem(BridgeProblem.InvalidInput, write = true) {})
            assertFalse(model.restoreLetsGo)
        }

    /** A finish that fails puts the rest's alarm back, and a Cancel that Swift never had is told to it: of a session that has gone, neither. */
    @Test
    fun anEraseLeavesNothingOfARest() =
        runTest {
            open()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.restScreen(endsAtMillis = 5_000))
            model.session(SessionRequest.of(SessionActions.LOG, rating = "green"))
            fake.sessionAnswers += STORAGE
            model.session(SessionRequest.of(SessionActions.EDIT_CANCEL))
            assertNotNull(model.untoldCancel)
            model.tell(SessionNews.HoldRanOut(seconds = 30))
            fake.eraseAnswers += BridgeResult.Ok(world.status().copy(onboarded = false, revision = 9))
            model.debugErase()
            assertNull(model.untoldCancel)
            assertEquals(emptyList(), model.sessionNews.value)
            fake.log.clear()
            fake.finishAnswers += STORAGE
            model.finish(FinishRequest("session-1", 3, 3, emptyList(), tappedMillis = 0))
            assertEquals(listOf("alarm.cancel", "finish"), fake.log)
        }

    @Test
    fun anEraseIsTheEndOfTheSessionToo() =
        runTest {
            open()
            loseASet()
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
        val SETTING = SettingRequest("supersets", on = true, choice = null)
    }
}
