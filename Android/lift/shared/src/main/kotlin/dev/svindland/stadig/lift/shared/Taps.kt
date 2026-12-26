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
    /** On its way, and again each time it's tried again. One that a newer tap about the same took the place of stays here. */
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
}

/**
 * The taps that save at once, on one of Plan's pages, an exercise's or Settings, each saying what should be true from then on.
 *
 * One is out at a time for each thing they're about ([about]). The same one again before its answer is a double tap, and goes once;
 * another goes after it, so the last one tapped is what stays. One that failed is said until one about the same works or the person
 * dismisses it. They're the app model's and not a page's: Back is quicker than Swift, and what wasn't saved still has to be said, and
 * tried again, when the page it was tapped on has gone.
 */
internal class Taps<Answer : Any>(
    private val scope: CoroutineScope,
    private val model: LiftAppModel,
    /** What an answer is about, which is all of it but what it says of that: the page it was tapped on doesn't matter. */
    private val about: (Answer) -> Answer,
    private val ask: suspend (Answer) -> BridgeResult<AppStatus>,
) {
    /** The newest tap about each thing, until it's answered. */
    private val newest = mutableMapOf<Answer, Tap<Answer>>()

    fun send(answer: Answer): Tap<Answer> = Tap(answer).also(::send)

    private fun send(tap: Tap<Answer>) {
        val about = about(tap.answer)
        val before = newest.put(about, tap)
        if (before == null) scope.launch { sendNewest(about) }
    }

    private suspend fun sendNewest(about: Answer) {
        while (true) {
            val answer = newest.getValue(about).answer
            val result = ask(answer)
            // Another one meanwhile goes now, and says how it went.
            val tap = newest.getValue(about)
            if (tap.answer != answer) continue
            newest.remove(about)
            when (result) {
                is BridgeResult.Ok -> {
                    model.settle(about)
                    tap.mutableState.value = TapState.Saved
                }

                is BridgeResult.Failed -> {
                    val letGo = { tap.dismissed = true }
                    val problem = AppProblem(result.problem, write = true, letGo = letGo) { sendAgain(tap) }
                    tap.mutableState.value = TapState.Failed(problem)
                    if (!tap.dismissed) model.say(about, problem)
                }
            }
            return
        }
    }

    /** Try again. With a newer tap about the same on its way it would undo that. */
    private fun sendAgain(tap: Tap<Answer>) {
        if (about(tap.answer) in newest) return
        tap.dismissed = false
        tap.mutableState.value = TapState.Out
        send(tap)
    }
}
