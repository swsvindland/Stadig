package dev.svindland.stadig.swift

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/**
 * What an app asks of the editor that Stadig Lift's sheets don't: a run of typing, taps on things of any kind, and a save that's told
 * when it's the same one again. The rest is held by Lift's own sheets (`TodaySheetsViewModelTest`).
 */
@OptIn(ExperimentalCoroutinesApi::class)
class SheetEditorTest {
    private data class Request(
        val what: String,
        val draft: String,
        val again: Boolean = false,
    )

    private data class Screen(
        val draft: String,
        val done: Boolean = false,
        /** What Swift says of the draft. */
        val says: String = "",
        /** What's stored, as a page's copy has it. */
        val stored: String = "",
    )

    private data class Tap(
        val on: String,
        val out: Boolean,
    )

    /** The app's problems, as its model keeps them. */
    private class Place : ProblemPlace {
        val said = linkedMapOf<Any, AppProblem>()

        /** It lets go of all that's over, as if the person had dismissed it: put right, or a newer one has taken its place. */
        var letsGo = false

        override fun say(
            about: Any,
            problem: AppProblem,
        ) {
            val older = said.put(about, problem)
            if (letsGo && older !== problem) older?.letGo()
        }

        override fun settle(
            about: Any,
            only: AppProblem?,
        ) {
            if (only != null && said[about] !== only) return
            val over = said.remove(about)
            if (letsGo) over?.letGo()
        }
    }

    private val place = Place()
    private val asked = mutableListOf<Request>()

    /** What Swift has to answer yet, oldest first. */
    private val waiting = ArrayDeque<CompletableDeferred<BridgeResult<Screen>>>()
    private var shown: SheetState<Screen>? = null
    private var taps = emptyList<Tap>()
    private var finished = false

    /** What the sheet does with what it's shown. */
    private var whenShown = {}

    private fun TestScope.editor(about: (String) -> Any = { "it" }) =
        SheetEditor(
            backgroundScope,
            OwnProblems(place),
            SheetCalls(
                ask = { request: Request ->
                    asked += request
                    CompletableDeferred<BridgeResult<Screen>>().also { waiting += it }.await()
                },
                draft = { screen: Screen -> screen.draft },
                with = { screen, draft -> screen.copy(draft = draft) },
                done = { it.done },
                show = { Request("show", it) },
                about = about,
                pending = { it.draft != it.stored },
            ),
            opening = Request("open", ""),
            answered = Screen(""),
            show = { state, waiting: List<Tap> ->
                shown = state
                taps = waiting
                whenShown()
            },
            tapped = { it.on },
            finished = { finished = true },
        ).also { it.open() }

    private fun TestScope.answers(answer: BridgeResult<Screen>) {
        waiting.removeFirst().complete(answer)
        runCurrent()
    }

    /** Swift takes the draft as it was sent. */
    private fun TestScope.takes() = answers(BridgeResult.Ok(Screen(asked.last().draft)))

    private fun TestScope.fails() = answers(BridgeResult.Failed(BridgeProblem.Storage))

    /** Try again, on the one thing that's said. */
    private fun TestScope.triesAgain() {
        place.said.values
            .single()
            .again()
        runCurrent()
    }

    /** The person dismisses the one thing that's said. It's off the screen, whatever it comes to. */
    private fun letsGo() {
        val (about, problem) = place.said.entries.single()
        place.said -= about
        problem.letGo()
    }

    private fun SheetEditor<Request, String, Screen, Tap>.type(text: String) =
        change({ text }, replaces = "typing") { Request("type", it) }

    private fun SheetEditor<Request, String, Screen, Tap>.add(text: String) =
        change({ it + text }) { Request("add", it) }

    /** Only Swift knows what it comes to: the draft doesn't show it. */
    private fun SheetEditor<Request, String, Screen, Tap>.press(key: String) =
        change({ it }) { Request("key $key", it) }

    private fun SheetEditor<Request, String, Screen, Tap>.save() =
        finish { draft, again -> Request("save", draft, again) }

    /** What Swift has stored of the page's. */
    private var stored = ""

    /** Swift takes the change to the page, and saves nothing yet. */
    private fun TestScope.takesThePages() = answers(BridgeResult.Ok(Screen(asked.last().draft, stored = stored)))

