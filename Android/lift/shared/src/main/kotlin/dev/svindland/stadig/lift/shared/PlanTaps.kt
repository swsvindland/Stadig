package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.AppProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/** A tap on Plan or an exercise's page with nothing said yet: each takes the fields it needs. */
internal val NO_PLAN_ANSWER =
    PlanAnswer(
        action = "",
        mesocycleID = null,
        dayID = null,
        slotID = null,
        exerciseID = null,
        periodID = null,
        on = null,
    )

/** How it's going with a [PlanTap]. */
sealed interface TapState {
    /** On its way, and again each time it's tried again. One that a newer tap about the same took the place of stays here. */
    data object Out : TapState

    data object Saved : TapState

    /** Not saved. The app's root says [problem] too, wherever the person is by now. */
    data class Failed(
        val problem: AppProblem,
    ) : TapState
}

/** A tap that saves at once ([LiftAppModel.tap]). */
class PlanTap internal constructor(
    internal val answer: PlanAnswer,
) {
    internal val mutableState = MutableStateFlow<TapState>(TapState.Out)

    /** For whoever shows more than the root does: a page needs none of it. */
    val state: StateFlow<TapState> = mutableState.asStateFlow()

    /** The person let go of it after it failed: if it's out again already and fails, that isn't said. */
    internal var dismissed = false
}

/**
 * The taps that save at once on one of Plan's pages or an exercise's, each saying what should be true from then on.
 *
 * One is out at a time for each thing they're about. The same one again before its answer is a double tap, and goes once; another
 * goes after it, so the last one tapped is what stays. One that failed is said until one about the same works or the person dismisses
 * it. They're the app model's and not a page's: Back is quicker than Swift, and what wasn't saved still has to be said, and tried
 * again, when the page it was tapped on has gone.
 */
internal class PlanTaps(
    private val scope: CoroutineScope,
    private val model: LiftAppModel,
) {
    /** The newest tap about each thing, until it's answered. Another map from each [forget] on. */
    private var newest = mutableMapOf<PlanAnswer, PlanTap>()

    fun send(answer: PlanAnswer): PlanTap = PlanTap(answer).also(::send)

    private fun send(tap: PlanTap) {
        val about = tap.answer.about
        val taps = newest
        val before = taps.put(about, tap)
        if (before == null) scope.launch { sendNewest(about, taps) }
    }

    /** The records they were about have others in their place: what's out isn't said if it fails, and what waits for it isn't sent. */
    fun forget() {
        newest.clear()
        // A tap made from here on isn't answered by one from before.
        newest = mutableMapOf()
    }

    private suspend fun sendNewest(
        about: PlanAnswer,
        taps: MutableMap<PlanAnswer, PlanTap>,
    ) {
        while (true) {
            val answer = taps[about]?.answer ?: return
            val result = model.planAnswer(answer)
            // Another one meanwhile goes now, and says how it went.
            val tap = taps[about] ?: return
            if (tap.answer != answer) continue
            taps.remove(about)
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
    private fun sendAgain(tap: PlanTap) {
        if (tap.answer.about in newest) return
        tap.dismissed = false
        tap.mutableState.value = TapState.Out
        send(tap)
    }
}

/** What an answer is about, which is all of it but what it says of that: the page it was tapped on doesn't matter. */
private val PlanAnswer.about: PlanAnswer
    get() =
        when (action) {
            "prioritise" -> copy(on = null)
            "swap" -> copy(exerciseID = null)
            "allowBack" -> copy(action = "setAside")
            "allow" -> copy(action = "ruleOut")
            else -> this
        }
