package dev.svindland.stadig.macro.shared

import androidx.lifecycle.SavedStateHandle
import dev.svindland.stadig.swift.AppProblem
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.OwnProblems
import dev.svindland.stadig.swift.ProblemPlace
import dev.svindland.stadig.swift.SheetCalls
import dev.svindland.stadig.swift.SheetEditor
import dev.svindland.stadig.swift.SheetState
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.serialization.SerializationException
import java.util.UUID

/** What a sheet that's edited shows. */
data class MacroSheetState<out Screen>(
    /** Swift's last answer, with the changes that are on their way to it; null until the sheet has opened. */
    val screen: Screen?,
    /** What failed, for the sheet to say: the root's words are behind it, and wait for it to close. */
    val problem: MacroProblem?,
    /** What it's for is on its way, or done: its buttons wait. */
    val saving: Boolean,
    /** There's nothing more to do here: the sheet goes down, and is closed once it has. */
    val done: Boolean,
    /** Something changed here has yet to reach Swift, or couldn't: [screen] doesn't have what comes of it. */
    val waiting: Boolean = false,
    /** It couldn't, and isn't on its way again. */
    val stuck: Boolean = false,
) {
    /**
     * Whether what's set is what's shown, or will be. What couldn't be read waits unseen behind what's said of it, until it's tried again or
     * let go of: a save would have it, and nobody would know.
     */
    val showsAllThatsSet get() = !stuck
}

/**
 * What a ViewModel's edited sheets have in common: [model], where what they couldn't do is kept, and the scope they ask Swift in. A
 * problem of a sheet that has closed can be tried again for as long as the ViewModel is there ([cleared]).
 */
internal class MacroSheets(
    val model: MacroAppModel,
    val scope: CoroutineScope,
) {
    val problems = MacroSheetProblems(model)
    val own = OwnProblems(problems)

    /** The ViewModel is cleared: nobody is left to try again what its sheets couldn't do. */
    fun cleared() = own.letGo()
}

/**
 * One opening of a sheet: a [SheetEditor], with what failed in the words Macro says it in.
 *
 * [opensAbout] is what's saved here, the same as the save itself is said to be about ([MacroAppModel.write]): that settles what an earlier
 * opening of a sheet for the same couldn't save. While it's open the root says nothing of it, nor of what the sheet couldn't read.
 */