    /** Swift saves the page as it was sent. */
    private fun TestScope.savesThePage() {
        stored = asked.last().draft
        answers(BridgeResult.Ok(Screen(stored, done = true, stored = stored)))
    }

    /** As the app is left with the page still open. */
    private fun TestScope.keeps(editor: SheetEditor<Request, String, Screen, Tap>) {
        editor.keep { Request("save", it) }
        runCurrent()
    }

    private fun TestScope.leaves(editor: SheetEditor<Request, String, Screen, Tap>) {
        keeps(editor)
        editor.close()
    }

    /** What's waiting for an answer, or was answered last. */
    private val last get() = asked.last().let { it.what to it.draft }

    @Test
    fun onlyTheNewestOfARunOfTypingWaits() =
        runTest {
            val editor = editor()
            for (text in listOf("1", "12", "120", "1205")) {
                editor.type(text)
                runCurrent()
                assertEquals(text, shown?.screen?.draft, "It's shown at once")
            }
            takes()
            assertEquals(listOf("1", "1205"), asked.map { it.draft }, "The first was out")
            takes()
            assertFalse(checkNotNull(shown).waiting)
        }

    /** What's out is answered, and what Swift says of it is shown under what was typed since. */
    @Test
    fun typingLeavesTheOneThatsOut() =
        runTest {
            val editor = editor()
            editor.type("1")
            runCurrent()
            editor.type("12")
            answers(BridgeResult.Ok(Screen("1", says = "too little")))
            assertEquals(Screen("12", says = "too little"), shown?.screen)
            assertEquals(listOf("1", "12"), asked.map { it.draft })
        }

    @Test
    fun typingOnEitherSideOfAnotherChangeStaysThree() =
        runTest {
            val editor = editor()
            editor.add("0")
            runCurrent()
            editor.type("1")
            editor.add("+")
            editor.type("2")
            repeat(4) { takes() }
            assertEquals(listOf("0", "1", "1+", "2"), asked.map { it.draft })
        }

    /** None of them says what the last did, so none is dropped: 5 and 5 are 55. */
    @Test
    fun changesOfNoKindAllGo() =
        runTest {
            val editor = editor()
            repeat(3) { editor.add("5") }
            runCurrent()
            repeat(3) { takes() }
            assertEquals("555", asked.last().draft)
        }

    /** What was typed since takes the place of what couldn't be sent, and nothing old goes before it. */
    @Test
    fun typingThatFailedGivesWayToWhatsTypedNext() =
        runTest {
            val editor = editor()
            editor.type("1")
            runCurrent()
            fails()
            assertTrue(checkNotNull(shown).problem != null)
            editor.type("12")
            runCurrent()
            takes()
            assertEquals(listOf("1", "12"), asked.map { it.draft })
            assertEquals(null, shown?.problem)
            assertTrue(place.said.isEmpty())
        }

    @Test
    fun theLastTapOnTheSameThingCounts() =
        runTest {
            val editor = editor()

            fun tap(
                on: String,
                out: Boolean,
            ) = editor.tap(Tap(on, out)) { Request("$on $out", it) }
            tap("squat", true)
            runCurrent()
            // The second of a double one, with another thing's between.
            tap("row", true)
            tap("squat", true)
            // Taken back.
            tap("squat", false)
            assertEquals(listOf(Tap("squat", true), Tap("row", true), Tap("squat", false)), taps)
            // And made after all: it's the same as the first, and not as the last.
            tap("squat", true)
            repeat(4) { takes() }
            assertEquals(listOf("squat true", "row true", "squat false", "squat true"), asked.map { it.what })
            assertEquals(emptyList(), taps)
        }

    /** The change isn't what failed. Left in line it would be in the next save with the sheet never having shown what came of it. */
    @Test
    fun whatsChangedBehindASaveThatFailsGoesOn() =
        runTest {
            val editor = editor()
            editor.add("a")
            runCurrent()
            takes()
            editor.save()
            runCurrent()
            editor.add("b")
            fails()
            assertEquals(Request("add", "ab"), asked.last())
            takes()
            assertFalse(checkNotNull(shown).waiting)
            assertTrue(checkNotNull(shown?.problem).write, "It's still not saved")
            assertEquals(3, asked.size)
        }

