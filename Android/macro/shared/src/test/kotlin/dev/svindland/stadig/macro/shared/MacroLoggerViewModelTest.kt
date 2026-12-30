package dev.svindland.stadig.macro.shared

import androidx.lifecycle.SavedStateHandle
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * The logger's ViewModel over a fake bridge: when it asks Swift, for which day and time, and what each tap logs and leaves in the field.
 * The field is a string here, which lets go of what's logged as the real one does.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroLoggerViewModelTest {
    private val fake = FakeMacroAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()
    private val saved = SavedStateHandle()

    @BeforeTest
    fun setMain() {
        Dispatchers.setMain(dispatcher)
        fake.loggerOf = { LoggerFixtures.TYPED.copy(text = it.text, searching = false) }
        repeat(9) { fake.settleAnswers += BridgeResult.Ok(LogFixtures.STATUS) }
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun model(vararg later: MacroAppStatus): MacroAppModel {
        fake.statusAnswers += (listOf(LogFixtures.STATUS) + later).map { BridgeResult.Ok(it) }
        return MacroAppModel(fake, { 7L }, MutableStateFlow("Europe/Oslo"), {}, CoroutineScope(dispatcher))
    }

    private fun logger(model: MacroAppModel = model()) = MacroLoggerViewModel(model, saved)

    private fun TestScope.show(viewModel: MacroLoggerViewModel): Job =
        backgroundScope.launch(dispatcher) { viewModel.state.collect {} }

    private val asked get() = fake.loggerCalls.map { it.first }
    private val sent get() = fake.writes.map { it.first as MacroLoggerAdd }

    private val done = BridgeResult.Ok(LogFixtures.EVERY_FIELD.copy(canRetry = null, repeated = false))
    private val lost = BridgeResult.Failed(BridgeProblem.Storage)

    // Opening and closing

    @Test
    fun itAsksOnlyWhileItsOpenAndSeen() =
        runTest {
            val viewModel = logger()
            viewModel.open("2026-12-13", words = "flurbx")
            assertEquals(emptyList(), asked)
            val seen = show(viewModel)
            assertEquals(listOf(MacroLoggerRequest("flurbx", "2026-12-13", null, search = false)), asked)
            assertEquals("flurbx", viewModel.state.value.words)
            assertFalse(viewModel.open(words = "eggs"), "It's open, and hasn't taken them")
            assertEquals(1, asked.size)
            viewModel.close()
            assertEquals(MacroLoggerState(), viewModel.state.value)
            assertTrue(viewModel.open())
            assertEquals(MacroLoggerRequest("", null, null, search = false), asked.last())
            assertEquals(2, viewModel.state.value.opening)
            seen.cancel()
        }

    @Test
    fun itSearchesABeatLater() =
        runTest {
            fake.loggerOf = { LoggerFixtures.TYPED.copy(text = it.text, searching = !it.search) }
            val viewModel = logger()
            val _ = show(viewModel)
            viewModel.open()
            viewModel.type("ban")
            advanceTimeBy(89)
            viewModel.type("bana")
            advanceTimeBy(91)
            assertEquals(
                listOf("" to false, "ban" to false, "bana" to false, "bana" to true),
                asked.map {
                    it.text to
                        it.search
                },
            )
        }

    /** Return logs the best match of the lists there are by then, so the page has theirs before anything else, and nothing in between. */
    @Test
    fun otherListsAreSearchedAtOnce() =
        runTest {
            fake.loggerOf = { LoggerFixtures.TYPED.copy(text = it.text, searching = !it.search) }
            val model = model()
            val viewModel = logger(model)
            val seen = show(viewModel)
            viewModel.open(words = "ban")
            advanceTimeBy(91)
            var before = asked.size

            suspend fun open(changed: Boolean): List<Pair<String, Boolean>> {
                before = asked.size
                fake.catalogAnswers += BridgeResult.Ok(MacroCatalogsOpened(foods = true, supplements = false, changed))
                val _ = model.openCatalogs()
                return asked.drop(before).map { it.text to it.search }
            }
            assertEquals(emptyList(), open(changed = false), "the same lists")
            assertEquals(listOf("ban" to true), open(changed = true))
            advanceTimeBy(1_000)
            assertEquals(before + 1, asked.size)
            viewModel.type("bana")
            assertEquals(false, asked.last().search, "A key has its beat again")
            advanceTimeBy(91)
            seen.cancel()
            assertEquals(emptyList(), open(changed = true), "Nobody sees it")
            val _ = show(viewModel)
            assertEquals(listOf("bana" to true), asked.drop(before).map { it.text to it.search })
        }

    /** What's there can still be logged. */
    @Test
    fun anAskThatFailsKeepsTheRows() =
        runTest {
            val viewModel = logger()
            val _ = show(viewModel)
            viewModel.open()
            val screen = assertNotNull(viewModel.state.value.screen)
            fake.loggerAnswers += lost
            viewModel.type("ban")
            assertEquals(BridgeProblem.Storage, viewModel.state.value.problem)
            assertEquals(screen, viewModel.state.value.screen)
            viewModel.retry()
            assertNull(viewModel.state.value.problem)
            assertEquals(
                "ban",
                viewModel.state.value.screen
                    ?.text,
            )
        }

    // The time

    @Test
    fun aTimePickedLastsWhileTheLoggerIsOpen() =
        runTest {
            val viewModel = logger()
            val _ = show(viewModel)
            viewModel.open("2026-12-13", pickedMillis = 5)
            fake.receipts += done
            viewModel.log("eggs")
            viewModel.took("eggs")
            viewModel.type("")
            assertEquals(5, sent.single().pickedMillis)
            assertEquals(MacroLoggerRequest("", "2026-12-13", 5, search = false), asked.last())
            fake.loggerTimeAnswers += BridgeResult.Ok(LoggerFixtures.AN_HOUR_AGO)
            viewModel.pick(hour = 8, minute = 0)
            assertEquals(MacroPickedTime("2026-12-13", 8, 0, ago = null), fake.loggerTimeCalls.single().first)
            assertEquals(LoggerFixtures.AN_HOUR_AGO.millis, asked.last().pickedMillis)
            viewModel.pickNow()
            assertNull(asked.last().pickedMillis)
        }

    /** One tapped as it goes down opens it for its own time, and a time that was still being worked out isn't that one's. */
    @Test
    fun closingDropsTheTimeAtOnce() =
        runTest {
            val viewModel = logger()
            val _ = show(viewModel)
            viewModel.open(pickedMillis = 5)
            val slow = CompletableDeferred<Unit>().also { fake.loggerTimeHold = it }
            fake.loggerTimeAnswers += BridgeResult.Ok(LoggerFixtures.AN_HOUR_AGO)
            viewModel.pickAgo(60)
            viewModel.close()
            viewModel.open()
            slow.complete(Unit)
            assertNull(asked.last().pickedMillis)
        }

    /** It logs for now still, and says so whatever is looked up meanwhile. Trying again is for the time, and not for the rows. */
    @Test
    fun aTimeThatCouldntBeWorkedOutIsSaidAndPickedAgain() =
        runTest {
            val viewModel = logger()
            val _ = show(viewModel)
            viewModel.open()
            fake.loggerTimeAnswers += lost
            viewModel.pickAgo(30)
            val picked = MacroPickedTime(null, null, null, 30)
            assertEquals(picked, viewModel.state.value.unpicked)
            assertNull(viewModel.state.value.problem)
            assertNull(asked.last().pickedMillis)
            viewModel.type("ban")
            assertEquals(picked, viewModel.state.value.unpicked)
            fake.loggerTimeAnswers += BridgeResult.Ok(LoggerFixtures.AN_HOUR_AGO)
            viewModel.pickAgain()
            assertEquals(listOf(picked, picked), fake.loggerTimeCalls.map { it.first })
            assertNull(viewModel.state.value.unpicked)
            assertEquals(LoggerFixtures.AN_HOUR_AGO.millis, asked.last().pickedMillis)
        }

    /** The list goes to its foot for what's new to be said, and a second tap is held back by it. */
    @Test
    fun theSameTimeThatFailsAgainIsNew() =
        runTest {
            val viewModel = logger()
            val _ = show(viewModel)
            viewModel.open()
            fake.loggerTimeAnswers += lost
            viewModel.pickAgo(30)
            val first = viewModel.state.value
            fake.loggerTimeAnswers += lost
            viewModel.pickAgo(30)
            assertEquals(first.unpicked, viewModel.state.value.unpicked)
            assertNotEquals(first, viewModel.state.value)
        }

    /** By another time, by the person's word, and at midnight, which takes it to another day. */
    @Test
    fun aTimeThatCouldntBeWorkedOutIsOver() =
        runTest {
            val model = model(LogFixtures.STATUS.copy(revision = 9, today = "2026-12-15"))
            val viewModel = logger(model)
            val _ = show(viewModel)
            viewModel.open()
            val ends =
                listOf(viewModel::pickNow, { viewModel.pick(5) }, viewModel::letGoOfTheTime, { model.refresh() })
            for (end in ends) {
                fake.loggerTimeAnswers += lost
                viewModel.pick(hour = 8, minute = 0)
                assertNotNull(viewModel.state.value.unpicked)
                end()
                assertNull(viewModel.state.value.unpicked)
            }
        }

    /** Learned from what was logged elsewhere, or as an hour came round: what's worth logging again is another list by then. */
    @Test
    fun itAsksAgainWithWhatsBeenLearnedSince() =
        runTest {
            val model = model(LogFixtures.STATUS.copy(analysis = LogFixtures.STATUS.analysis + 1))
            val viewModel = logger(model)
            val _ = show(viewModel)
            viewModel.open()
            assertEquals(1, asked.size)
            model.refresh()
            assertEquals(2, asked.size)
        }

    @Test
    fun midnightTakesTheLoggerToTodayAndDropsItsTime() =
        runTest {
            val model = model(LogFixtures.STATUS.copy(today = "2026-12-15"))
            val viewModel = logger(model)
            val _ = show(viewModel)
            viewModel.open("2026-12-13", pickedMillis = 5, words = "eggs")
            model.refresh()
            assertEquals(MacroLoggerRequest("eggs", null, null, search = false), asked.last())
            fake.receipts += done
            viewModel.log("eggs")
            assertNull(sent.single().day)
        }

    /** What's opened over the logger logs at the same time as its rows do. */
    @Test
    fun whatItLogsAtIsSaid() =
        runTest {
            val model = model(LogFixtures.STATUS.copy(today = "2026-12-15"))
            val viewModel = logger(model)
            val _ = show(viewModel)

            fun at() = viewModel.state.value.let { it.day to it.pickedMillis }
            viewModel.open("2026-12-13", pickedMillis = 5)
            assertEquals("2026-12-13" to 5L, at())
            viewModel.pick(6)
            assertEquals("2026-12-13" to 6L, at())
            viewModel.pickNow()
            assertEquals("2026-12-13" to null, at())
            viewModel.pick(6)
            assertEquals(
                "2026-12-13" to 6L,
                logger(model).state.value.let { it.day to it.pickedMillis },
                "After the app was ended",
            )
            model.refresh()
            assertEquals(null to null, at(), "Midnight")
            viewModel.close()
            viewModel.open()
            assertEquals(null to null, at())
        }

    /** The system has ended the app with the logger open. The words are the field's to keep. */
    @Test
    fun itsOpenAgainAfterTheAppWasEnded() =
        runTest {
            logger().open("2026-12-13", pickedMillis = 5)
            val viewModel = logger()
            val _ = show(viewModel)
            assertEquals(MacroLoggerRequest("", "2026-12-13", 5, search = false), asked.single())
            assertEquals(1, viewModel.state.value.opening, "And the same one")
            viewModel.close()
            assertNull(logger().state.value.opening)
        }

    /** And midnight has gone by since. */
    @Test
    fun andForTodayIfItsAnotherDay() =
        runTest {
            logger().open("2026-12-13", pickedMillis = 5)
            fake.statusAnswers.clear()
            fake.statusAnswers += BridgeResult.Ok(LogFixtures.STATUS.copy(today = "2026-12-15"))
            val model = MacroAppModel(fake, { 7L }, MutableStateFlow("Europe/Oslo"), {}, CoroutineScope(dispatcher))
            val _ = show(logger(model))
            assertEquals(MacroLoggerRequest("", null, null, search = false), asked.single())
        }

    // Logging

    /** The words are in the field until the answer, and until the field has let go of them. */
    @Test
    fun theSecondReturnWaitsForTheFirst() =
        runTest {
            val viewModel = logger()
            val _ = show(viewModel)
            viewModel.open()
            viewModel.type("eggs")
            val slow = CompletableDeferred<Unit>().also { fake.writeHold = it }
            fake.receipts += done
            viewModel.log("eggs")
            viewModel.log("eggs")
            slow.complete(Unit)
            assertEquals("eggs", viewModel.state.value.logged)
            viewModel.log("eggs")
            assertEquals(1, sent.size)
            viewModel.took("eggs")
            assertNull(viewModel.state.value.logged)

            // Typed again, it's another.
            fake.receipts += done
            viewModel.log("eggs")
            assertEquals(2, sent.distinctBy { it.action }.size)
        }

    @Test
    fun aRowLogsForTheWordsThatAreThere() =
        runTest {
            val viewModel = logger()
            val _ = show(viewModel)
            viewModel.open()
            fake.receipts += listOf(done, done)
            viewModel.log(LoggerFixtures.YOGURT, text = "greek yo")
            assertEquals(LoggerFixtures.YOGURT.id to null, sent.single().let { it.row to it.text })
            assertEquals("greek yo", viewModel.state.value.logged)
            viewModel.took("greek yo")
            viewModel.log(LoggerFixtures.YOGURT, text = "")
            assertNull(viewModel.state.value.logged, "There's nothing to let go of")
            assertEquals(2, viewModel.state.value.logs)
        }

    /** What was logged isn't known, so the same again is the same tap, also from the row's next id. */
    @Test
    fun whatFailedLeavesItsWords() =
        runTest {
            val model = model()
            val viewModel = logger(model)
            val _ = show(viewModel)
            viewModel.open()
            fake.receipts += listOf(lost, lost, done)
            viewModel.log(LoggerFixtures.YOGURT, text = "greek")
            assertNull(viewModel.state.value.logged)
            assertNotNull(model.problem.value)
            viewModel.log(LoggerFixtures.YOGURT.copy(id = "another/0"), text = "greek")
            assertEquals(sent[0], sent[1])
            model.tryAgain(assertNotNull(model.problem.value))
            assertEquals(sent[0], sent[2])
            assertEquals("greek", viewModel.state.value.logged)
            assertNull(model.problem.value)
        }

    @Test
    fun anotherFoodOrTimeIsAnotherTap() =
        runTest {
            val viewModel = logger()
            val _ = show(viewModel)
            viewModel.open()
            fake.receipts += listOf(lost, lost, lost)
            viewModel.log(LoggerFixtures.YOGURT, text = "")
            viewModel.log(LoggerFixtures.YOGURT.copy(kcal = 200), text = "")
            viewModel.pick(5)
            viewModel.log(LoggerFixtures.YOGURT, text = "")
            assertEquals(3, sent.distinctBy { it.action }.size)
        }

    /** Return can be before anything is listed for the words, so it's them that couldn't be logged. Another food puts nothing right. */
    @Test
    fun whatFailedBeforeItWasListedIsntPutRightByAnother() =
        runTest {
            val model = model()
            val viewModel = logger(model)
            viewModel.open()
            fake.receipts += listOf(lost, done, done)
            viewModel.log("eggs")
            viewModel.log("milk")
            val problem = assertNotNull(model.problem.value, "The eggs aren't in")
            model.tryAgain(problem)
            assertEquals(listOf("eggs", "milk", "eggs"), sent.map { it.text })
            assertEquals(sent[0], sent[2])
            assertNull(model.problem.value)
        }

    /** A sheet over it logs what its words found, now or by trying again. They're in the log then, so the field lets go of them. */
    @Test
    fun whatASheetLoggedIsTheEndOfItsWords() =
        runTest {
            val viewModel = logger()
            val _ = show(viewModel)
            viewModel.open()
            viewModel.type("rice")
            val whenIn = viewModel.whenIn("rice")
            assertNull(viewModel.state.value.logged)
            whenIn()
            assertEquals("rice", viewModel.state.value.logged)
            assertEquals(1, viewModel.state.value.logs)
        }

    /** Tried again once it's another opening, or another day, the same words are there for something else. */
    @Test
    fun whatASheetLoggedLaterLeavesTheField() =
        runTest {
            val model = model(LogFixtures.STATUS.copy(revision = 9, today = "2026-12-15"))
            val viewModel = logger(model)
            val _ = show(viewModel)
            viewModel.open()
            val before = viewModel.whenIn("rice")
            viewModel.close()
            viewModel.open(words = "rice")
            before()
            assertNull(viewModel.state.value.logged)
            assertEquals(0, viewModel.state.value.logs)
            val lastNight = viewModel.whenIn("rice")
            model.refresh()
            lastNight()
            assertNull(viewModel.state.value.logged)
        }

    /** Tried again once the logger has been closed, or for the day it was on, it's not for the words that are there by then. */
    @Test
    fun triedAgainLaterItLeavesTheField() =
        runTest {
            val model = model()
            val viewModel = logger(model)
            val _ = show(viewModel)
            viewModel.open("2026-12-13")
            fake.receipts += listOf(lost, done)
            viewModel.log("eggs")
            viewModel.close()
            viewModel.open(words = "eggs")
            model.tryAgain(assertNotNull(model.problem.value))
            assertEquals("2026-12-13", sent.last().day)
            assertNull(viewModel.state.value.logged)
            assertEquals(0, viewModel.state.value.logs)
        }

    @Test
    fun aRowThatsTooOldIsAskedForAgain() =
        runTest {
            val viewModel = logger()
            val _ = show(viewModel)
            viewModel.open()
            val before = asked.size
            fake.receipts +=
                BridgeResult.Ok(LogFixtures.DELETED.copy(kind = MacroReceipts.TOO_LATE, undo = null, canRetry = false))
            viewModel.log(LoggerFixtures.YOGURT, text = "greek")
            assertEquals(before + 1, asked.size)
            assertNull(viewModel.state.value.logged)
        }

    @Test
    fun nothingFoundLeavesTheWords() =
        runTest {
            val viewModel = logger()
            val _ = show(viewModel)
            viewModel.open()
            fake.receipts += BridgeResult.Ok(LogFixtures.DELETED.copy(kind = MacroReceipts.NOTHING, undo = null))
            viewModel.log("flurbx")
            viewModel.log("  ")
            assertEquals("flurbx", sent.single().text)
            assertNull(viewModel.state.value.logged)
            assertNotEquals("", sent.single().action)
        }
}