internal class MacroSheet<Request, Draft, Screen : Any>(
    private val sheets: MacroSheets,
    opensAbout: Any,
    /** What it's of, for the words of what fails: "Couldn't save Oats". Null without a name. */
    private val name: () -> String?,
    calls: SheetCalls<Request, Draft, Screen>,
    opening: Request,
    /** What it showed when the process was ended. */
    private val before: Screen?,
    /** Whether what it's of has gone, by an answer to a read. It closes, and says nothing itself. */
    private val isGone: (Screen) -> Boolean,
    private val show: (MacroSheetState<Screen>) -> Unit,
) {
    private var latest: SheetState<Screen>? = null
    private var isDone = false

    /** What's saved here by now ([isNowAbout]). */
    var about: Any = opensAbout
        private set

    /** Whether the person still has it in front of them. */
    val isOpen: Boolean get() = !isDone
    private val editor =
        SheetEditor<Request, Draft, Screen, Unit>(
            sheets.scope,
            sheets.own,
            calls,
            opening,
            before,
            show = { state, _ ->
                latest = state
                publish()
            },
            finished = ::isIn,
        )
    private var saying: List<Job> = emptyList()

    /** What the last [finish] is to be told as its button is pressed, also by Try again. */
    private var press: () -> Unit = {}

    /** What's said about what's saved here, by whichever opening of a sheet for it failed last. */
    private var saidLast: MacroProblem? = null

    /** Shows it, and asks for it. One that was open before the process was ended is asked for again, since what it's of may have moved. */
    fun open() {
        listen(about)
        listen(editor)
        editor.open()
        // Until it's read, nobody knows whether what it had then is still what comes of it.
        if (before != null) editor.ask(keeps = true)
    }

    /** What's said of either has come or gone when this is told, after the editor has shown the rest. */
    private fun listen(what: Any) {
        saying +=
            sheets.scope.launch {
                sheets.model.sheetProblem(what).collect {
                    if (what == about) saidLast = it
                    publish()
                }
            }
    }

    /**
     * What's saved from here on is about [what]: midnight can make it another day's than the one the sheet was opened for. It's told as the
     * button is pressed ([finish]), and never while something is out. What failed here before that is still the sheet's to say.
     */
    fun isNowAbout(what: Any) {
        if (what == about) return
        about = what
        listen(what)
    }

    /**
     * As [SheetEditor.change], but nothing is taken while a save or a delete is out, or once it's in: it would be shown, and go with the
     * sheet without being in what's saved. After one that failed it is again.
     */
    fun change(
        change: (Draft) -> Draft,
        replaces: Any? = null,
        request: (Draft) -> Request,
    ) {
        if (isDone || latest?.saving == true) return
        editor.change(change, replaces = replaces, request = request)
    }

    /** What the sheet shows may have moved. */
    fun ask() = editor.ask()

    /** As [SheetEditor.letGoOfTheRest]. */
    fun letGoOfTheRest() = editor.letGoOfTheRest()

    /** As [SheetEditor.letGoOfWaiting]. */
    fun letGoOfWaiting() = editor.letGoOfWaiting()

    /**
     * Try again, on the sheet. A save goes again as the sheet shows it, so not with something behind it that it doesn't show yet: that goes,
     * and the save is left to its button. An older opening's failure can be what's said ([publish]), and what that would save isn't here.
     */
    fun tryAgain(problem: MacroProblem) {
        val own = latest?.problem
        val said = sheets.problems.said(own)
        val isUnderAnOlder = own != null && said == null && problem === saidLast
        if (problem.tap != null && problem.tap.doing != MacroDoing.DELETE &&
            latest?.waiting == true
        ) {
            return editor.sendAgain()
        }
        if (own?.write == true && latest?.saving == false && (said === problem || isUnderAnOlder)) press()
        if (isUnderAnOlder) own.again() else sheets.model.tryAgain(problem)
    }

    /**
     * What the sheet is for, or its Delete. [request] is given the id of the action: a new one for each tap, also for Try again on the
     * open sheet, which saves what the sheet has by then. Once the sheet has closed it's sent again as it was, with the id it had. So the
     * id is kept here, with the save it's of, and not where a newer opening's would take its place.
     *
     * [press] is for what goes with it of the sheet as it is then, and what it's called is asked after that. By the time it's sent, or sent
     * again, the sheet can show something else, or have closed.
     */
    fun finish(
        doing: MacroDoing,
        press: () -> Unit = {},
        request: (Draft, action: String) -> Request,
    ) {
        if (isDone || latest?.saving == true) return
        this.press = {
            press()
            sheets.problems.asked(about, MacroTap(doing, name()))
        }
        this.press()
        var action = ""
        editor.finish { draft, again ->
            if (!again) action = newID()
            request(draft, action)
        }
    }

    /**
     * What's sent now is called [name], if that's only known as it goes: a step that was still on its way as the button was pressed is in it
     * by then.
     */
    fun isCalled(name: String?) = sheets.problems.isCalled(about, name)

    /** What Swift [answered] to that, as the editor has it: [screen] when it's in, and a refusal is a failure with nothing to try again. */
    fun outcome(
        answered: BridgeResult<MacroReceipt>,
        screen: () -> Screen,
    ): BridgeResult<Screen> = sheets.problems.outcome(about, answered, screen)

    /** The same of a change to the plan: it's in when it's in force, by this or by the same before it. */
    fun planOutcome(
        answered: BridgeResult<MacroPlanResult>,
        screen: () -> Screen,
    ): BridgeResult<Screen> = sheets.problems.planOutcome(about, answered, screen)

    /** What it's of has gone: it goes down. What was asked of it still comes to something, and the root says that. */
    fun goes() {
        close()
        publish()
    }

    /** The person closed it, or it has gone down by itself. What was asked for still goes, and the root says what comes of it. */
    fun close() {
        isDone = true
        saying.forEach(Job::cancel)
        editor.close()
    }

    private fun isIn() {
        isDone = true
        publish()
    }

    private fun publish() {
        val state = latest ?: return
        val screen = state.screen
        if (!isDone && screen != null && isGone(screen)) close()
        // An older opening's save of the same can fail after this one's did, and be said in its place. The root is silent for as long as this
        // is open, so it's said here: with nothing said nobody would know why the button is off.
        val problem = state.problem?.let { sheets.problems.said(it) ?: saidLast }
        show(
            MacroSheetState(
                screen,
                problem,
                state.saving || isDone,
                isDone,
                state.waiting,
                state.stuck,
            ),
        )
    }
}