    /** What only Swift could have made of them never comes. What the sheet has shown since they were made is still there. */
    @Test
    fun whatsLetGoOfIsntSentUnderTheNextChange() =
        runTest {
            val editor = editor()
            editor.press("7")
            runCurrent()
            editor.add("a")
            editor.press("8")
            fails()
            assertTrue(checkNotNull(shown).stuck)
            editor.letGoOfWaiting()
            assertFalse(checkNotNull(shown).stuck)
            assertFalse(checkNotNull(shown).waiting)
            assertEquals("a", shown?.screen?.draft)
            editor.press("9")
            runCurrent()
            assertEquals(listOf(Request("key 7", ""), Request("key 9", "a")), asked)
        }

    /** Waiting is one thing, and waiting for the person another. */
    @Test
    fun whatFailedIsStuckUntilItsOnItsWayAgain() =
        runTest {
            val editor = editor()

            fun assertStuck(isStuck: Boolean) {
                assertTrue(checkNotNull(shown).waiting)
                assertEquals(isStuck, shown?.stuck)
            }
            editor.press("7")
            assertStuck(false)
            runCurrent()
            fails()
            assertStuck(true)
            editor.sendAgain()
            assertStuck(false)
            runCurrent()
            fails()
            assertStuck(true)
            editor.press("8")
            assertStuck(false)
            runCurrent()
            takes()
            takes()
            assertFalse(checkNotNull(shown).waiting)
            assertEquals(listOf("key 7", "key 7", "key 7", "key 8"), asked.map { it.what })
        }

    /** The key failed, and what's said is that it isn't saved. */
    @Test
    fun aChangeWithASaveBehindItIsStuckToo() =
        runTest {
            val editor = editor()
            editor.press("7")
            editor.save()
            runCurrent()
            fails()
            assertTrue(checkNotNull(shown?.problem).write)
            assertTrue(checkNotNull(shown).stuck)
        }

    /** A day turned while a save was out: that's no change of anyone's to bring it back later. */
    @Test
    fun whatHasMovedBehindASaveThatFailsIsAskedFor() =
        runTest {
            val editor = editor()
            editor.save()
            runCurrent()
            editor.ask()
            fails()
            assertEquals(listOf("save", "show"), asked.map { it.what })
            answers(BridgeResult.Ok(Screen("", says = "toward Tuesday")))
            assertEquals("toward Tuesday", shown?.screen?.says)
            assertTrue(checkNotNull(shown?.problem).write, "It's still not saved")
            assertFalse(checkNotNull(shown).waiting)
        }

    @Test
    fun onlyAnAskThatKeepsIsStuck() =
        runTest {
            for (keeps in listOf(false, true)) {
                asked.clear()
                val editor = editor()
                editor.ask(keeps)
                runCurrent()
                fails()
                assertEquals(keeps, shown?.stuck)
                editor.sendAgain()
                runCurrent()
                assertEquals(if (keeps) 2 else 1, asked.size)
                if (keeps) takes()
                editor.close()
            }
        }

    /** It's shown when it's answered, as what's behind it is. */
    @Test
    fun whatsOnItsWayIsntLetGoOf() =
        runTest {
            val editor = editor()
            editor.add("a")
            runCurrent()
            editor.add("b")
            editor.letGoOfWaiting()
            takes()
            takes()
            assertEquals("ab", shown?.screen?.draft)
        }

    /** What Swift is being asked about has gone, so the changes behind it have nothing to be made to, and nor has the save. */
    @Test
    fun whatsBehindOneThatsGoneIsLetGo() =
        runTest {
            val editor = editor()
            editor.add("a")
            runCurrent()
            editor.add("b")
            editor.save()
            assertTrue(checkNotNull(shown).saving)
            assertTrue(editor.letGoOfTheRest())
            assertFalse(checkNotNull(shown).saving)
            assertFalse(editor.letGoOfTheRest())
            takes()
            assertEquals(Request("show", "a"), asked.last(), "What has moved meanwhile was theirs to bring back")
            takes()
            assertFalse(checkNotNull(shown).waiting)
            assertEquals("a", shown?.screen?.draft)
            editor.save()
            runCurrent()
            assertEquals(Request("save", "a"), asked.last())
        }

