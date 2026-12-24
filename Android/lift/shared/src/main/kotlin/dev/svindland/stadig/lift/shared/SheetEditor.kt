package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/** What one of Today's sheets shows. */
data class SheetState<out Screen>(
    /** Swift's last answer, with the changes that are still on their way in its draft; null until it has opened. */
    val screen: Screen?,
    /** What failed last, until something gets through again. The sheet says it itself: the root's words are behind it. */
    val problem: AppProblem?,
    /** A save, an end or a delete is on its way: the sheet's buttons wait for it. */
    val saving: Boolean,
)

/** One of the sheets as [SheetEditor] needs it: how to ask Swift, and where the answer has its draft and its `done`. */
internal class SheetCalls<Request, Draft, Screen>(
    val ask: suspend (Request) -> BridgeResult<Screen>,
    val draft: (Screen) -> Draft,
    val with: (Screen, Draft) -> Screen,
    val done: (Screen) -> AppStatus?,
    /** Asks for the sheet as the draft stands. */
    val show: (Draft) -> Request,
    /** What a save is of. One that failed is out of date once another sheet has saved, ended or deleted the same. */
    val about: (Draft) -> Any,
)

/**
 * One open sheet, and the changes on their way to Swift from it.
 *
 * Swift answers a draft as its rules leave it, and may have put something there itself: a number it read, a hold it started. A draft
 * older than its last answer would take that away again. So a change is kept as what it does to a draft. One request is out at a time;
 * when its answer comes, the next change is made to the draft in it, and that is sent. The sheet shows the last answer with the
 * waiting changes made to it, so it never waits for Swift to show what was tapped.
 *
 * A save, an end or a delete waits its turn behind every change made before it, and nothing goes after one that worked.
 */
internal class SheetEditor<Request, Draft, Screen>(
    private val scope: CoroutineScope,
    private val problems: OwnProblems,
    private val calls: SheetCalls<Request, Draft, Screen>,
    private val opening: Request,
    /** The last answer, or the screen a recreated process had. */
    private var answered: Screen?,
    /** What to show, each time it changes, while the sheet is open. */
    private val show: (SheetState<Screen>) -> Unit,
    /** It was saved, ended or deleted while it was open: the sheet closes. */
    private val finished: () -> Unit,
) {
    private class Step<Request, Draft>(
        val change: (Draft) -> Draft,
        val finishes: Boolean,
        /** Sent again when it failed. */
        val keeps: Boolean,
        val request: (Draft) -> Request,
    )

    /** What is still to be answered, oldest first. The first is the one that's out, while one is. */
    private val steps = ArrayDeque<Step<Request, Draft>>()
    private var sending = false
    private var problem: AppProblem? = null

    /** What [problem] was said about. */
    private var saidAbout: Any = this

    /** The sheet has gone from the screen. */
    private var closed = false

    /** Nothing more is sent: it's done, or was closed with nothing asked for. */
    private var over = false

    /** Shows what there is, and asks for the sheet if there's nothing. */
    fun open() {
        publish()
        if (answered == null) run()
    }

    /**
     * A change to the draft, and the request that takes it. [change] is made more than once, to the draft shown and to the one
     * that's sent, so it does nothing else. One that's only right at the moment it's made ([keeps] is false) is let go when it fails,
     * for the person to make again.
     */
    fun change(
        change: (Draft) -> Draft,
        keeps: Boolean = true,
        request: (Draft) -> Request,
    ) = add(Step(change, finishes = false, keeps, request))

    /** A save, an end or a delete. A second while one is on its way is the same tap twice, and is ignored. */
    fun finish(request: (Draft) -> Request) = add(Step({ it }, finishes = true, keeps = true, request))

    /** The sheet was closed. What was changed goes with it, unless a save, an end or a delete was asked for: that still goes. */
    fun close() {
        closed = true
        if (steps.any { it.finishes }) return
        over = true
        steps.clear()
        settle()
    }

    private fun add(step: Step<Request, Draft>) {
        if (over || answered == null) return
        if (step.finishes && steps.any { it.finishes }) return
        steps += step
        publish()
        run()
    }

    private fun run() {
        if (sending || over) return
        sending = true
        scope.launch {
            try {
                sendAll()
            } finally {
                sending = false
            }
        }
    }

    private suspend fun sendAll() {
        if (answered == null) {
            when (val answer = calls.ask(opening)) {
                is BridgeResult.Ok -> took(answer.value)
                is BridgeResult.Failed -> return failed(answer.problem)
            }
        }
        while (!over) {
            val before = answered ?: return
            val step = steps.firstOrNull() ?: return
            val answer = calls.ask(step.request(step.change(calls.draft(before))))
            // Closed while it was out, with nothing asked for: nobody is waiting for the answer.
            if (over) return
            when (answer) {
                is BridgeResult.Failed -> {
                    return failed(answer.problem)
                }

                is BridgeResult.Ok -> {
                    steps.removeFirst()
                    took(answer.value)
                    // Swift had something to say before it saves, and the sheet that would show it has gone.
                    if (step.finishes && closed && !over) return wasntSaved(step, BridgeProblem.InvalidInput)
                }
            }
        }
    }

    private fun took(answer: Screen) {
        if (over) return
        answered = answer
        val done = calls.done(answer) != null
        // A sheet that has gone has only its save left to speak of, and that isn't in until it's done.
        if (done || !closed) settle()
        if (!done) return publish()
        over = true
        // What an older sheet left unsaved of the same is out of date.
        problems.settle(calls.about(calls.draft(answer)))
        steps.clear()
        if (!closed) finished()
    }

    /**
     * What failed is still first in line and goes again. With a save behind it, it's the save the person is told of. A change
     * Swift has no meaning for is let go: it would fail the next time too, with everything behind it. So is one that would be wrong
     * by the next time ([Step.keeps]).
     */
    private fun failed(what: BridgeProblem) {
        if (over) return
        val first = steps.firstOrNull()
        val finish = steps.firstOrNull { it.finishes }
        val goesAgain = what != BridgeProblem.InvalidInput && first?.keeps == true
        if (first !== finish && !goesAgain) steps.removeFirst()
        if (finish == null) return say(AppProblem(what, write = false, again = ::askAgain))
        steps.remove(finish)
        wasntSaved(finish, what)
    }

    /** What failed goes again. When it was let go there may be nothing to send: the sheet is asked for as it stands, for the words to go. */
    private fun askAgain() {
        if (over) return
        if (answered != null && steps.isEmpty()) steps += Step({ it }, finishes = false, keeps = false, calls.show)
        run()
    }

    /** [finish] is let go, so a change made from here on doesn't save by itself. Try again puts it behind those. */
    private fun wasntSaved(
        finish: Step<Request, Draft>,
        what: BridgeProblem,
    ) = say(AppProblem(what, write = true) { add(finish) })

    /** Says [what] in place of the last failure. A read's is this sheet's own, so it never takes the place of what an older one left unsaved. */
    private fun say(what: AppProblem) {
        settle()
        problem = what
        saidAbout = answered?.takeIf { what.write }?.let { calls.about(calls.draft(it)) } ?: this
        publish()
        problems.say(saidAbout, what)
    }

    /** Something got through, or nobody is asking any more: what was said of the last failure is over. */
    private fun settle() {
        if (problem == null) return
        problem = null
        problems.settle(saidAbout)
    }

    private fun publish() {
        if (closed) return
        val shown =
            answered?.let { screen ->
                calls.with(screen, steps.fold(calls.draft(screen)) { it, step -> step.change(it) })
            }
        show(SheetState(shown, problem, saving = steps.any { it.finishes }))
    }
}
