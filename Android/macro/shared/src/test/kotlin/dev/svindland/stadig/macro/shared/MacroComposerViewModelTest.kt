package dev.svindland.stadig.macro.shared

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
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue

/**
 * A composer's ViewModel over a fake bridge: when it asks Swift what's typed comes to, which of the answers it shows, and what each tap
 * logs and leaves in the field. The field is a string here, which takes what's left as the real one does.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroComposerViewModelTest {
    private val fake = FakeMacroAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()

    @BeforeTest
    fun setMain() {
        Dispatchers.setMain(dispatcher)
        fake.composerOf = { screen(it.text) }
        // The analysis after a write, which no test here is about.
        repeat(9) { fake.settleAnswers += BridgeResult.Ok(LogFixtures.EVERY_FIELD.status) }
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun status(
        revision: Long = 3,
        analysis: Long = 2,
        today: String = "2026-12-14",
    ) = MacroAppStatus(onboarded = true, revision = revision, analysis = analysis, today = today, supplements = false)

    private var checkZone: suspend () -> Unit = {}
    private val zone = MutableStateFlow("Europe/Oslo")

    /** A model that has read [status], with what a test says it reads after that. */
    private fun model(vararg later: MacroAppStatus): MacroAppModel {
        fake.statusAnswers += (listOf(status()) + later).map { BridgeResult.Ok(it) }
        return MacroAppModel(fake, { 7L }, zone, { checkZone() }, CoroutineScope(dispatcher))
    }

    private fun composer(model: MacroAppModel = model()) = MacroComposerViewModel(model, MacroComposerField.TODAY)

    /** What Swift says of [text], told by its text. Eggs are what everything could be. */
    private fun screen(
        text: String,
        searching: Boolean = false,
        tiles: List<MacroTile> = emptyList(),
    ) = MacroComposerScreen(
        text = text,
        searching = searching,
        hasCatalog = true,
        matches = if (text.isBlank()) emptyList() else listOf(ComposerFixtures.YOGURT),
        earlier = emptyList(),
        tiles = tiles,
        goesWith = null,
        header = ComposerFixtures.TYPED.header,
        foods = if (text.isBlank()) 0 else 1,
    )

    private fun logged(
        keeping: String = "",
        receipt: MacroReceipt = LogFixtures.EVERY_FIELD.copy(canRetry = null, repeated = false),
        find: String? = null,
    ) = BridgeResult.Ok(MacroComposerLogged(receipt, keeping, find))

    /** The composer on screen: it shows the state for as long as the job runs. */
    private fun TestScope.show(viewModel: MacroComposerViewModel): Job =
        backgroundScope.launch(dispatcher) { viewModel.state.collect {} }

    /** The texts asked about, and whether each was to be searched for. */
    private val asked get() = fake.composerCalls.map { it.first.text to it.first.search }

    private val sent get() = fake.composerLogCalls.map { it.first }

    // When it asks

    /** A composer off the screen, and one with nothing in it and no keyboard, which shows nothing of what Swift would say. */
    @Test
    fun itAsksOnlyWhileTheresSomethingToShow() =
        runTest {
            val viewModel = composer()
            viewModel.type("egg")
            assertEquals(emptyList(), asked)
            val page = show(viewModel)
            assertEquals(listOf("egg" to false), asked)
            page.cancel()
            viewModel.type("eggs")
            assertEquals(1, asked.size)
            viewModel.type("")
            val _ = show(viewModel)
            assertEquals(1, asked.size)
            assertNull(viewModel.state.value.screen)
            viewModel.typing(true)
            assertEquals("" to false, asked.last())
            assertEquals(
                "",
                viewModel.state.value.screen
                    ?.text,
            )
        }

    /** A tab left and come back to, or a rotation. */
    @Test
    fun aPageShownAgainWithNothingNewAsksNothing() =
        runTest {
            val viewModel = composer()
            viewModel.type("egg")
            show(viewModel).cancel()
            val _ = show(viewModel)
            assertEquals(1, asked.size)
        }

    /** What's known answers at once, and only what isn't is searched for, a beat after the last key. */
    @Test
    fun itSearchesABeatLater() =
        runTest {
            fake.composerOf = { screen(it.text, searching = !it.search) }
            val viewModel = composer()
            val _ = show(viewModel)
            viewModel.type("egg")
            assertEquals(listOf("egg" to false), asked)
            advanceTimeBy(90)
            assertEquals(1, asked.size)
            runCurrent()
            assertEquals(listOf("egg" to false, "egg" to true), asked)
            assertEquals(
                false,
                viewModel.state.value.screen
                    ?.searching,
            )

            fake.composerOf = { screen(it.text) }
            viewModel.type("eggs")
            advanceTimeBy(1_000)
            assertEquals("eggs" to false, asked.last(), "there was nothing to search for")
        }

    /** Return logs the best match of the lists there are by then, so the page has theirs before anything else, and nothing in between. */
    @Test
    fun otherListsAreSearchedAtOnce() =
        runTest {
            fake.composerOf = { screen(it.text, searching = !it.search) }
            val model = model()
            val viewModel = composer(model)
            val seen = show(viewModel)
            viewModel.type("egg")
            advanceTimeBy(91)
            var before = asked.size

            suspend fun open(changed: Boolean): List<Pair<String, Boolean>> {
                before = asked.size
                fake.catalogAnswers += BridgeResult.Ok(MacroCatalogsOpened(foods = true, supplements = false, changed))
                val _ = model.openCatalogs()
                return asked.drop(before)
            }
            assertEquals(emptyList(), open(changed = false), "the same lists")
            assertEquals(listOf("egg" to true), open(changed = true))
            advanceTimeBy(1_000)
            assertEquals(before + 1, asked.size)
            viewModel.type("eggs")
            assertEquals("eggs" to false, asked.last(), "A key has its beat again")
            advanceTimeBy(91)
            seen.cancel()
            assertEquals(emptyList(), open(changed = true), "Nobody sees it")
            val _ = show(viewModel)
            assertEquals(listOf("eggs" to true), asked.drop(before))
        }

    /** Neither the beat nor a call still waiting for its turn, as one does behind a search: that never reaches Swift. */
    @Test
    fun aNewKeyDropsTheSearchBefore() =
        runTest {
            fake.composerOf = { screen(it.text, searching = !it.search) }
            val viewModel = composer()
            val _ = show(viewModel)
            viewModel.type("e")
            advanceTimeBy(50)
            viewModel.type("eg")
            advanceTimeBy(50)
            assertEquals(listOf("e" to false, "eg" to false), asked)

            val turn = CompletableDeferred<Unit>()
            checkZone = { turn.await() }
            advanceTimeBy(50)
            viewModel.type("egg")
            assertEquals(2, asked.size)
            turn.complete(Unit)
            assertEquals(listOf("e" to false, "eg" to false, "egg" to false), asked)
        }

    @Test
    fun anOldAnswerIsntShown() =
        runTest {
            val slow = CompletableDeferred<Unit>().also { fake.composerHold = it }
            val viewModel = composer()
            val _ = show(viewModel)
            viewModel.type("egg")
            viewModel.type("eggs")
            assertEquals(
                "eggs",
                viewModel.state.value.screen
                    ?.text,
            )
            slow.complete(Unit)
            assertEquals(
                "eggs",
                viewModel.state.value.screen
                    ?.text,
            )
        }

    /** What's left of the day moves with a write from anywhere, and with an analysis; and another day has its own. */
    @Test
    fun anotherDayOrANewStatusAsksAgain() =
        runTest {
            val model = model(status(), status(revision = 4), status(revision = 4, analysis = 3))
            val viewModel = composer(model)
            val _ = show(viewModel)
            viewModel.type("egg")
            model.refresh()
            assertEquals(1, asked.size, "the same status, read again")
            model.refresh()
            assertEquals(2, asked.size)
            model.refresh()
            assertEquals(3, asked.size)
            viewModel.show("2026-12-13")
            assertEquals(listOf(null, null, null, "2026-12-13"), fake.composerCalls.map { it.first.day })
        }

    /** The old answer goes: its matches are for other words. */
    @Test
    fun anAskThatFailsIsSaidAndCanBeAskedAgain() =
        runTest {
            val viewModel = composer()
            val _ = show(viewModel)
            viewModel.type("egg")
            fake.composerAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            viewModel.type("eggs")
            assertEquals(BridgeProblem.Storage, viewModel.state.value.problem)
            assertNull(viewModel.state.value.screen)
            viewModel.retry()
            assertNull(viewModel.state.value.problem)
            assertEquals(
                "eggs",
                viewModel.state.value.screen
                    ?.text,
            )
        }

    // The tiles

    /** A tap on one of four that all moved up would log another. They're for the hour it is when the keyboard comes up. */
    @Test
    fun theTilesStayWhileTheKeyboardIsUp() =
        runTest {
            val oats = ComposerFixtures.EMPTY.tiles[0]
            val apples = ComposerFixtures.EMPTY.tiles[1]
            fake.composerOf = { screen(it.text, tiles = if (it.text.isBlank()) listOf(oats, apples) else emptyList()) }
            val model = model(status(revision = 4))
            val viewModel = composer(model)
            val _ = show(viewModel)
            viewModel.typing(true)
            assertEquals(listOf(oats, apples), viewModel.state.value.tiles)
            fake.composerOf = { screen(it.text, tiles = if (it.text.isBlank()) listOf(apples) else emptyList()) }
            model.refresh()
            viewModel.type("egg")
            viewModel.type("")
            assertEquals(listOf(oats, apples), viewModel.state.value.tiles)
            viewModel.typing(false)
            assertEquals(emptyList(), viewModel.state.value.tiles)
            viewModel.typing(true)
            assertEquals(listOf(apples), viewModel.state.value.tiles)
        }

    /** The words stay: a tile has nothing to do with them. */
    @Test
    fun aTileIsLoggedByItself() =
        runTest {
            val viewModel = composer()
            val _ = show(viewModel)
            viewModel.show("2026-12-14")
            viewModel.typing(true)
            fake.composerLogAnswers += logged()
            viewModel.log(ComposerFixtures.APPLES, viewModel.state.value)
            assertEquals(ComposerFixtures.APPLES.id, sent.single().tile)
            assertEquals("", sent.single().text)
            assertNull(viewModel.state.value.left)
            assertEquals(1, viewModel.state.value.logs)
        }

    /** The answer can come between two taps, and the screen be drawn after both: a hold that begins as it's drawn is too late for that. */
    @Test
    fun aTileTappedTwiceIsLoggedOnce() =
        runTest {
            val viewModel = composer()
            val _ = show(viewModel)
            viewModel.typing(true)
            fake.composerLogAnswers += listOf(logged(), logged())
            val drawn = viewModel.state.value
            viewModel.log(ComposerFixtures.APPLES, drawn)
            viewModel.log(ComposerFixtures.APPLES, drawn)
            assertEquals(1, sent.size)
            viewModel.log(ComposerFixtures.APPLES, viewModel.state.value)
            assertEquals(2, sent.size, "a second helping")
        }

    // Logging

    /** Return takes the words from the field itself: it can come before the field has said the last of them. */
    @Test
    fun returnLogsWhatsTyped() =
        runTest {
            val model = model()
            val viewModel = composer(model)
            val _ = show(viewModel)
            viewModel.show("2026-12-13")
            viewModel.typing(true)
            viewModel.type("2 egg")
            fake.composerLogAnswers += logged()
            viewModel.log("2 eggs")
            assertEquals("2 eggs" to "2026-12-13", sent.single().text to sent.single().day)
            assertNull(sent.single().pick)
            assertNotNull(model.news.value)
            val left = assertNotNull(viewModel.state.value.left)
            assertEquals(MacroWordsLeft("2 eggs", ""), left)
            viewModel.took(left, done = true)
            assertNull(viewModel.state.value.left)
            assertEquals(
                "",
                viewModel.state.value.screen
                    ?.text,
            )
            assertEquals(1, viewModel.state.value.logs)

            viewModel.log(" ")
            assertEquals(1, sent.size, "there was nothing typed")
        }

    /** What was typed while they went in isn't lost, and what's in isn't logged again: Swift says what's left of the words. */
    @Test
    fun typedOnWhileLoggingKeepsTheRest() =
        runTest {
            val viewModel = composer()
            val _ = show(viewModel)
            viewModel.typing(true)
            val slow = CompletableDeferred<Unit>().also { fake.composerLogHold = it }
            fake.composerLogAnswers += logged(keeping = "flurbx")
            viewModel.log("2 eggs, flurbx")
            viewModel.type("2 eggs, flurbx, ban")
            fake.composerOf = { screen(if (it.submitted == null) it.text else "flurbx, ban") }
            slow.complete(Unit)
            val request = fake.composerCalls.last().first
            assertEquals("2 eggs, flurbx" to "flurbx", request.submitted to request.keeping)
            assertEquals("2 eggs, flurbx, ban", request.text)
            val left = assertNotNull(viewModel.state.value.left)
            assertEquals(MacroWordsLeft("2 eggs, flurbx, ban", "flurbx, ban"), left)

            // One more letter was there first: the field keeps it, and asks again for what's left.
            viewModel.took(left, done = false)
            assertNull(viewModel.state.value.left)
            fake.composerOf = { screen(if (it.submitted == null) it.text else "flurbx, bana") }
            viewModel.type("2 eggs, flurbx, bana")
            val rest = assertNotNull(viewModel.state.value.left)
            assertEquals(MacroWordsLeft("2 eggs, flurbx, bana", "flurbx, bana"), rest)
            viewModel.took(rest, done = true)
            val last = fake.composerCalls.last().first
            assertEquals("flurbx, bana" to null, last.text to last.submitted)
        }

    /** The person took the words out and put the keyboard away before the answer. What's typed next is asked about by itself. */
    @Test
    fun wordsTakenOutMeanwhileAreOver() =
        runTest {
            val viewModel = composer()
            val _ = show(viewModel)
            viewModel.typing(true)
            viewModel.type("2 eggs")
            val slow = CompletableDeferred<Unit>().also { fake.composerLogHold = it }
            fake.composerLogAnswers += logged()
            viewModel.log("2 eggs")
            viewModel.type("")
            viewModel.typing(false)
            slow.complete(Unit)
            assertNull(viewModel.state.value.left)
            val before = fake.composerCalls.size
            viewModel.type("toast")
            val since = fake.composerCalls.drop(before).map { it.first.text to it.first.submitted }
            assertEquals(listOf<Pair<String, String?>>("toast" to null), since)
        }

    /** Nor again until the field has given up what's in: the second Return of two would log it twice. */
    @Test
    fun whileItLogsNothingElseDoes() =
        runTest {
            val viewModel = composer()
            val _ = show(viewModel)
            viewModel.typing(true)
            viewModel.type("2 eggs")
            val slow = CompletableDeferred<Unit>().also { fake.composerLogHold = it }
            fake.composerLogAnswers += logged()
            viewModel.log("2 eggs")
            viewModel.log("2 eggs")
            viewModel.log(ComposerFixtures.YOGURT, screen("2 eggs"), "2 eggs")
            viewModel.log(ComposerFixtures.APPLES, viewModel.state.value)
            assertEquals(1, sent.size)
            slow.complete(Unit)
            viewModel.log("2 eggs")
            viewModel.log(ComposerFixtures.YOGURT, screen("2 eggs"), "2 eggs")
            assertEquals(1, sent.size)
            viewModel.took(assertNotNull(viewModel.state.value.left), done = true)
            fake.composerLogAnswers += logged()
            viewModel.log("toast")
            assertEquals("toast", sent.last().text)
        }

    /** A letter more is in the field, and its own rows aren't there yet: the tap would leave it behind. */
    @Test
    fun aMatchIsLoggedForTheWordsItWasShownFor() =
        runTest {
            val viewModel = composer()
            val _ = show(viewModel)
            viewModel.type("2 egg")
            val drawn = assertNotNull(viewModel.state.value.screen)
            viewModel.log(ComposerFixtures.YOGURT, drawn, "2 eggs")
            assertEquals(emptyList(), sent)
            fake.composerLogAnswers += logged()
            viewModel.log(ComposerFixtures.YOGURT, drawn, "2 egg")
            assertEquals("2 egg" to ComposerFixtures.YOGURT.id, sent.single().text to sent.single().pick)
        }

    /** It was offered too long ago for Swift to know. That's said, and the row is there to tap again. */
    @Test
    fun aRowThatsTooOldIsAskedForAgain() =
        runTest {
            val model = model()
            val viewModel = composer(model)
            val _ = show(viewModel)
            viewModel.type("2 eggs")
            val before = asked.size
            val late = LogFixtures.EVERY_FIELD.copy(kind = MacroReceipts.TOO_LATE, canRetry = false, repeated = false)
            fake.composerLogAnswers += logged(keeping = "2 eggs", receipt = late)
            viewModel.log(ComposerFixtures.YOGURT, screen("2 eggs"), "2 eggs")
            assertNotNull(model.problem.value)
            assertEquals(before + 1, asked.size)
            assertNull(viewModel.state.value.left)
            assertEquals(0, viewModel.state.value.logs)
        }

    /**
     * It's the model that says so, with Try again. The same again has the same id, whoever sends it, since nobody knows that it isn't in;
     * other words are another log.
     */
    @Test
    fun aLogThatFailsKeepsTheWords() =
        runTest {
            val model = model()
            val viewModel = composer(model)
            val _ = show(viewModel)
            viewModel.type("2 eggs")
            val lost = BridgeResult.Failed(BridgeProblem.Storage)
            fake.composerLogAnswers += listOf(lost, lost, lost)
            viewModel.log("2 eggs")
            assertNull(viewModel.state.value.left)
            assertEquals(MacroTap(MacroDoing.SAVE, ComposerFixtures.YOGURT.fullName), model.problem.value?.tap)
            viewModel.log("2 eggs")
            assertEquals(sent[0], sent[1])
            viewModel.log("3 eggs")
            assertNotEquals(sent[0].action, sent[2].action)

            // Another tab, by now: the words go all the same.
            fake.composerLogAnswers += logged()
            assertNotNull(model.problem.value?.again).invoke()
            assertEquals(sent[2], sent[3])
            assertNull(model.problem.value)
            assertEquals(MacroWordsLeft("3 eggs", ""), viewModel.state.value.left)
        }

    /** What's on screen is of the words before, for a moment after each key. */
    @Test
    fun aFailureIsntSaidByAnotherFoodsName() =
        runTest {
            val model = model()
            val viewModel = composer(model)
            val _ = show(viewModel)
            viewModel.type("yogurt")
            fake.composerHold = CompletableDeferred()
            fake.composerLogAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            viewModel.log("banana")
            assertEquals(MacroTap(MacroDoing.SAVE, name = null), model.problem.value?.tap)
        }

    /** They're typed for today by now, though they read the same. What's there to see can be taken out, and what's gone can't be got back. */
    @Test
    fun lastNightsTriedAgainLeavesTheWords() =
        runTest {
            val model = model(status(today = "2026-12-15"))
            val viewModel = composer(model)
            val _ = show(viewModel)
            fake.composerLogAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            viewModel.type("2 eggs")
            viewModel.log("2 eggs")
            model.refresh()
            val after = LogFixtures.EVERY_FIELD.copy(status = status(today = "2026-12-15"), canRetry = null)
            fake.composerLogAnswers += listOf(logged(receipt = after), logged(receipt = after))
            model.tryAgain(assertNotNull(model.problem.value))
            assertEquals(sent[0], sent[1])
            assertNull(viewModel.state.value.left)
            assertNull(model.problem.value)
            viewModel.log("2 eggs")
            assertNotEquals(sent[0].action, sent[2].action, "breakfast's")
            assertEquals(MacroWordsLeft("2 eggs", ""), viewModel.state.value.left)
        }

    /** They were logged as they stand there, so left in the field they'd be logged again. */
    @Test
    fun wordsLoggedAsTheDayTurnsAreTaken() =
        runTest {
            val model = model(status(today = "2026-12-15"))
            val viewModel = composer(model)
            val _ = show(viewModel)
            val answer = CompletableDeferred<Unit>().also { fake.composerLogHold = it }
            fake.composerLogAnswers += logged()
            viewModel.type("2 eggs")
            viewModel.log("2 eggs")
            model.refresh()
            viewModel.show("2026-12-14")
            answer.complete(Unit)
            assertEquals(MacroWordsLeft("2 eggs", ""), viewModel.state.value.left)
        }

    @Test
    fun anotherDaysTriedAgainLeavesTheWords() =
        runTest {
            val model = model()
            val viewModel = composer(model)
            val _ = show(viewModel)
            viewModel.show("2026-12-13")
            fake.composerLogAnswers += listOf(BridgeResult.Failed(BridgeProblem.Storage), logged())
            viewModel.type("2 eggs")
            viewModel.log("2 eggs")
            viewModel.show("2026-12-12")
            model.tryAgain(assertNotNull(model.problem.value))
            assertEquals("2026-12-13", sent.last().day)
            assertNull(viewModel.state.value.left)
        }

    /** The first Return came before the answer to its words, so the next says something else than it did and would be another log. */
    @Test
    fun returnWaitsForWhatsTriedAgain() =
        runTest {
            val model = model()
            val viewModel = composer(model)
            val _ = show(viewModel)
            viewModel.typing(true)
            val lost = BridgeResult.Failed(BridgeProblem.Storage)
            fake.composerLogAnswers += lost
            viewModel.type("2 egg")
            val answer = CompletableDeferred<Unit>().also { fake.composerHold = it }
            viewModel.log("2 eggs")
            answer.complete(Unit)
            assertEquals(
                "2 eggs",
                viewModel.state.value.screen
                    ?.text,
            )
            // From the press on: its call can still be waiting for its turn.
            val turn = CompletableDeferred<Unit>()
            checkZone = { turn.await() }
            model.tryAgain(assertNotNull(model.problem.value))
            checkZone = {}
            viewModel.log("2 eggs")
            assertEquals(1, sent.size)
            val slow = CompletableDeferred<Unit>().also { fake.composerLogHold = it }
            fake.composerLogAnswers += lost
            turn.complete(Unit)
            viewModel.log("2 eggs")
            assertEquals(listOf(sent[0], sent[0]), sent)

            // It failed again, and Return is taken again.
            slow.complete(Unit)
            fake.composerLogAnswers += logged()
            viewModel.log("2 eggs")
            assertEquals(3, sent.size)
            assertEquals(MacroWordsLeft("2 eggs", ""), viewModel.state.value.left)
        }

    /** The row is offered anew in every answer, under another id. It's the same tap while it says the same for the same words. */
    @Test
    fun aMatchTappedAgainIsTheSameLog() =
        runTest {
            val viewModel = composer()
            val _ = show(viewModel)
            viewModel.type("2 eggs")
            val lost = BridgeResult.Failed(BridgeProblem.Storage)
            fake.composerLogAnswers += listOf(lost, lost, lost)
            viewModel.log(ComposerFixtures.YOGURT, screen("2 eggs"), "2 eggs")
            viewModel.log(ComposerFixtures.YOGURT.copy(id = "another"), screen("2 eggs"), "2 eggs")
            assertEquals(sent[0], sent[1], "as it was offered first")
            viewModel.log(ComposerFixtures.YOGURT.copy(kcal = 1), screen("2 eggs"), "2 eggs")
            assertNotEquals(sent[0].action, sent[2].action, "another amount")
        }

    /** Sent again it would log what the screen said at first (MacroCore's `aReturnTriedAgainLogsWhatItWorkedOut`). */
    @Test
    fun returnAfterTheScreenSaysOtherwiseIsAnotherLog() =
        runTest {
            val viewModel = composer()
            val _ = show(viewModel)
            viewModel.type("2 eggs")
            val lost = BridgeResult.Failed(BridgeProblem.Storage)
            fake.composerLogAnswers += listOf(lost, lost, lost)
            viewModel.log("2 eggs")
            viewModel.retry()
            viewModel.log("2 eggs")
            assertEquals(sent[0], sent[1])
            fake.composerOf = { screen(it.text).copy(matches = listOf(ComposerFixtures.YOGURT.copy(kcal = 365))) }
            viewModel.retry()
            viewModel.log("2 eggs")
            assertNotEquals(sent[0].action, sent[2].action)
        }

    /** Sent as the failed one it would go to that one's day, at its time, though its message has gone. */
    @Test
    fun aFailureThatWasDismissedIsOver() =
        runTest {
            val model = model()
            val viewModel = composer(model)
            val _ = show(viewModel)
            val lost = BridgeResult.Failed(BridgeProblem.Storage)
            fake.composerLogAnswers += listOf(lost, lost, lost, lost)
            viewModel.type("2 eggs")
            viewModel.log("2 eggs")
            model.dismiss(assertNotNull(model.problem.value))
            viewModel.log("2 eggs")
            assertNotEquals(sent[0].action, sent[1].action)

            // A tile's too, and the field's, which is still held, keeps its own.
            viewModel.log(ComposerFixtures.APPLES, viewModel.state.value)
            model.dismiss(assertNotNull(model.problem.value))
            fake.composerLogAnswers += lost
            viewModel.log(ComposerFixtures.APPLES, viewModel.state.value)
            assertNotEquals(sent[2].action, sent[3].action)
            viewModel.log("2 eggs")
            assertEquals(sent[1], sent[4])
        }

    /** What failed next in the same field is said in its place, and it can't be tried again any more. */
    @Test
    fun aFailureThatAnotherTookThePlaceOfIsOver() =
        runTest {
            val viewModel = composer()
            val _ = show(viewModel)
            val lost = BridgeResult.Failed(BridgeProblem.Storage)
            fake.composerLogAnswers += listOf(lost, lost, lost, lost)
            for (text in listOf("2 eggs", "3 eggs", "2 eggs", "2 eggs")) {
                viewModel.type(text)
                viewModel.log(text)
            }
            assertNotEquals(sent[0].action, sent[2].action)
            assertEquals(sent[2], sent[3])
        }

    /** At breakfast it's today's, and last night's is still said, to be tried again for last night or let go of. */
    @Test
    fun theSameTheDayAfterIsAnotherLog() =
        runTest {
            val model = model(status(today = "2026-12-15"))
            val viewModel = composer(model)
            val _ = show(viewModel)
            val lost = BridgeResult.Failed(BridgeProblem.Storage)
            fake.composerLogAnswers += listOf(lost, lost)
            viewModel.type("2 eggs")
            viewModel.log("2 eggs")
            viewModel.log(ComposerFixtures.APPLES, viewModel.state.value)
            val evening = model.problem.value
            model.refresh()
            val after =
                LogFixtures.EVERY_FIELD.copy(
                    status = status(today = "2026-12-15"),
                    canRetry = null,
                    repeated = false,
                )
            fake.composerLogAnswers += listOf(logged(receipt = after), logged(receipt = after), logged(receipt = after))
            viewModel.log(ComposerFixtures.APPLES, viewModel.state.value)
            assertNotEquals(sent[1].action, sent[2].action)
            assertSame(evening, model.problem.value)
            viewModel.log("2 eggs")
            assertNotEquals(sent[0].action, sent[3].action)
            assertSame(evening, model.problem.value)
            model.tryAgain(assertNotNull(evening))
            assertEquals(sent[1], sent[4])
            assertEquals(MacroTap(MacroDoing.SAVE, ComposerFixtures.YOGURT.fullName), model.problem.value?.tap)
        }

    /** It was out as the day changed. */
    @Test
    fun aLogThatFailsAfterMidnightIsTheEveningsToo() =
        runTest {
            val model = model(status(today = "2026-12-15"))
            val viewModel = composer(model)
            val _ = show(viewModel)
            val turn = CompletableDeferred<Unit>()
            val lost = BridgeResult.Failed(BridgeProblem.Storage)
            fake.composerLogAnswers += listOf(lost, lost)
            viewModel.type("2 eggs")
            checkZone = { turn.await() }
            viewModel.log("2 eggs")
            checkZone = {}
            model.refresh()
            turn.complete(Unit)
            viewModel.log("2 eggs")
            assertNotEquals(sent[0].action, sent[1].action)
        }

    /** The hour is another there, and so may the day be. Back in the first zone it's later than it was. */
    @Test
    fun theSameInAnotherZoneIsAnotherLog() =
        runTest {
            val model = model(status(), status())
            val viewModel = composer(model)
            val _ = show(viewModel)
            val lost = BridgeResult.Failed(BridgeProblem.Storage)
            fake.composerLogAnswers += listOf(lost, lost, lost)
            viewModel.type("2 eggs")
            viewModel.log("2 eggs")
            zone.value = "Europe/London"
            zone.value = "Europe/Oslo"
            viewModel.log("2 eggs")
            assertNotEquals(sent[0].action, sent[1].action)
            viewModel.log("2 eggs")
            assertEquals(sent[1], sent[2])
        }

    /** A second helping, typed or tapped once Try again has the first in. */
    @Test
    fun theSameOnceTheFirstIsInIsAnotherLog() =
        runTest {
            val model = model()
            val viewModel = composer(model)
            val _ = show(viewModel)
            fake.composerLogAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            viewModel.log(ComposerFixtures.APPLES, viewModel.state.value)
            fake.composerLogAnswers += listOf(logged(), logged())
            model.tryAgain(assertNotNull(model.problem.value))
            assertEquals(sent[0], sent[1])
            viewModel.log(ComposerFixtures.APPLES, viewModel.state.value)
            assertNotEquals(sent[0].action, sent[2].action)
        }

    /** A tile that couldn't be saved is said until that tile is, whatever is typed meanwhile. */
    @Test
    fun aTilesFailureIsItsOwn() =
        runTest {
            val model = model()
            val viewModel = composer(model)
            val _ = show(viewModel)
            viewModel.typing(true)
            fake.composerLogAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            viewModel.log(ComposerFixtures.APPLES, viewModel.state.value)
            assertEquals(
                ComposerFixtures.APPLES.fullName,
                model.problem.value
                    ?.tap
                    ?.name,
            )
            fake.composerLogAnswers += logged()
            viewModel.log("2 eggs")
            assertNotNull(model.problem.value)
            fake.composerLogAnswers += logged()
            viewModel.log(ComposerFixtures.APPLES, viewModel.state.value)
            assertEquals(sent[0], sent[2])
            assertNull(model.problem.value)
        }

    /** A picture alone, which is no food to look for. What failed before isn't in either. */
    @Test
    fun nothingToLogLeavesTheField() =
        runTest {
            val model = model()
            val viewModel = composer(model)
            val _ = show(viewModel)
            fake.composerLogAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            viewModel.log("2 eggs")
            val failed = model.problem.value
            fake.composerLogAnswers += logged(keeping = "🍕", receipt = NOTHING)
            viewModel.log("🍕")
            assertNull(viewModel.state.value.left)
            assertNull(viewModel.state.value.find)
            assertNull(model.news.value)
            assertEquals(0, viewModel.state.value.logs)
            assertSame(failed, model.problem.value)
            assertTrue(model.state.value is MacroAppState.Ready)
        }

    /** What's past the first five hundred letters comes to the front for the next Return, though none of those was a food. */
    @Test
    fun whatWasntReadComesFirstThoughNothingWasLogged() =
        runTest {
            val viewModel = composer(model())
            val _ = show(viewModel)
            viewModel.type("🍕, 2 eggs")
            fake.composerLogAnswers += logged(keeping = "2 eggs, 🍕", receipt = NOTHING)
            viewModel.log("🍕, 2 eggs")
            val left = viewModel.state.value.left
            assertEquals(MacroWordsLeft("🍕, 2 eggs", "2 eggs, 🍕"), left)
            assertEquals(0, viewModel.state.value.logs)

            viewModel.took(checkNotNull(left), done = true)
            fake.composerLogAnswers += logged()
            viewModel.log("2 eggs, 🍕")
            assertEquals(MacroWordsLeft("2 eggs, 🍕", ""), viewModel.state.value.left)
        }

    /** They go to the logger and out of the field, with foods logged beside them or without, and once. */
    @Test
    fun wordsNothingIsFoundForGoToTheLogger() =
        runTest {
            val viewModel = composer()
            val _ = show(viewModel)
            viewModel.type("2 eggs, flurbx")
            fake.composerLogAnswers += logged(find = "flurbx")
            viewModel.log("2 eggs, flurbx")
            assertEquals("flurbx", viewModel.state.value.find)
            assertNull(viewModel.state.value.left, "Not before the logger has them")
            viewModel.log("2 eggs, flurbx")
            assertEquals(1, fake.composerLogCalls.size, "The eggs are in")
            viewModel.found("flurbx", opened = true)
            assertNull(viewModel.state.value.find)
            assertEquals(MacroWordsLeft("2 eggs, flurbx", ""), viewModel.state.value.left)
            viewModel.took(checkNotNull(viewModel.state.value.left), done = true)

            viewModel.type("zorblat")
            fake.composerLogAnswers += logged(receipt = NOTHING, find = "zorblat")
            viewModel.log("zorblat")
            assertEquals("zorblat", viewModel.state.value.find)
            viewModel.found("zorblat", opened = true)
            assertEquals(MacroWordsLeft("zorblat", ""), viewModel.state.value.left)
            assertEquals(1, viewModel.state.value.logs)
        }

    /** The logger was opened for something else meanwhile. What was found is logged, and only that leaves the field. */
    @Test
    fun wordsTheLoggerDidntTakeStay() =
        runTest {
            val viewModel = composer()
            val _ = show(viewModel)
            viewModel.type("2 eggs, flurbx, t")
            fake.composerLogAnswers += logged(keeping = "t", find = "flurbx")
            viewModel.log("2 eggs, flurbx, t")
            viewModel.found("flurbx", opened = false)
            assertNull(viewModel.state.value.find)
            val left = assertNotNull(viewModel.state.value.left)
            assertEquals(MacroWordsLeft("2 eggs, flurbx, t", "flurbx, t"), left)
            viewModel.took(left, done = true)

            viewModel.type("zorblat")
            fake.composerLogAnswers += logged(receipt = NOTHING, find = "zorblat")
            viewModel.log("zorblat")
            viewModel.found("zorblat", opened = false)
            assertNull(viewModel.state.value.left)
            fake.composerLogAnswers += logged(receipt = NOTHING, find = "zorblat")
            viewModel.log("zorblat")
            assertEquals("zorblat", viewModel.state.value.find, "Return asks for them again")
        }

    /** Another tab is shown by the time the answer comes, or before the logger could open: it doesn't once this one is shown again. */
    @Test
    fun wordsFoundOnAnotherTabStayHere() =
        runTest {
            val viewModel = composer()
            var shown = show(viewModel)
            viewModel.type("2 eggs, flurbx")
            fake.composerLogAnswers += logged(find = "flurbx")
            viewModel.log("2 eggs, flurbx")
            assertEquals("flurbx", viewModel.state.value.find)
            shown.cancel()
            assertNull(viewModel.state.value.find)
            shown = show(viewModel)
            val left = assertNotNull(viewModel.state.value.left)
            assertEquals("flurbx", left.to)
            viewModel.took(left, done = true)

            shown.cancel()
            fake.composerLogAnswers += logged(receipt = NOTHING, find = "flurbx")
            viewModel.log("flurbx")
            assertNull(viewModel.state.value.find)
            val _ = show(viewModel)
            assertNull(viewModel.state.value.find)
            assertNull(viewModel.state.value.left, "They're there")
        }

    private companion object {
        /** What Swift answers when there was nothing to log. */
        val NOTHING =
            LogFixtures.EVERY_FIELD.copy(
                kind = MacroReceipts.NOTHING,
                foods = 0,
                undo = null,
                canRetry = null,
            )
    }
}