    /** On the sheet it's of what is there by then: a new one, which mustn't be taken for the last one's answer. */
    @Test
    fun aSaveTriedAgainOnTheSheetIsANewOne() =
        runTest {
            val editor = editor()
            editor.type("1")
            editor.save()
            runCurrent()
            takes()
            fails()
            editor.type("2")
            runCurrent()
            takes()
            place.said.values
                .single()
                .again()
            runCurrent()
            assertEquals(Request("save", "2", again = false), asked.last())
            answers(BridgeResult.Ok(Screen("2", done = true)))
            assertTrue(finished)
            assertTrue(place.said.isEmpty())
        }

    /** Its answer may be all that was lost. */
    @Test
    fun aSaveTriedAgainOnceTheSheetHasGoneIsTheSameOne() =
        runTest {
            val editor = editor()
            editor.type("1")
            editor.save()
            runCurrent()
            takes()
            fails()
            editor.close()
            repeat(2) {
                place.said.values
                    .single()
                    .again()
                runCurrent()
                assertEquals(Request("save", "1", again = true), asked.last())
                if (it == 0) fails()
            }
            answers(BridgeResult.Ok(Screen("1", done = true)))
            assertTrue(place.said.isEmpty())
        }

    /** It never went: the change before it failed. */
    @Test
    fun aSaveThatWasNeverSentIsntTheSameAgain() =
        runTest {
            val editor = editor()
            editor.type("1")
            editor.save()
            runCurrent()
            fails()
            editor.close()
            place.said.values
                .single()
                .again()
            runCurrent()
            takes()
            assertEquals(Request("save", "1", again = false), asked.last())
        }

    /** Swift had something to say of it and saved nothing, so what goes next can't be taken for one that was saved. */
    @Test
    fun aSaveThatWasAnsweredIsntTheSameAgain() =
        runTest {
            val editor = editor()
            editor.save()
            runCurrent()
            editor.close()
            answers(BridgeResult.Ok(Screen("", says = "are you sure?")))
            triesAgain()
            assertEquals(Request("save", "", again = false), asked.last())
            // This one's answer is lost.
            fails()
            triesAgain()
            assertEquals(Request("save", "", again = true), asked.last())
        }

    /** The older failure is over when the newer is said, and an app's model may let go of it then. The save is still to be made. */
    @Test
    fun aSaveThatFailsTwiceCanBeTriedAgain() {
        for (closes in listOf(false, true)) {
            runTest {
                place.letsGo = true
                asked.clear()
                finished = false
                val editor = editor()
                editor.save()
                runCurrent()
                fails()
                if (closes) editor.close()
                triesAgain()
                fails()
                val problem = place.said.values.single()
                if (!closes) assertEquals(problem, shown?.problem, "The sheet still says it")
                triesAgain()
                assertEquals(3, asked.size, "Try again asked Swift again")
                answers(BridgeResult.Ok(Screen("", done = true)))
                assertEquals(!closes, finished)
                assertTrue(place.said.isEmpty())
            }
        }
    }

    /** Saved again as something else, the older failure is another's. Its end leaves this one's Try again alone, with the sheet gone too. */
    @Test
    fun aSaveThatFailsAsSomethingElseCanBeTriedAgain() =
        runTest {
            place.letsGo = true
            val editor = editor(about = { it })
            editor.type("1")
            editor.save()
            runCurrent()
            takes()
            fails()
            assertEquals(setOf<Any>("1"), place.said.keys)
            editor.type("2")
            editor.save()
            runCurrent()
            editor.close()
            takes()
            fails()
            assertEquals(setOf<Any>("2"), place.said.keys)
            triesAgain()
            assertEquals(Request("save", "2", again = true), asked.last())
            answers(BridgeResult.Ok(Screen("2", done = true)))
            assertTrue(place.said.isEmpty())
        }

    /** Swift held the second save back. The first was of what the draft was before, and mustn't be what Try again saves on the page. */
    @Test
    fun aSaveThatFailedIsOverOnceTheNextIsAnswered() =
        runTest {
            val editor = editor()
            editor.type("3")
            editor.save()
            runCurrent()
            takes()
            fails()
            editor.type("5")
            editor.save()
            runCurrent()
            takes()
            answers(BridgeResult.Ok(Screen("5", says = "a number was refused")))
            assertEquals(Screen("5", says = "a number was refused"), shown?.screen)
            assertEquals(null, shown?.problem)
            editor.close()
            assertTrue(place.said.isEmpty())
        }

