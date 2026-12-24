package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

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

/**
 * The taps that save at once on one of Plan's pages or an exercise's, each saying what should be true from then on.
 *
 * One is out at a time for each thing they're about. The same one again before its answer is a double tap, and goes once; another
 * goes after it, so the last one tapped is what stays. One that failed is said until one about the same works, the person dismisses
 * it, or the page goes. One that's out when the page goes is saved all the same: Back is quicker than Swift, and the pages under it
 * show what it changed.
 */
internal class PlanTaps(
    private val scope: CoroutineScope,
    private val model: LiftAppModel,
    private val problems: OwnProblems,
) {
    private class Tap(
        val answer: PlanAnswer,
        /** Told each time it's sent, and each time it's answered: null once it's saved, or else what failed. */
        val sent: () -> Unit,
        val heard: (AppProblem?) -> Unit,
    ) {
        /** The person let go of it after it failed: if it's out again already and fails, that isn't said. */
        var dismissed = false
    }

    /** The newest tap about each thing, until it's answered. */
    private val newest = mutableMapOf<Any, Tap>()

    fun send(
        about: Any,
        answer: PlanAnswer,
        sent: () -> Unit = {},
        heard: (AppProblem?) -> Unit = {},
    ) = send(about, Tap(answer, sent, heard))

    private fun send(
        about: Any,
        tap: Tap,
    ) {
        val before = newest.put(about, tap)
        if (before == null) scope.launch { withContext(NonCancellable) { sendNewest(about) } }
    }

    private suspend fun sendNewest(about: Any) {
        while (true) {
            val tap = newest.getValue(about)
            tap.sent()
            val answer = model.planAnswer(tap.answer)
            // The same again meanwhile was a double tap. Anything else goes now, and says how it went.
            val last = newest.getValue(about)
            if (last.answer != tap.answer) continue
            newest.remove(about)
            return when (answer) {
                is BridgeResult.Ok -> {
                    problems.settle(about)
                    last.heard(null)
                }

                is BridgeResult.Failed -> {
                    failed(about, last, answer.problem)
                }
            }
        }
    }

    private fun failed(
        about: Any,
        tap: Tap,
        what: BridgeProblem,
    ) {
        // Its page has gone, and with it who could have tried it again.
        if (!scope.isActive) return
        val problem = AppProblem(what, write = true, letGo = { letGo(about) }) { sendAgain(about, tap) }
        tap.heard(problem)
        if (!tap.dismissed) problems.say(about, problem)
    }

    /** Try again. With a newer tap about the same on its way it would undo that. */
    private fun sendAgain(
        about: Any,
        tap: Tap,
    ) {
        if (about in newest) return
        tap.dismissed = false
        send(about, tap)
    }

    private fun letGo(about: Any) {
        newest[about]?.dismissed = true
    }
}
