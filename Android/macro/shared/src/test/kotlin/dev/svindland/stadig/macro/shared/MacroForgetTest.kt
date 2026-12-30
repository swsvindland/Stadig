package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.currentTime
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * Backups, the CSV files and a debug build's erase, as the app model asks for them: what's held about the records there were goes when
 * others take their place, and stays when they don't.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroForgetTest {
    private val fake = FakeMacroAppBridge()

    private fun status(
        revision: Long,
        onboarded: Boolean = true,
    ) = MacroAppStatus(onboarded, revision, analysis = 1, today = "2026-12-14", supplements = false)

    private val tap = MacroAgainRequest("an action", null, 1, MacroAgain.CHIP, listOf("oats"), null)
    private val other = tap.copy(action = "another", ids = listOf("milk"))

    /** Oats logged, with an Undo, and milk that wasn't: both are there to be said. */
    private suspend fun TestScope.open(): MacroAppModel {
        fake.statusAnswers += BridgeResult.Ok(status(revision = 3))
        fake.settleAnswers += BridgeResult.Ok(status(revision = 4))
        fake.receipts += BridgeResult.Ok(LogFixtures.DELETED.copy(status = status(revision = 4)))
        fake.receipts += STORAGE
        val scope = CoroutineScope(StandardTestDispatcher(testScheduler))
        val model = MacroAppModel(fake, { NOW + currentTime }, MutableStateFlow(OSLO), {}, scope)
        runCurrent()
        model.logAgain(tap, "Oats")
        model.logAgain(other, "Milk")
        advanceUntilIdle()
        assertNotNull(model.news.value)
        assertNotNull(model.problem.value)
        return model
    }

    private val late = LogFixtures.DELETED.copy(kind = MacroReceipts.TOO_LATE, canRetry = false, undo = null)

    private val restored = BridgeResult.Ok(DataFixtures.RESTORED)

    @Test
    fun theFilesAreMadeWhereItsAskedFor() =
        runTest {
            val model = open()
            fake.backupAnswers += BridgeResult.Ok(DataFixtures.MADE)
            fake.csvAnswers += BridgeResult.Ok(DataFixtures.CSV)
            val (state, visit) = model.state.value to model.logVisit
            assertEquals(BridgeResult.Ok(DataFixtures.MADE), model.makeBackup("/cache/share/backup"))
            assertEquals(BridgeResult.Ok(DataFixtures.CSV), model.makeCsv("/cache/share"))
            val moment = CallMoment(NOW + currentTime, OSLO)
            assertEquals(listOf("backup /cache/share/backup" to moment, "csv /cache/share" to moment), fake.dataCalls)
            assertEquals(state to visit, model.state.value to model.logVisit)
            assertNotNull(model.news.value)
            assertNotNull(model.problem.value)
        }

    /** The Undo would lay the food as it was over what came in, and trying again would log one at the numbers there were. */
    @Test
    fun aRestoreDropsTheUndoOnScreen() =
        runTest {
            val model = open()
            val (undo, failed) = assertNotNull(model.news.value) to assertNotNull(model.problem.value)
            assertTrue(model.restoreLetsGo)
            fake.restoreAnswers += restored
            val (sent, visit) = fake.writes.size to model.logVisit
            assertEquals(restored, model.restoreBackup("/cache/restore/picked"))
            assertEquals("restore /cache/restore/picked", fake.dataCalls.single().first)
            assertEquals(MacroAppState.Ready(DataFixtures.RESTORED.status!!), model.state.value)
            assertNull(model.news.value)
            assertNull(model.problem.value)
            assertFalse(model.restoreLetsGo)
            assertEquals(visit + 1, model.logVisit)
            assertFalse(failed.putRight())
            model.tryAgain(failed)
            advanceUntilIdle()
            assertEquals(sent, fake.writes.size, "nothing of it is sent over what was restored")
            assertNotNull(undo.receipt.undo)
        }

    /** A sheet that couldn't be saved keeps what was in it, to save it when it's tried again: it's told that it won't be. */
    @Test
    fun whoeverSaidItFailedIsTold() =
        runTest {
            val model = open()
            var told = 0
            val milk = MacroTap(MacroDoing.SAVE, "Milk")
            model.say(MacroProblem("a sheet", BridgeProblem.Storage, milk, letGo = { told += 1 }) {})
            fake.restoreAnswers += restored
            model.restoreBackup("/cache/restore/picked")
            assertEquals(1, told)
            assertNull(model.problem.value)
        }

    /** A refusal is of something that was there before too. */
    @Test
    fun whatWasRefusedIsLetGo() =
        runTest {
            val model = open()
            model.dismiss(assertNotNull(model.problem.value))
            fake.receipts += BridgeResult.Ok(late)
            model.logAgain(other, "Milk")
            assertNotNull(model.problem.value)
            assertFalse(model.restoreLetsGo, "there's nothing to try again")
            fake.settleAnswers += BridgeResult.Ok(status(revision = 8))
            fake.restoreAnswers += restored
            model.restoreBackup("/cache/restore/picked")
            assertNull(model.problem.value)
        }

    @Test
    fun aRestoreThatChangedNothingLeavesIt() =
        runTest {
            val model = open()
            val visit = model.logVisit
            fake.restoreAnswers += BridgeResult.Ok(DataFixtures.REFUSED.copy(status = status(revision = 4)))
            fake.restoreAnswers += STORAGE
            repeat(2) {
                model.restoreBackup("/cache/restore/picked")
                assertNotNull(model.news.value)
                assertNotNull(model.problem.value)
                assertEquals(MacroAppState.Ready(status(revision = 4)), model.state.value)
                assertEquals(visit, model.logVisit)
            }
        }

    /** It's in, so what was held is let go of all the same, and the status is asked for by itself. */
    @Test
    fun aRestoreThatWasntReadBackIsIn() =
        runTest {
            val model = open()
            fake.restoreAnswers += BridgeResult.Ok(DataFixtures.UNREAD)
            fake.statusAnswers += BridgeResult.Ok(status(revision = 9))
            model.restoreBackup("/cache/restore/picked")
            assertNull(model.news.value)
            assertNull(model.problem.value)
            advanceUntilIdle()
            assertEquals(MacroAppState.Ready(status(revision = 9)), model.state.value)
        }

    /** The page has gone by the time it's in, and it's let go of all the same. */
    @Test
    fun itsDoneWhoeverIsLeftToHearOfIt() =
        runTest {
            val model = open()
            val hold = CompletableDeferred<Unit>()
            fake.dataHold = hold
            fake.restoreAnswers += restored
            val page = launch { model.restoreBackup("/cache/restore/picked") }
            runCurrent()
            page.cancel()
            assertNotNull(model.problem.value)
            hold.complete(Unit)
            advanceUntilIdle()
            assertNull(model.problem.value)
            assertEquals(MacroAppState.Ready(DataFixtures.RESTORED.status!!), model.state.value)
        }

    /** Tapped while it's restored, it goes after it: Swift says what comes of it by what there is then. */
    @Test
    fun aTapThatIsStillOutIsAnswered() =
        runTest {
            val model = open()
            val hold = CompletableDeferred<Unit>()
            fake.writeHold = hold
            fake.receipts += BridgeResult.Ok(late.copy(status = status(revision = 8)))
            fake.settleAnswers += BridgeResult.Ok(status(revision = 8))
            fake.restoreAnswers += restored
            launch { model.logAgain(tap.copy(action = "a third"), "Eggs") }
            runCurrent()
            model.restoreBackup("/cache/restore/picked")
            assertNull(model.problem.value)
            hold.complete(Unit)
            advanceUntilIdle()
            val said = assertNotNull(model.problem.value)
            assertEquals("Eggs", said.tap?.name)
        }

    /** A plan's start is known by its plan, and its page is still open: sent again, it's the same start. */
    @Test
    fun aStartThatIsOutStaysTheSameOverARestore() =
        runTest {
            val model = open()
            val start = model.starts.request("an offer", null, check = "a check-in")
            fake.restoreAnswers += restored
            model.restoreBackup("/cache/restore/picked")
            assertEquals(start, model.starts.request("an offer", null, check = "a check-in"))
        }

    /** It's this phone's and not the records', as on iOS. */
    @Test
    fun whatsPutAwayStaysThroughBoth() =
        runTest {
            val model = open()
            fake.putAwayAnswers += BridgeResult.Ok(MacroPutAwayList(NutrientFixtures.AWAY))
            model.putAway("sodium")
            fake.restoreAnswers += restored
            model.restoreBackup("/cache/restore/picked")
            assertEquals(NutrientFixtures.AWAY, model.putAway.value)
            fake.eraseAnswers += BridgeResult.Ok(status(revision = 9, onboarded = false))
            model.debugErase()
            assertEquals(NutrientFixtures.AWAY, model.putAway.value)
        }

    /** What's tried again as it's all erased is of nobody any more. */
    @Test
    fun whatIsTriedAgainEndsWithAnErase() =
        runTest {
            val model = open()
            val change = MealFixtures.CHANGE
            fake.receipts += STORAGE
            model.changeMeal(change, "Sandwich")
            val erased = status(revision = 5, onboarded = false)
            val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
            fake.receipts += BridgeResult.Ok(late.copy(status = erased))
            fake.settleAnswers += BridgeResult.Ok(erased)
            fake.eraseAnswers += BridgeResult.Ok(erased)
            model.tryAgain(assertNotNull(model.problem.value))
            runCurrent()
            assertTrue(model.isTryingAgain(change.action))
            model.debugErase()
            assertFalse(model.isTryingAgain(change.action))
            hold.complete(Unit)
            advanceUntilIdle()
        }

    /** The activity's own things go by the epoch, and it's there before anyone hears that nobody is set up. */
    @Test
    fun anEraseMakesANewSetup() =
        runTest {
            val model = open()
            val start = model.starts.request("an offer", null, check = "a check-in")
            fake.eraseAnswers += BridgeResult.Ok(status(revision = 5, onboarded = false))
            val seen = mutableListOf<Pair<Boolean, Int>>()
            val screen =
                launch(UnconfinedTestDispatcher(testScheduler)) {
                    model.state.collect { seen += (it as MacroAppState.Ready).status.onboarded to model.epoch.value }
                }
            runCurrent()
            assertEquals(0, model.epoch.value)
            model.debugErase()
            runCurrent()
            screen.cancel()
            assertEquals(listOf(true to 0, false to 1), seen)
            assertNull(model.news.value)
            assertNull(model.problem.value)
            assertNull(model.starts.of(start.action))
            assertNull(model.starts.checkOf(start.action))
            assertNotEquals(start.action, model.starts.request("an offer", null).action)
        }

    @Test
    fun anEraseThatFailedErasesNothingHere() =
        runTest {
            val model = open()
            val start = model.starts.request("an offer", null)
            fake.eraseAnswers += STORAGE
            assertEquals(STORAGE, model.debugErase())
            assertEquals(0, model.epoch.value)
            assertNotNull(model.news.value)
            assertNotNull(model.problem.value)
            assertEquals(start, model.starts.request("an offer", null))
        }

    private companion object {
        const val OSLO = "Europe/Oslo"
        const val NOW = 1_797_256_800_000L

        val STORAGE = BridgeResult.Failed(BridgeProblem.Storage)
    }
}