    @Test
    fun aSaveTriedAgainAndHeldBackIsntSaidToHaveFailed() =
        runTest {
            val editor = editor()
            editor.save()
            runCurrent()
            fails()
            triesAgain()
            answers(BridgeResult.Ok(Screen("", says = "a number was refused")))
            assertEquals(null, shown?.problem)
            editor.close()
            assertTrue(place.said.isEmpty())
        }

    @Test
    fun aReadThatFailsTwiceIsStillSaid() =
        runTest {
            place.letsGo = true
            val editor = editor()
            editor.type("1")
            runCurrent()
            fails()
            triesAgain()
            fails()
            assertEquals(place.said.values.single(), checkNotNull(shown).problem)
            triesAgain()
            takes()
            assertEquals(null, shown?.problem)
            assertTrue(place.said.isEmpty())
        }

    /** The person's own Dismiss is of the one that's said. */
    @Test
    fun aSaveLetGoOfIsntMadeLater() =
        runTest {
            val editor = editor()
            editor.save()
            runCurrent()
            fails()
            editor.close()
            place.said.values
                .single()
                .letGo()
            triesAgain()
            assertEquals(1, asked.size)
        }

    /** Its failure is still said while it's on its way again, and dismissing that is letting go of it. */
    @Test
    fun aSaveLetGoOfAsItsTriedAgainIsOver() =
        runTest {
            val editor = editor()
            editor.type("a")
            editor.save()
            runCurrent()
            editor.close()
            fails()
            triesAgain()
            letsGo()
            takes()
            assertEquals(listOf("type", "type"), asked.map { it.what })
            assertTrue(place.said.isEmpty())
        }

    /** Saved again with the first failure still said, and dismissed after that: the second save was never let go of. */
    @Test
    fun aSecondSaveGoesThoughTheFirstOneIsLetGoOf() =
        runTest {
            val editor = editor()
            editor.type("a")
            editor.save()
            runCurrent()
            takes()
            fails()
            editor.type("ab")
            editor.save()
            runCurrent()
            editor.close()
            letsGo()
            takes()
            assertEquals("save" to "ab", last)
            // Out already or not, what becomes of it is said.
            fails()
            assertEquals(1, place.said.size)
            triesAgain()
            assertEquals("save" to "ab", last)
        }

    /** A page that takes itself down for what an answer shows has nothing left to say it couldn't save. */
    @Test
    fun aSheetThatClosesOverAnAnswerDidntFail() =
        runTest {
            val editor = editor()
            editor.save()
            runCurrent()
            whenShown = { if (shown?.screen?.says == "gone") editor.close() }
            answers(BridgeResult.Ok(Screen("", says = "gone")))
            assertTrue(place.said.isEmpty())
        }

    // A page, saved as it's left.

    @Test
    fun aPageGoesOnAfterItsSave() =
        runTest {
            val editor = editor()
            editor.add("a")
            keeps(editor)
            takesThePages()
            assertEquals("save" to "a", last)
            // Back in the app before the save is answered.
            editor.add("b")
            savesThePage()
            assertEquals("ab", shown?.screen?.draft)
            assertEquals("add" to "ab", last, "It's made to the page as it was saved")
            takesThePages()
            assertFalse(finished)
            leaves(editor)
            assertEquals("save" to "ab", last)
            savesThePage()
            assertEquals("ab", stored)
            assertTrue(waiting.isEmpty() && place.said.isEmpty())
        }

    @Test
    fun aPageWithNothingToSaveSavesNothing() =
        runTest {
            val editor = editor()
            keeps(editor)
            assertEquals(emptyList(), asked)
            editor.add("a")
            runCurrent()
            takesThePages()
            keeps(editor)
            savesThePage()
            leaves(editor)
            assertEquals(listOf("add", "save"), asked.map { it.what })
            assertFalse(editor.reopen(), "There's nothing of it left to go on from")
        }

    /** The one that's out says nothing of what was changed since, and one asked for twice is one. */
    @Test
    fun whatsChangedWhileAPageIsSavedIsSavedToo() =
        runTest {
            val editor = editor()
            editor.add("a")
            runCurrent()
            takesThePages()
            keeps(editor)
            keeps(editor)
            editor.add("b")
            leaves(editor)
            savesThePage()
            takesThePages()
            assertEquals("save" to "ab", last)
            savesThePage()
            assertEquals(listOf("add", "save", "add", "save"), asked.map { it.what })
            assertEquals("ab", stored)
        }

