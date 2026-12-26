package dev.svindland.stadig.swift

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/** What a sheet that's edited shows. */
data class SheetState<out Screen>(
    /** Swift's last answer, with the changes that are still on their way in its draft; null until it has opened. */
    val screen: Screen?,
    /**
     * What failed, the newest first: a read until something gets through again, and then a save until one works. The sheet says it
     * itself: the root's words are behind it.
     */
    val problem: AppProblem?,
    /** A save, an end or a delete is on its way: the sheet's buttons wait for it. */
    val saving: Boolean,
    /** It's saved, ended or deleted: the sheet goes down, and is closed once it has. */
    val done: Boolean = false,
    /** A change is on its way to Swift, or failed and is still to go: [screen] doesn't have what Swift makes of it yet. */
    val waiting: Boolean = false,
    /** That failed, and nothing sends it until the person tries it again, changes something more or lets go of it. */
    val stuck: Boolean = false,
    /**
     * What the person asked to save couldn't be any more, so nothing was, and [screen] has what took its place. The sheet says so, and
     * a second tap there is of the button that was under it before. It's over once they ask for this one. If that can't be saved either
     * it's another again, and a screen that was slow to draw may not see it go between: an id in [screen] has to tell the two apart.
     */
    val another: Boolean = false,
    /** Which opening of its sheet it is, where that can be opened again while the one before is on its way down. */
    val opening: Int = 0,
)

/** One of the sheets as [SheetEditor] needs it: how to ask Swift, and where the answer has its draft and its `done`. */
class SheetCalls<Request, Draft, Screen>(
    internal val ask: suspend (Request) -> BridgeResult<Screen>,
    internal val draft: (Screen) -> Draft,
    internal val with: (Screen, Draft) -> Screen,
    /** Whether it's saved, ended or deleted. */
    internal val done: (Screen) -> Boolean,
    /** Asks for the sheet as the draft stands. */
    val show: (Draft) -> Request,
    /**
     * What a save is of. One that failed is out of date once another sheet has saved, ended or deleted the same. Two pages that edit
     * the same thing are each of their own part of it: a save of one says nothing of what the other hasn't saved.
     */
    internal val about: (Draft) -> Any,
    /**
     * Whether there's something in a page that isn't saved ([SheetEditor.keep]). Told from its draft beside what that started from, and
     * not from what Swift last said of it: a page made again before a change was answered shows the change, and Swift had none to speak of.
     */
    internal val pending: (Screen) -> Boolean = { false },
)

/**
 * One open sheet, and the changes on their way to Swift from it.
 *
 * Swift answers a draft as its rules leave it, and may have put something there itself: a number it read, a hold it started. A draft
 * older than its last answer would take that away again. So a change is kept as what it does to a draft. One request is out at a time;
 * when its answer comes, the next change is made to the draft in it, and that is sent. The sheet shows the last answer with the
 * waiting changes made to it, so it never waits for Swift to show what was tapped.
 *
 * A save, an end or a delete waits its turn behind every change made before it, and nothing goes after one that worked. One that failed
 * is said until one of the same works or the person dismisses it, whatever becomes of the sheet: closing it saves nothing.
 *
 * A [Tap] is a change only Swift can make ([tap]), in a sheet that has any.
 *
 * A page that's saved as it's left, with no Save of its own, is edited in the same way and saved by [keep], which it goes on after. It can
 * be opened again before that save is through, or once it has failed, and then goes on from what still waits ([reopen]).
 */
