package dev.svindland.stadig.macro.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SheetCalls
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable

/** What the targets sheet has: Swift's numbers with what's being typed in them, and whether they're in. */
@Serializable
data class MacroTargetsShown(
    val screen: MacroTargetsScreen,
    val isIn: Boolean = false,
)

private sealed interface TargetsAsk {
    /** The sheet as it opens, without a [draft], or after [edit]. */
    data class Show(
        val draft: MacroTargetsDraft?,
        val edit: MacroTargetsEdit? = null,
    ) : TargetsAsk

    /** Puts [draft]'s numbers in force, or goes back to the plan's when it [isBack]. */
    data class Save(
        val draft: MacroTargetsDraft,
        val action: String,
        val isBack: Boolean,
    ) : TargetsAsk
}

/**
 * The person's own targets: calories, and protein, carbs and fat in grams. How each follows the others, why they can't be saved and what
 * they start from are Swift's, asked for with each key and each step.
 *
 * It's the activity's, since Plan opens it from two cards and setup from its last step. In setup nothing is saved by it: the numbers go
 * with the answers, once the sheet has gone down.
 */
class MacroTargetsViewModel(
    private val model: MacroAppModel,
    private val handle: SavedStateHandle,
) : ViewModel() {
    /** Setup's, while it's open there: the answers it starts from, and what the numbers go to. */
    private class Setup(
        val answers: MacroOnboardingAnswers,
        val finish: (MacroTargetNumbers) -> Unit,
    )

    private val shown = MutableStateFlow<MacroSheetState<MacroTargetsShown>?>(null)
    private val sheets = MacroSheets(model, viewModelScope)
    private var open: MacroSheet<TargetsAsk, MacroTargetsDraft, MacroTargetsShown>? = null
    private var setup: Setup? = null

    /** What the sheet shows; null while it isn't open. */
    val state: StateFlow<MacroSheetState<MacroTargetsShown>?> = shown.asStateFlow()

    init {
        // Setup's isn't there to be found again: a process Android kills starts setup over.
        if (handle.get<Boolean>(OPEN) == true) start(handle.read<MacroTargetsShown>(SHOWN))
        // Another day's plan sets other numbers, and so does another phase.
        viewModelScope.launch { model.moves().collect { open?.ask() } }
    }

    /** Opens it on Plan, over what the plan sets, or the assessment. Nothing happens while it's open. */
    fun open() {
        if (open != null) return
        handle[OPEN] = true
        start(before = null)
    }

    /** Opens it at the end of setup, over the starting point [answers] give. [finish] has the numbers when they're to be used. */
    fun open(
        answers: MacroOnboardingAnswers,
        finish: (MacroTargetNumbers) -> Unit,
    ) {
        if (open != null) return
        setup = Setup(answers, finish)
        start(before = null)
    }

    private fun start(before: MacroTargetsShown?) {
        // Whatever is asked for goes to where it was opened, also once it has closed.
        val setup = setup
        var last = before?.screen
        lateinit var opening: MacroSheet<TargetsAsk, MacroTargetsDraft, MacroTargetsShown>
        opening =
            MacroSheet(
                sheets,
                MacroSettingTargets,
                name = { null },
                SheetCalls(
                    ask = { what ->
                        when (what) {
                            is TargetsAsk.Show -> {
                                show(what, setup?.answers).also { last = it.screen ?: last }
                            }

                            is TargetsAsk.Save -> {
                                val over = checkNotNull(last) { "It has nothing to save" }
                                save(what, over, setup, opening)
                            }
                        }
                    },
                    draft = { it.screen.draft },
                    with = { shown, draft -> shown.copy(screen = shown.screen.copy(draft = draft)) },
                    done = MacroTargetsShown::isIn,
                    show = { TargetsAsk.Show(it) },
                    about = { MacroSettingTargets },
                ),
                opening = TargetsAsk.Show(before?.screen?.draft),
                before,
                isGone = { false },
                show = ::show,
            )
        open = opening
        opening.open()
    }

    private fun show(state: MacroSheetState<MacroTargetsShown>) {
        shown.value = state
        val screen = state.screen
        if (state.done) {
            forget()
        } else if (screen != null && setup == null) {
            handle.write(SHOWN, screen)
        }
    }

    private suspend fun show(
        what: TargetsAsk.Show,
        setup: MacroOnboardingAnswers?,
    ): BridgeResult<MacroTargetsShown> =
        when (val answer = model.targets(MacroTargetsRequest(setup, what.draft, what.edit))) {
            is BridgeResult.Ok -> BridgeResult.Ok(MacroTargetsShown(answer.value))
            is BridgeResult.Failed -> answer
        }

    private val BridgeResult<MacroTargetsShown>.screen get() = (this as? BridgeResult.Ok)?.value?.screen

    /** Saves [what] over the [last] answer. */
    private suspend fun save(
        what: TargetsAsk.Save,
        last: MacroTargetsScreen,
        setup: Setup?,
        opening: MacroSheet<TargetsAsk, MacroTargetsDraft, MacroTargetsShown>,
    ): BridgeResult<MacroTargetsShown> {
        val saved = MacroTargetsShown(last.copy(draft = what.draft), isIn = true)
        val hasClosed = open !== opening
        // It can be of numbers typed after these, where a save that failed is tried again from the page.
        val isOfThese = last.draft.numbers == what.draft.numbers
        if (!what.isBack && !last.canSave && isOfThese) {
            // A key was on its way as Save was pressed, and Swift won't have what it came to: the sheet stays, with why under the number. Once
            // it has closed the page says that they weren't saved, with nothing to try again: they'd be refused however often they were sent.
            // In setup they're let go, since its last step is there still.
            return when {
                !hasClosed -> BridgeResult.Ok(saved.copy(isIn = false))
                setup != null -> BridgeResult.Ok(saved)
                else -> BridgeResult.Failed(BridgeProblem.InvalidInput)
            }
        }
        if (setup != null) {
            // They go on as the sheet closes ([close]), and it may have closed with them waiting behind a key.
            if (hasClosed) setup.finish(what.draft.numbers)
            return BridgeResult.Ok(saved)
        }
        val numbers = what.draft.numbers.takeIf { !what.isBack }
        return opening.planOutcome(model.saveTargets(MacroTargetsSave(what.action, numbers), tap = null)) { saved }
    }

    /** Someone is in the [field] now, or isn't any more. Its number is there to type over, ungrouped, until they've left it. */
    fun focus(
        field: String,
        hasIt: Boolean,
    ) {
        val screen = shown.value?.screen?.screen
        val leaves = screen?.draft?.field == field && !hasIt
        if (hasIt) {
            edit(MacroTargetsEdits.ENTER, field) { it.copy(field = field, text = null) }
        } else if (leaves) {
            // Compose may tell of the next field before it tells of this one, which then isn't the one that's left.
            edit(MacroTargetsEdits.LEAVE) { it.copy(field = null, text = null) }
        }
    }

    /**
     * What's in the [field] now. Of a run of typing only the last waits for Swift, which comes to the same as sending each of them for as
     * long as it can be read. A run that ends in nothing readable, a number that's rubbed out, leaves the last one that was sent: which that
     * is goes by how fast Swift answered. iOS keeps the last digit's.
     */
    fun type(
        field: String,
        text: String,
    ) {
        open?.change({ it.copy(field = field, text = text) }, replaces = Typing(field)) {
            TargetsAsk.Show(it, MacroTargetsEdit(MacroTargetsEdits.TYPE, field, text, direction = 0))
        }
    }

    /** A step up ([direction] 1) or down (-1): 50 kcal or 5 g, onto round numbers. Each one counts. */
    fun nudge(
        field: String,
        direction: Int,
    ) = edit(MacroTargetsEdits.NUDGE, field, direction) { it.copy(field = null, text = null) }

    /** Starts again from the numbers beside the sheet's. */
    fun startFromReference() = edit(MacroTargetsEdits.REFERENCE) { it.copy(field = null, text = null) }

    private fun edit(
        kind: String,
        field: String? = null,
        direction: Int = 0,
        change: (MacroTargetsDraft) -> MacroTargetsDraft,
    ) {
        open?.change(change) { TargetsAsk.Show(it, MacroTargetsEdit(kind, field, text = null, direction)) }
    }

    /** Uses these from today. Whoever is in a field is out of it first: Enter saves from there, and Save's button has left it already. */
    fun save() {
        shown.value
            ?.screen
            ?.screen
            ?.draft
            ?.field
            ?.let { focus(it, hasIt = false) }
        finish(isBack = false)
    }

    /** Back to the plan's, or to eating as usual in the assessment. */
    fun goBack() = finish(isBack = true)

    private fun finish(isBack: Boolean) {
        open?.finish(MacroDoing.CHANGE) { draft, action -> TargetsAsk.Save(draft, action, isBack) }
    }

    fun tryAgain(problem: MacroProblem) = open?.tryAgain(problem) ?: model.tryAgain(problem)

    /** What's typed stays in its field, so if it couldn't be read it's asked for again, as on quick add's sheet. */
    fun dismiss(problem: MacroProblem) {
        val isUnread = problem.tap == null || shown.value?.waiting == true
        model.dismiss(problem)
        if (isUnread) open?.ask()
    }

    /** The sheet was closed, or has gone down by itself. In setup it's then that the numbers go on, with nothing in front of the page. */
    fun close() {
        val last = shown.value
        val before = setup
        open?.close()
        open = null
        setup = null
        shown.value = null
        forget()
        if (last?.done == true) last.screen?.let { before?.finish(it.screen.draft.numbers) }
    }

    private fun forget() {
        handle.remove<Boolean>(OPEN)
        handle.remove<String>(SHOWN)
    }

    override fun onCleared() = sheets.cleared()

    /** What a run of typing is in. */
    private data class Typing(
        val field: String,
    )

    private companion object {
        const val OPEN = "targets.open"
        const val SHOWN = "targets.shown"
    }
}