    /** A new one would start from what's stored, and its save would leave what failed behind. */
    @Test
    fun aPageOpenedAgainGoesOnFromTheSaveThatFailed() =
        runTest {
            val editor = editor()
            editor.add("a")
            runCurrent()
            takesThePages()
            leaves(editor)
            fails()
            assertEquals(1, place.said.size)
            assertTrue(editor.reopen())
            runCurrent()
            assertEquals("a", shown?.screen?.draft)
            assertEquals("show" to "a", last, "What's stored can have moved since")
            takesThePages()
            assertEquals(1, place.said.size, "It's still to be saved")
            editor.add("b")
            runCurrent()
            takesThePages()
            leaves(editor)
            assertEquals("save" to "ab", last)
            savesThePage()
            assertEquals("ab", stored)
            assertTrue(place.said.isEmpty())
            assertFalse(editor.reopen())
        }

    /** The change never reached Swift, so only the editor has it. */
    @Test
    fun aPageOpenedAgainHasTheChangeThatFailed() =
        runTest {
            val editor = editor()
            editor.add("a")
            runCurrent()
            leaves(editor)
            fails()
            shown = null
            assertTrue(editor.reopen())
            runCurrent()
            assertEquals("a", shown?.screen?.draft)
            assertEquals("add" to "a", last, "It goes again")
            takesThePages()
            leaves(editor)
            savesThePage()
            assertEquals("a", stored)
            assertTrue(place.said.isEmpty())
        }

    @Test
    fun aPageOpenedAgainWhileItsSavedStaysOpen() =
        runTest {
            val editor = editor()
            editor.add("a")
            runCurrent()
            takesThePages()
            leaves(editor)
            assertTrue(editor.reopen())
            savesThePage()
            assertEquals(false, shown?.saving)
            editor.add("b")
            runCurrent()
            takesThePages()
            assertEquals("ab", shown?.screen?.draft)
            leaves(editor)
            savesThePage()
            assertEquals("ab", stored)
        }

    /** The page is there with its change, so trying again saves all that's on it by then. */
    @Test
    fun aPagesSaveIsTriedAgainAsThePageIs() =
        runTest {
            val editor = editor()
            editor.add("a")
            runCurrent()
            takesThePages()
            leaves(editor)
            fails()
            editor.reopen()
            runCurrent()
            takesThePages()
            editor.add("b")
            runCurrent()
            takesThePages()
            triesAgain()
            assertEquals("save" to "ab", last)
            savesThePage()
            assertTrue(place.said.isEmpty())
            assertFalse(finished)
        }

    /** Tried again from elsewhere, with the page gone, and then opened before the answer. */
    @Test
    fun aPageOpenedWhileItsTriedAgainHasItsChangeOnce() =
        runTest {
            val editor = editor()
            editor.add("a")
            runCurrent()
            leaves(editor)
            fails()
            triesAgain()
            assertTrue(editor.reopen())
            assertEquals("a", shown?.screen?.draft)
            takesThePages()
            savesThePage()
            assertEquals("a", stored)
            assertEquals(null, shown?.problem)
        }

    /** Two saves with a change between them, and the first fails: it's one failure, of all of it. */
    @Test
    fun aPageKeptTwiceFailsOnce() =
        runTest {
            val editor = editor()
            editor.add("a")
            runCurrent()
            takesThePages()
            keeps(editor)
            editor.add("b")
            leaves(editor)
            fails()
            assertEquals(1, place.said.size)
            triesAgain()
            assertEquals("add" to "ab", last)
            takesThePages()
            assertEquals("save" to "ab", last)
            savesThePage()
            assertEquals("ab", stored)
            assertTrue(waiting.isEmpty() && place.said.isEmpty())
        }

    /** The day turned behind the first of two saves. It's the second that's told of, and what has moved is asked for all the same. */
    @Test
    fun whatHasMovedBehindAPageKeptTwiceIsAskedFor() =
        runTest {
            val editor = editor()
            editor.add("a")
            runCurrent()
            takesThePages()
            keeps(editor)
            editor.ask()
            editor.add("b")
            keeps(editor)
            fails()
            assertEquals("show" to "a", last)
            answers(BridgeResult.Ok(Screen("a", says = "toward Tuesday")))
            assertEquals("add" to "ab", last)
            takesThePages()
            assertEquals("ab", shown?.screen?.draft)
            assertEquals(1, place.said.size)
        }

