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
    )

    private data class Tap(
        val on: String,
        val out: Boolean,
    )

    /** The app's problems, as its model keeps them. */
    private class Place : ProblemPlace {
        val said = linkedMapOf<Any, AppProblem>()

        override fun say(
            about: Any,
            problem: AppProblem,
        ) {
            said[about] = problem
        }

        override fun settle(
            about: Any,
            only: AppProblem?,
        ) {
            if (only == null || said[about] === only) said -= about
        }
    }

    private val place = Place()
    private val asked = mutableListOf<Request>()

    /** What Swift has to answer yet, oldest first. */
    private val waiting = ArrayDeque<CompletableDeferred<BridgeResult<Screen>>>()
    private var shown: SheetState<Screen>? = null
    private var taps = emptyList<Tap>()
    private var finished = false

    private fun TestScope.editor() =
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
                about = { "it" },
            ),
            opening = Request("open", ""),
            answered = Screen(""),
            show = { state, waiting: List<Tap> ->
                shown = state
                taps = waiting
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

    private fun SheetEditor<Request, String, Screen, Tap>.type(text: String) =
        change({ text }, replaces = "typing") { Request("type", it) }

    private fun SheetEditor<Request, String, Screen, Tap>.add(text: String) =
        change({ it + text }) { Request("add", it) }

    private fun SheetEditor<Request, String, Screen, Tap>.save() =
        finish { draft, again -> Request("save", draft, again) }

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
            repeat(3) { takes() }
            assertEquals(listOf("squat true", "row true", "squat false"), asked.map { it.what })
            assertEquals(emptyList(), taps)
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
}
