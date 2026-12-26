package dev.svindland.stadig.macro.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SheetCalls
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable

/** What's typed in a quick add. */
enum class MacroQuickAddField { KCAL, PROTEIN, CARBS, FAT, NAME }

/** What quick add's sheet has: what's typed, and what it comes to. */
@Serializable
data class MacroQuickAddShown(
    val typed: MacroQuickAdd,
    /** Of what was typed as far as Swift has read it; null before the first answer. */
    val comesTo: MacroQuickAddScreen?,
    val isIn: Boolean,
)

/** What a quick add is about: the one its sheet was opened for. Another is other food, whatever it comes to. */
private data class QuickAddOf(
    val record: String,
)

private sealed interface QuickAddAsk {
    val typed: MacroQuickAdd

    data class Show(
        override val typed: MacroQuickAdd,
    ) : QuickAddAsk

    data class Save(
        override val typed: MacroQuickAdd,
        val action: String,
    ) : QuickAddAsk
}

/** Calories and macros on their own, for food that isn't worth finding. What they come to is Swift's, asked for with each key. */
class MacroQuickAddViewModel(
    private val model: MacroAppModel,
    private val handle: SavedStateHandle,
) : ViewModel() {
    private val shown = MutableStateFlow<MacroSheetState<MacroQuickAddShown>?>(null)
    private val sheets = MacroSheets(model, viewModelScope)
    private var open: MacroSheet<QuickAddAsk, MacroQuickAdd, MacroQuickAddShown>? = null

    /** What the sheet shows; null while it isn't open. */
    val state: StateFlow<MacroSheetState<MacroQuickAddShown>?> = shown.asStateFlow()

    init {
        val record = handle.get<String>(RECORD)
        val before = handle.read<MacroQuickAddShown>(SHOWN)
        if (record != null && before != null) start(record, before)
        // The day it lands on is said by its name, which midnight changes.
        viewModelScope.launch { model.moves().collect { open?.ask() } }
    }

    /**
     * Opens it for [day], or today without one, at [toMillis] if a time was picked. [mark] is the phone's decimal mark. [kcal] and
     * [name] are what was typed already where it was opened from. Once it's logged, by Add or by trying that again after the sheet has gone,
     * [whenIn] is called. Nothing happens while it's open.
     */
    fun open(
        mark: String,
        day: String? = null,
        toMillis: Long? = null,
        kcal: String = "",
        name: String = "",
        whenIn: () -> Unit = {},
    ) {
        if (open != null) return
        val typed = MacroQuickAdd(kcal, protein = "", carbs = "", fat = "", name, mark, day, toMillis)
        val record = newID()
        handle[RECORD] = record
        start(record, MacroQuickAddShown(typed, comesTo = null, isIn = false), whenIn)
    }

    private fun start(
        record: String,
        before: MacroQuickAddShown,
        whenIn: () -> Unit = {},
    ) {
        val about = QuickAddOf(record)
        lateinit var opening: MacroSheet<QuickAddAsk, MacroQuickAdd, MacroQuickAddShown>
        opening =
            MacroSheet(
                sheets,
                about,
                name = {
                    shown.value
                        ?.screen
                        ?.typed
                        ?.let(::nameOf)
                },
                SheetCalls(
                    ask = { ask(it, record, about, opening, whenIn) },
                    draft = MacroQuickAddShown::typed,
                    with = { screen, typed -> screen.copy(typed = typed) },
                    done = MacroQuickAddShown::isIn,
                    show = { QuickAddAsk.Show(it) },
                    about = { about },
                ),
                opening = QuickAddAsk.Show(before.typed),
                before,
                isGone = { false },
                show = ::show,
            )
        open = opening
        opening.open()
    }

    private fun show(state: MacroSheetState<MacroQuickAddShown>) {
        shown.value = state
        val screen = state.screen
        if (state.done) {
            forget()
        } else if (screen != null) {
            handle.write(SHOWN, screen)
        }
    }

    private suspend fun ask(
        what: QuickAddAsk,
        record: String,
        about: Any,
        opening: MacroSheet<QuickAddAsk, MacroQuickAdd, MacroQuickAddShown>,
        whenIn: () -> Unit,
    ): BridgeResult<MacroQuickAddShown> =
        when (what) {
            is QuickAddAsk.Show -> {
                when (val answer = model.quickAdd(what.typed)) {
                    is BridgeResult.Ok -> BridgeResult.Ok(MacroQuickAddShown(what.typed, answer.value, isIn = false))
                    is BridgeResult.Failed -> answer
                }
            }

            is QuickAddAsk.Save -> {
                val save = MacroQuickAddSave(what.action, record, what.typed)
                opening.outcome(model.saveQuickAdd(save, about)) {
                    whenIn()
                    MacroQuickAddShown(what.typed, shown.value?.screen?.comesTo, isIn = true)
                }
            }
        }

    /** What's in [field] now. Of a run of typing in one only the last waits for Swift. */
    fun type(
        field: MacroQuickAddField,
        text: String,
    ) = change(field) {
        when (field) {
            MacroQuickAddField.KCAL -> it.copy(kcal = text)
            MacroQuickAddField.PROTEIN -> it.copy(protein = text)
            MacroQuickAddField.CARBS -> it.copy(carbs = text)
            MacroQuickAddField.FAT -> it.copy(fat = text)
            MacroQuickAddField.NAME -> it.copy(name = text)
        }
    }

    /** The phone writes its decimals with another [mark] by now. */
    fun readBy(mark: String) {
        if (shown.value
                ?.screen
                ?.typed
                ?.mark != mark
        ) {
            change(MARK) { it.copy(mark = mark) }
        }
    }

    /** As [MacroAmountViewModel.logAt]. */
    fun logAt(
        day: String?,
        toMillis: Long?,
    ) {
        val typed = shown.value?.screen?.typed ?: return
        if (typed.day != day || typed.toMillis != toMillis) change(DAY) { it.copy(day = day, toMillis = toMillis) }
    }

    private fun change(
        kind: Any,
        change: (MacroQuickAdd) -> MacroQuickAdd,
    ) {
        open?.change(change, replaces = kind) { QuickAddAsk.Show(it) }
    }

    fun add() {
        open?.finish(MacroDoing.SAVE) { typed, action -> QuickAddAsk.Save(typed, action) }
    }

    fun tryAgain(problem: MacroProblem) = open?.tryAgain(problem) ?: model.tryAgain(problem)

    /** What's typed stays in its field, so if it couldn't be read it's asked for again: the button would go on with the number from before. */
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
        forget()
    }

    private fun forget() {
        handle.remove<String>(RECORD)
        handle.remove<String>(SHOWN)
    }

    override fun onCleared() = sheets.cleared()

    private companion object {
        const val RECORD = "quickAdd.record"
        const val SHOWN = "quickAdd.shown"
        const val MARK = "mark"
        const val DAY = "day"

        fun nameOf(typed: MacroQuickAdd): String? = typed.name.trim().ifEmpty { null }
    }
}