    /** The same with the page still open: what has moved and what was changed go on, and neither save does by itself. */
    @Test
    fun aPageKeptTwiceAndStillOpenGoesOn() =
        runTest {
            val editor = editor()
            editor.add("a")
            runCurrent()
            takesThePages()
            keeps(editor)
            editor.ask()
            editor.add("b")
            keeps(editor)
            fails()
            assertEquals("show" to "a", last)
            takesThePages()
            assertEquals("add" to "ab", last)
            takesThePages()
            assertTrue(waiting.isEmpty() && !checkNotNull(shown).saving && !checkNotNull(shown).stuck)
            triesAgain()
            assertEquals("save" to "ab", last)
            savesThePage()
            assertEquals("ab", stored)
            assertTrue(place.said.isEmpty())
        }

    /** Nothing is unsaved any more, so nothing is said to be. */
    @Test
    fun aChangeTakenBackEndsTheSaveThatFailed() =
        runTest {
            val editor = editor()
            editor.type("a")
            runCurrent()
            takesThePages()
            keeps(editor)
            fails()
            editor.type("")
            runCurrent()
            takesThePages()
            leaves(editor)
            assertEquals(listOf("type", "save", "type"), asked.map { it.what })
            assertTrue(place.said.isEmpty())
        }

    /** What was changed since goes with the page, as a sheet's does: the save that failed didn't have it. */
    @Test
    fun aPageClosedWithoutASaveHasWhatTheFailedOneHad() =
        runTest {
            val editor = editor()
            editor.add("a")
            keeps(editor)
            fails()
            editor.add("b")
            runCurrent()
            takesThePages()
            takesThePages()
            assertEquals("ab", shown?.screen?.draft)
            editor.close()
            assertTrue(editor.reopen())
            assertEquals("a", shown?.screen?.draft)
        }

    /** Left twice, and the first save failed in between: dismissing that says nothing of the second. */
    @Test
    fun aPagesNewerSaveGoesThoughTheOlderOneIsLetGoOf() {
        for (changeIsOut in listOf(true, false)) {
            asked.clear()
            place.said.clear()
            stored = ""
            runTest {
                val editor = editor()
                editor.add("a")
                runCurrent()
                takesThePages()
                leaves(editor)
                fails()
                editor.reopen()
                runCurrent()
                takesThePages()
                editor.add("b")
                runCurrent()
                if (!changeIsOut) takesThePages()
                leaves(editor)
                letsGo()
                if (changeIsOut) takesThePages()
                assertEquals("save" to "ab", last)
                fails()
                assertEquals(1, place.said.size, "It's said of the newer one too")
                triesAgain()
                savesThePage()
                assertEquals("ab", stored)
                assertTrue(place.said.isEmpty())
            }
        }
    }

    /** Swift was asked for the page as it stands, a new day say, and that's no change of the person's to save. */
    @Test
    fun aPageThatOnlyAskedSavesNothing() =
        runTest {
            val editor = editor()
            editor.ask()
            runCurrent()
            leaves(editor)
            fails()
            assertEquals(listOf("show"), asked.map { it.what })
            assertTrue(place.said.isEmpty())
        }

    /** Its save can still be on its way when what's stored moves, and what's asked for then would be answered to nobody. */
    @Test
    fun aPageThatsGoneIsntAskedFor() =
        runTest {
            val editor = editor()
            editor.add("a")
            runCurrent()
            takesThePages()
            leaves(editor)
            editor.ask()
            runCurrent()
            savesThePage()
            editor.ask()
            runCurrent()
            assertEquals(listOf("add", "save"), asked.map { it.what })
            assertTrue(waiting.isEmpty())
        }

    /** Dismissed with the page gone, it's let go. */
    @Test
    fun aPagesSaveLetGoOfIsOver() =
        runTest {
            val editor = editor()
            editor.add("a")
            runCurrent()
            takesThePages()
            leaves(editor)
            fails()
            letsGo()
            assertFalse(editor.reopen())
        }
}