/**
 * [model]'s own place for what fails, for [SheetEditor]s to say it in. An editor knows what went wrong and how to try it again, and not
 * what was tapped or, when Swift answered and refused, its receipt: those are told here before the editor says anything.
 */
internal class MacroSheetProblems(
    private val model: MacroAppModel,
) : ProblemPlace {
    private val taps = mutableMapOf<Any, MacroTap>()
    private val refusals = mutableMapOf<Any, MacroRefusal>()

    /** As it was said to the model, by what the editor said. */
    private val held = mutableMapOf<AppProblem, MacroProblem>()

    fun asked(
        about: Any,
        tap: MacroTap,
    ) {
        taps[about] = tap
    }

    fun isCalled(
        about: Any,
        name: String?,
    ) {
        taps.computeIfPresent(about) { _, tap -> tap.copy(name = name) }
    }

    fun <Screen> outcome(
        about: Any,
        answered: BridgeResult<MacroReceipt>,
        screen: () -> Screen,
    ): BridgeResult<Screen> {
        refusals -= about
        return when (answered) {
            is BridgeResult.Failed -> {
                answered
            }

            is BridgeResult.Ok -> {
                val canRetry = answered.value.canRetry ?: return BridgeResult.Ok(screen())
                refusals[about] = answered.value
                // The one of the editor's own that has no Try again.
                BridgeResult.Failed(if (canRetry) BridgeProblem.Unexpected else BridgeProblem.InvalidInput)
            }
        }
    }

    /** The same of a change to the plan. One that's refused would be again. */
    fun <Screen> planOutcome(
        about: Any,
        answered: BridgeResult<MacroPlanResult>,
        screen: () -> Screen,
    ): BridgeResult<Screen> {
        refusals -= about
        return when (answered) {
            is BridgeResult.Failed -> {
                answered
            }

            is BridgeResult.Ok -> {
                val refusal = answered.value.refusal() ?: return BridgeResult.Ok(screen())
                refusals[about] = refusal
                BridgeResult.Failed(BridgeProblem.InvalidInput)
            }
        }
    }

    /** How the model has [problem], for its own sheet to say: null when it isn't said, or not any more. */
    fun said(problem: AppProblem?): MacroProblem? = held[problem]

    override fun say(
        about: Any,
        problem: AppProblem,
    ) {
        // Only of the answer that's just come: a change that fails before the next save is no refusal.
        val refusal = if (problem.write) refusals.remove(about) else null
        val said =
            MacroProblem(
                about,
                problem.problem.takeIf { refusal == null },
                tap = taps[about].takeIf { problem.write },
                refusal = refusal,
                letGo = {
                    held -= problem
                    problem.letGo()
                },
                again = problem.again.takeIf { problem.canTryAgain },
            )
        held.values.removeAll { it.about == about }
        held[problem] = said
        model.say(said)
    }

    override fun settle(
        about: Any,
        only: AppProblem?,
    ) {
        if (only == null) {
            held.values.removeAll { it.about == about }
            model.settle(about)
        } else {
            held.remove(only)?.let(model::drop)
        }
    }
}

/** An id of a tap's own, or of a record to be. */
internal fun newID(): String = UUID.randomUUID().toString()

/** What a process before this one wrote by [key]; null for nothing, and for what an app from before an update wrote in another shape. */
internal inline fun <reified Saved> SavedStateHandle.read(key: String): Saved? =
    try {
        get<String>(key)?.let { BridgeJson.decodeFromString<Saved>(it) }
    } catch (_: SerializationException) {
        null
    }

internal inline fun <reified Saved> SavedStateHandle.write(
    key: String,
    value: Saved,
) = set(key, BridgeJson.encodeToString(value))