class SheetEditor<Request, Draft, Screen, Tap : Any>(
    private val scope: CoroutineScope,
    private val problems: OwnProblems,
    private val calls: SheetCalls<Request, Draft, Screen>,
    private val opening: Request,
    /** The last answer, or the screen a recreated process had. */
    private var answered: Screen?,
    /** What to show, each time it changes, while the sheet is open, and the [tap]s that [SheetState.screen] doesn't have yet. */
    private val show: (SheetState<Screen>, taps: List<Tap>) -> Unit,
    /** What a [tap] is on. The last on the same is the one that counts. */
    private val tapped: (Tap) -> Any = { it },
    /** It was saved, ended or deleted while it was open. Nothing is shown or sent after it. */
    private val finished: () -> Unit,
) {
    private class Step<Request, Draft, Tap>(
        val change: (Draft) -> Draft,
        /** It's a save, an end or a delete. */
        val finishes: Boolean,
        /** Sent again when it failed. */
        val keeps: Boolean,
        /** The [tap] it is, if it's one. */
        val tap: Tap? = null,
        /** What kind of change it is, where a newer one of the kind says all that it does. */
        val kind: Any? = null,
        /** A save that what's changed after it goes on from ([keep]). */
        val goesOn: Boolean = false,
        /** It changes nothing: what Swift says of the sheet has moved. */
        val asks: Boolean = false,
        /** Whether it's been sent already with no answer, and is again just as it was. */
        var again: Boolean = false,
        val request: (Draft, again: Boolean) -> Request,
    )

    /** A save, an end or a delete that failed. */
    private class Unsaved<Request, Draft, Screen, Tap>(
        val finish: Step<Request, Draft, Tap>,
        /** What the sheet had when it was asked for: the last answer, and the changes that were still to go. */
        val screen: Screen,
        val changes: List<Step<Request, Draft, Tap>>,
        val about: Any,
        val problem: AppProblem,
    )

    /** What is still to be answered, oldest first. The first is the one that's out, while one is. */
    private val steps = ArrayDeque<Step<Request, Draft, Tap>>()
    private var sending = false

    /** What's first in [steps] failed, and hasn't been sent again. */
    private var isStuck = false

    /** An answer that never came, to anything but a save. It's this sheet's own, so it's said about the editor itself. */
    private var unread: AppProblem? = null
    private var unsaved: Unsaved<Request, Draft, Screen, Tap>? = null

    /** The sheet has gone from the screen. */
    private var closed = false

    /** Nothing more is sent: it's done, or was closed with nothing asked for, or what was asked for was let go. */
    private var over = false

    /** Shows what there is, and asks for the sheet if there's nothing. */
    fun open() {
        publish()
        if (answered == null) run()
    }

    /**
     * A change to the draft, and the request that takes it. [change] is made more than once, to the draft shown and to the one
     * that's sent, so it does nothing else. One that's only right at the moment it's made ([keeps] is false) is let go when it
     * fails, or one before it does, for the person to make again.
     *
     * A field's typing and a slider's drag say with each change all that the last one did. Such a one names its kind in [replaces], and
     * takes the place of the last one waiting if that's of the same kind. One that's out already stays, and so does one with another kind
     * of change after it.
     */
    fun change(
        change: (Draft) -> Draft,
        keeps: Boolean = true,
        replaces: Any? = null,
        request: (Draft) -> Request,
    ) = add(Step(change, finishes = false, keeps, kind = replaces) { draft, _ -> request(draft) })

    /**
     * A change that only Swift can make: the draft has it once [request] is answered, and until then what's shown doesn't. It says what
     * should be true, so it's the same tap however late it goes. Said again before its answer, it's the second of a double one, or the
     * person trying again what failed: it goes once.
     */
    fun tap(
        tap: Tap,
        request: (Draft) -> Request,
    ) {
        val last = steps.mapNotNull { it.tap }.lastOrNull { tapped(it) == tapped(tap) }
        if (last == tap) return run()
        add(Step({ it }, finishes = false, keeps = true, tap) { draft, _ -> request(draft) })
    }

    /**
     * A save, an end or a delete. A second while one is on its way is the same tap twice, and is ignored.
     *
     * [request] is told whether it's one that failed, sent again just as it was: that's only once the sheet has gone. Tried again on the
     * sheet it's of the draft as it is by then, and so a new one, whatever the last one may have come to.
     */
    fun finish(request: (Draft, again: Boolean) -> Request) =
        add(Step({ it }, finishes = true, keeps = true, request = request))

    /**
     * Saves what a page has that isn't saved, and goes on: when the page is left, and each time the app is, since it may be ended there.
     * With nothing to save nothing is sent, and one that failed before is over. What's changed while a save is on its way needs one more.
     */
    fun keep(request: (Draft) -> Request) = keep { draft, _ -> request(draft) }

    private fun keep(request: (Draft, again: Boolean) -> Request) {
        val last = steps.lastOrNull { !it.asks }
        if (last?.finishes == true) return
        if (last == null && answered?.let(calls.pending) != true) return settleSave()
        add(Step({ it }, finishes = true, keeps = true, goesOn = true, request = request))
    }

    /**
     * Asks for the sheet as it stands: what Swift says of the same draft has moved, or what's asked for with it. What still waits to be
     * sent brings that back itself. The one that's out was asked before. Nobody sees a closed one: it's asked for as it's opened again.
     *
     * One that fails is let go, since the sheet still has what Swift last said of it. [keeps] is for a sheet that hasn't: it waits then, as
     * a change does.
     */
    fun ask(keeps: Boolean = false) {
        if (closed) return
        val waiting = if (sending) steps.drop(1) else steps
        if (waiting.isEmpty()) add(asItStands(keeps)) else run()
    }

    /** What was changed and couldn't be sent goes again. */
    fun sendAgain() = run()

    /**
     * What Swift is being asked about has gone, so what the person did to it since goes too, a save they asked for with it: it was all for
     * what they had in front of them. It's for the one who asks to say, before the answer is given back. True when there was any.
     */
    fun letGoOfTheRest(): Boolean {
        if (steps.size <= 1) return false
        val isLost = steps.drop(1).any { it.keeps }
        while (steps.size > 1) steps.removeLast()
        // They'd have brought back what has moved since the one that's out was asked ([ask]).
        steps += asItStands()
        publish()
        return isLost
    }

    /**
     * The person has let go of what failed: what only Swift could have shown of the changes that haven't reached it is never made. What the
     * sheet shows of them already, such as a time that was picked, stays. Once they're on their way again they all do.
     */
    fun letGoOfWaiting() {
        if (sending || steps.isEmpty()) return
        answered = shown()
        steps.clear()
        publish()
    }

    /**
     * The sheet was closed. What was changed goes with it, unless a save, an end or a delete was asked for: that still goes, and one
     * that failed can still be tried again from the page.
     */
    fun close() {
        closed = true
        settleRead()
        if (steps.any { it.finishes }) return
        steps.clear()
        over = unsaved == null
    }

    /**
     * The page is opened again: it shows what was changed on it and still waits to be saved, also after a save of it that failed. A new
     * one would start from what's stored, and its next save would leave that behind. It's asked for, since what's stored can have moved
     * while nobody saw it. False when nothing waits, for a new one to be made.
     */
    fun reopen(): Boolean {
        if (over || answered == null) return false
        if (closed) {
            closed = false
            // What a failed save was of. When it's being tried again it's on its way already.
            unsaved?.takeIf { steps.isEmpty() }?.let {
                answered = it.screen
                steps += it.changes
            }
        }
        if (steps.isEmpty()) steps += asItStands()
        publish()
        run()
        return true
    }

    private fun add(step: Step<Request, Draft, Tap>) {
        if (over || answered == null) return
        if (step.finishes && !step.goesOn && steps.any { it.finishes }) return
        val isOut = sending && steps.size == 1
        if (step.kind != null && !isOut && steps.lastOrNull()?.kind == step.kind) steps.removeLast()
        steps += step
        publish()
        run()
    }

    private fun run() {
        if (sending || over) return
        sending = true
        if (isStuck) {
            isStuck = false
            publish()
        }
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
            val again = step.again
            step.again = true
            val answer = calls.ask(step.request(step.change(calls.draft(before)), again))
            // Closed while it was out: nobody is waiting for the answer, and what goes next, if anything, is what Save was asked for.
            if (steps.firstOrNull() !== step) continue
            when (answer) {
                is BridgeResult.Failed -> {
                    // What was changed while a save was out isn't what failed, and the sheet has to show it before the next one.
                    val sendsTheRest = step.finishes && !closed
                    isStuck = !sendsTheRest
                    failed(answer.problem)
                    if (!sendsTheRest) return
                }

                is BridgeResult.Ok -> {
                    steps.removeFirst()
                    step.again = false
                    if (step.finishes) settleSave()
                    took(answer.value, goesOn = step.goesOn)
                    // Swift had something to say before it saves, and the sheet that would show it has gone.
                    // It isn't a refusal: it can be saved without what that was about.
                    if (step.finishes && closed && !over && !calls.done(answer.value)) {
                        return wasntSaved(step, BridgeProblem.Unexpected)
                    }
                }
            }
        }
    }

    private fun took(
        answer: Screen,
        goesOn: Boolean = false,
    ) {
        if (over) return
        answered = answer
        settleRead()
        if (!calls.done(answer)) return publish()
        // The page is still there, or was left with more to save than this one had.
        if (goesOn && !(closed && steps.isEmpty())) {
            problems.settle(calls.about(calls.draft(answer)))
            return publish()
        }
        over = true
        steps.clear()
        settleSave()
        // What an older sheet left unsaved of the same is out of date.
        problems.settle(calls.about(calls.draft(answer)))
        if (!closed) finished()
    }

    /**
     * What failed is still first in line and goes again. With a save behind it, it's the save the person is told of. A change
     * Swift has no meaning for is let go: it would fail the next time too, with everything behind it, and the save can go without it. So
     * is any that would be wrong by the next time ([Step.keeps]), here or further back. What has moved while a save was out is still asked
     * for: that isn't what failed either.
     */
    private fun failed(what: BridgeProblem) {
        if (over) return
        val first = steps.firstOrNull()
        // A page can have been kept again since the save that's out was sent. That one says all that this one does.
        val finish = steps.lastOrNull { it.finishes }
        val refused = first?.finishes == false && what == BridgeProblem.InvalidInput
        if (refused) steps.removeFirst()
        steps.removeAll { it.finishes && it !== finish }
        steps.removeAll { !it.keeps && !(it.asks && first?.finishes == true) }
        if (finish == null) return wasntRead(what)
        wasntSaved(finish, if (refused) BridgeProblem.Unexpected else what)
    }

    private fun wasntRead(what: BridgeProblem) {
        val problem = problem(what, write = false, letGo = ::letGoOfTheRead, again = ::askAgain)
        unread = problem
        publish()
        problems.say(this, problem)
    }

    /** What failed goes again. When it was let go there may be nothing to send: the sheet is asked for as it stands, for the words to go. */
    private fun askAgain() {
        if (over) return
        if (answered != null && steps.isEmpty()) steps += asItStands()
        run()
    }

    private fun asItStands(keeps: Boolean = false): Step<Request, Draft, Tap> =
        Step({ it }, finishes = false, keeps, asks = true) { draft, _ -> calls.show(draft) }

    /** The last answer, with the changes that are waiting made to it. */
    private fun shown(): Screen? =
        answered?.let { screen ->
            calls.with(screen, steps.fold(calls.draft(screen)) { it, step -> step.change(it) })
        }

    /** [finish] is let go, so a change made from here on doesn't save by itself. */
    private fun wasntSaved(
        finish: Step<Request, Draft, Tap>,
        what: BridgeProblem,
    ) {
        val screen = answered ?: return
        val changes = steps.takeWhile { it !== finish }.takeIf { finish in steps }.orEmpty()
        steps.remove(finish)
        if (closed) steps.clear()
        settleRead()
        val about = calls.about(changes.fold(calls.draft(screen)) { draft, step -> step.change(draft) })
        val problem = problem(what, write = true, letGo = ::letGo, again = ::saveAgain)
        val before = unsaved
        unsaved = Unsaved(finish, screen, changes, about, problem)
        // The same sheet's, saved again as something else.
        if (before != null && before.about != about) problems.settle(before.about)
        publish()
        problems.say(about, problem)
    }

    /** On the sheet, it saves what the sheet shows. Once that has gone, what it was asked to save, without what was changed since. */
    private fun saveAgain() {
        val asked = unsaved ?: return
        if (!closed) return if (asked.finish.goesOn) keep(asked.finish.request) else finish(asked.finish.request)
        if (over || steps.isNotEmpty()) return
        answered = asked.screen
        steps += asked.changes
        steps += asked.finish
        run()
    }

    /**
     * A problem that says which one it is when it's let go of. The app may let go of one that a newer has taken the place of, and that
     * mustn't take what the newer one's Try again would send.
     */
    private fun problem(
        what: BridgeProblem,
        write: Boolean,
        letGo: (AppProblem) -> Unit,
        again: () -> Unit,
    ): AppProblem {
        lateinit var problem: AppProblem
        problem = AppProblem(what, write, letGo = { letGo(problem) }, again = again)
        return problem
    }

    /** The person dismissed the save that failed. One asked for since is another, which they've been told nothing of, and it still goes. */
    private fun letGo(problem: AppProblem) {
        val asked = unsaved?.takeIf { it.problem === problem } ?: return
        unsaved = null
        if (closed && steps.none { it.finishes && it !== asked.finish }) {
            over = true
            steps.clear()
        }
        publish()
    }

    /**
     * The person dismissed it. What it was for is let go already, or goes with the next change. A sheet that never opened still says so
     * itself, with a way to try again or close it: with nothing on it, it would be open where nobody sees it.
     */
    private fun letGoOfTheRead(problem: AppProblem) {
        if (answered == null || unread !== problem) return
        unread = null
        publish()
    }

    /** Something got through, or nobody is asking any more. */
    private fun settleRead() {
        if (unread == null) return
        unread = null
        problems.settle(this)
    }

    /** A save was answered, whether or not it was saved: one that failed before it was of an older draft, and is over. */
    private fun settleSave() {
        val before = unsaved ?: return
        unsaved = null
        problems.settle(before.about)
    }

    private fun publish() {
        if (closed) return
        val problem = unread ?: unsaved?.problem
        val saving = steps.any { it.finishes }
        val waits = steps.isNotEmpty()
        val state = SheetState(shown(), problem, saving, waiting = waits, stuck = waits && isStuck)
        show(state, steps.mapNotNull { it.tap })
    }
}
