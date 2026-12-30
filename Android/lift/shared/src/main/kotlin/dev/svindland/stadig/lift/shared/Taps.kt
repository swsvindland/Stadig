package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.AppProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/** How it's going with a [Tap]. */
sealed interface TapState {
    /** On its way, and again each time it's tried again. One that a newer tap about the same took the place of goes as that one does. */
    data object Out : TapState

    data object Saved : TapState

    /** Not saved. The app's root says [problem] too, wherever the person is by now. */
    data class Failed(
        val problem: AppProblem,
    ) : TapState
}

/** A tap that saves at once ([LiftAppModel.tap], [LiftAppModel.set]). */
class Tap<Answer : Any> internal constructor(
    internal val answer: Answer,
) {
    internal val mutableState = MutableStateFlow<TapState>(TapState.Out)

    /** For whoever shows more than the root does: most pages need none of it. */
    val state: StateFlow<TapState> = mutableState.asStateFlow()

    /** The person let go of it after it failed: if it's out again already and fails, that isn't said. */
    internal var dismissed = false

    /** The one about the same that this one took the place of, until it's over: another page may be waiting to hear of that. */
    private var before: Tap<Answer>? = null

    /** [before] is as good as gone: what stays is what this one says, so how this one goes is the answer to both. */
    internal fun takesThePlaceOf(before: Tap<Answer>) {
        // It may have taken the place of one itself.
        generateSequence(this) { it.before }.last().before = before
    }

    internal fun isOver(state: TapState) {
        val all = generateSequence(this) { it.before }.toList()
        for (tap in all) {
            tap.before = null
            tap.mutableState.value = state
        }
    }
}

/**
 * The taps that save at once, on one of Plan's pages, an exercise's or Settings, each saying what should be true from then on.
 *
 * One is out at a time for each thing they're about ([about]). The same one again before its answer is a double tap, and goes once; another
 * goes after it, so the last one tapped is what stays. Things that Swift holds to a limit between them are in one line ([line]), and go in
 * the order they were tapped: an area picked in the place of another would be refused if it got there first. One that failed is said until
 * one about the same works or the person dismisses it. They're the app model's and not a page's: Back is quicker than Swift, and what
 * wasn't saved still has to be said, and tried again, when the page it was tapped on has gone.
 */
internal class Taps<Answer : Any>(
    private val scope: CoroutineScope,
    private val model: LiftAppModel,
    /** What an answer is about, which is all of it but what it says of that: the page it was tapped on doesn't matter. */
    private val about: (Answer) -> Answer,
    private val ask: suspend (Answer) -> BridgeResult<AppStatus>,
    /** What an answer waits its turn in, with others: each thing has its own unless this says otherwise. */
    private val line: (Answer) -> Any = about,
) {
    /** What's on its way in each line: the first is out, and the rest go after it. */
    private val lines = mutableMapOf<Any, ArrayDeque<Tap<Answer>>>()

    fun send(answer: Answer): Tap<Answer> = Tap(answer).also(::send)

    private fun send(tap: Tap<Answer>) {
        val line = line(tap.answer)
        val waiting = lines[line]
        if (waiting == null) {
            lines[line] = ArrayDeque(listOf(tap))
            scope.launch { sendAll(line) }
            return
        }
        // The one before it, if that's about the same and hasn't gone yet, needn't go any more.
        if (waiting.size > 1 && about(waiting.last().answer) == about(tap.answer)) {
            tap.takesThePlaceOf(waiting.removeLast())
        }
        waiting += tap
    }

    private suspend fun sendAll(line: Any) {
        val waiting = lines.getValue(line)
        while (waiting.isNotEmpty()) {
            val answer = waiting.first().answer
            val result = ask(answer)
            val sent = waiting.removeFirst()
            // Another about the same meanwhile says how it went: at once if it's the same one again, and otherwise once it has gone itself.
            val next = waiting.firstOrNull()?.takeIf { about(it.answer) == about(answer) }
            next?.takesThePlaceOf(sent)
            when {
                next == null -> settle(sent, result)
                next.answer == answer -> settle(waiting.removeFirst(), result)
            }
        }
        lines.remove(line)
    }

    private fun settle(
        tap: Tap<Answer>,
        result: BridgeResult<AppStatus>,
    ) {
        val about = about(tap.answer)
        when (result) {
            is BridgeResult.Ok -> {
                model.settle(about)
                tap.isOver(TapState.Saved)
            }

            is BridgeResult.Failed -> {
                val letGo = { tap.dismissed = true }
                val problem = AppProblem(result.problem, write = true, letGo = letGo) { sendAgain(tap) }
                tap.isOver(TapState.Failed(problem))
                if (!tap.dismissed) model.say(about, problem)
            }
        }
    }

    /** Try again. With a newer tap about the same on its way it would undo that. */
    private fun sendAgain(tap: Tap<Answer>) {
        if (lines[line(tap.answer)].orEmpty().any { about(it.answer) == about(tap.answer) }) return
        tap.dismissed = false
        tap.mutableState.value = TapState.Out
        send(tap)
    }
}
