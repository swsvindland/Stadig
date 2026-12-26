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

/** What the finish line's sheet has: what's typed, and what Swift makes of it. */
@Serializable
data class MacroFinishLineShown(
    /** What's in the field, as it was typed. Null until something is: then it has the line that's set. */
    val text: String?,
    /** Of that as far as Swift has read it; null before the first answer. */
    val comesTo: MacroFinishLineScreen?,
    val isIn: Boolean = false,
)

/** The text in the field: null while nothing has been typed. */
private data class FinishLineDraft(
    val text: String?,
)

private sealed interface FinishLineAsk {
    data class Show(
        val draft: FinishLineDraft,
    ) : FinishLineAsk

    /** Sets the line to what's typed, or to the default when it [isDefault]. */
    data class Save(
        val draft: FinishLineDraft,
        /** The unit beside the number when Save was pressed, or Try again, and the number there while nothing has been typed. */
        val line: MacroFinishLine,
        val action: String,
        val isDefault: Boolean,
    ) : FinishLineAsk
}

/**
 * The waist where the plan's cuts end, set on Plan. What can be set and what typing the default back comes to are Swift's. It's the
 * activity's, so what's typed is there again after Android has ended the app behind it.
 */
class MacroFinishLineViewModel(
    private val model: MacroAppModel,
    private val handle: SavedStateHandle,
) : ViewModel() {
    private val shown = MutableStateFlow<MacroSheetState<MacroFinishLineShown>?>(null)
    private val sheets = MacroSheets(model, viewModelScope)
    private var open: MacroSheet<FinishLineAsk, FinishLineDraft, MacroFinishLineShown>? = null

    /** What the sheet shows; null while it isn't open. */
    val state: StateFlow<MacroSheetState<MacroFinishLineShown>?> = shown.asStateFlow()

    init {
        handle.read<MacroFinishLineShown>(SHOWN)?.let(::start)
        // Another height or another unit is another default.
        viewModelScope.launch { model.moves().collect { open?.ask() } }
    }

    /** Opens it. Nothing happens while it's open. */
    fun open() {
        if (open == null) start(MacroFinishLineShown(text = null, comesTo = null))
    }

    private fun start(before: MacroFinishLineShown) {
        var last = before
        lateinit var opening: MacroSheet<FinishLineAsk, FinishLineDraft, MacroFinishLineShown>
        opening =
            MacroSheet(
                sheets,
                MacroSettingFinishLine,
                name = { null },
                SheetCalls(
                    ask = { what ->
                        ask(what, last, opening).also { last = (it as? BridgeResult.Ok)?.value ?: last }
                    },
                    draft = { FinishLineDraft(it.text) },
                    with = { screen, draft -> screen.copy(text = draft.text) },
                    done = MacroFinishLineShown::isIn,
                    show = { FinishLineAsk.Show(it) },
                    about = { MacroSettingFinishLine },
                ),
                opening = FinishLineAsk.Show(FinishLineDraft(before.text)),
                before,
                isGone = { false },
                show = ::show,
            )
        open = opening
        opening.open()
    }

    private fun show(state: MacroSheetState<MacroFinishLineShown>) {
        shown.value = state
        val screen = state.screen
        if (state.done) {
            handle.remove<String>(SHOWN)
        } else if (screen != null) {
            handle.write(SHOWN, screen)
        }
    }

    private suspend fun ask(
        what: FinishLineAsk,
        last: MacroFinishLineShown,
        opening: MacroSheet<FinishLineAsk, FinishLineDraft, MacroFinishLineShown>,
    ): BridgeResult<MacroFinishLineShown> =
        when (what) {
            is FinishLineAsk.Show -> {
                when (val answer = model.finishLine(MacroFinishLineRequest(what.draft.text))) {
                    is BridgeResult.Ok -> BridgeResult.Ok(MacroFinishLineShown(what.draft.text, answer.value))
                    is BridgeResult.Failed -> answer
                }
            }

            is FinishLineAsk.Save -> {
                // It can be of a waist typed after this one, where a save that failed is tried again from the page, or of this one in the unit
                // that the person has by now.
                val isOfThis = last.text == what.draft.text && last.comesTo?.line?.unit == what.line.unit
                if (!what.isDefault && last.comesTo?.canSave == false && isOfThis) {
                    // A key was on its way as Save was pressed, and Swift won't have what it came to. The sheet stays, with Save off. Once it
                    // has closed the page says that it wasn't saved, with nothing to try again: it would be refused however often it was sent.
                    return when {
                        open === opening -> BridgeResult.Ok(last)
                        else -> BridgeResult.Failed(BridgeProblem.InvalidInput)
                    }
                }
                val typed = (what.draft.text ?: what.line.waist).takeIf { !what.isDefault }
                opening.planOutcome(model.saveFinishLine(MacroFinishLineSave(what.action, typed, what.line.unit))) {
                    MacroFinishLineShown(what.draft.text, MacroFinishLineScreen(what.line, canSave = true), isIn = true)
                }
            }
        }

    /** What's in the field now. Of a run of typing only the last waits for Swift. */
    fun type(text: String) {
        open?.change({ FinishLineDraft(text) }, replaces = TEXT) { FinishLineAsk.Show(it) }
    }

    /** Sets the line to what's in the field. */
    fun save() = finish(isDefault = false)

    /** Goes back to 0.46 of their height. */
    fun useDefault() = finish(isDefault = true)

    private fun finish(isDefault: Boolean) {
        var line = shownLine() ?: return
        open?.finish(
            MacroDoing.CHANGE,
            // By Try again it can be another, in another unit.
            press = { line = shownLine() ?: line },
        ) { draft, action -> FinishLineAsk.Save(draft, line, action, isDefault) }
    }

    private fun shownLine(): MacroFinishLine? =
        shown.value
            ?.screen
            ?.comesTo
            ?.line

    fun tryAgain(problem: MacroProblem) = open?.tryAgain(problem) ?: model.tryAgain(problem)

    /** What's typed stays in its field, so if it couldn't be read it's asked for again, as on quick add's sheet. */
    fun dismiss(problem: MacroProblem) {
        val isUnread = problem.tap == null || shown.value?.waiting == true
        model.dismiss(problem)
        if (isUnread) open?.ask()
    }

    /** The sheet was closed, or has gone down by itself. */
    fun close() {
        open?.close()
        open = null
        shown.value = null
        handle.remove<String>(SHOWN)
    }

    override fun onCleared() = sheets.cleared()

    private companion object {
        const val SHOWN = "finishLine.shown"
        const val TEXT = "text"
    }
}
