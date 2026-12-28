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

/** What a life mode's sheet has, and whether it's in. */
@Serializable
data class MacroLifeShown(
    /** Null when the period has gone. */
    val screen: MacroLifeScreen?,
    val isIn: Boolean = false,
)

/** One opening of the sheet: on the period with this [id], or on a new one of a [choice]. */
@Serializable
private data class LifeOpened(
    val id: String?,
    val choice: String?,
    /** What it's known by until it's saved: a new one's id is Swift's, which only its first answer has. */
    val key: String,
)

/** What's saved of a life mode is about that one, and the next thing done to it settles one that failed. */
private data class ChangingLife(
    val key: String,
)

private sealed interface LifeAsk {
    /** The sheet as it opens. */
    data class Open(
        val on: LifeOpened,
    ) : LifeAsk

    /** The sheet with its [draft], whose date that was just picked is [moved]. */
    data class Show(
        val draft: MacroLifeDraft,
        val moved: String? = null,
    ) : LifeAsk

    data class Save(
        val draft: MacroLifeDraft,
        val kind: String,
        val action: String,
    ) : LifeAsk
}

/**
 * Time away, an illness or a crunch, started or changed on Plan. How its dates follow each other, and whether it can be saved or ended,
 * are Swift's; so is the id of a new one, made as the sheet opens, so that one saved twice is one.
 */
class MacroLifeModeViewModel(
    private val model: MacroAppModel,
    private val handle: SavedStateHandle,
) : ViewModel() {
    private val shown = MutableStateFlow<MacroSheetState<MacroLifeShown>?>(null)
    private val sheets = MacroSheets(model, viewModelScope)
    private var open: MacroSheet<LifeAsk, MacroLifeDraft?, MacroLifeShown>? = null

    /** What the sheet shows; null while it isn't open. */
    val state: StateFlow<MacroSheetState<MacroLifeShown>?> = shown.asStateFlow()

    init {
        handle.read<LifeOpened>(OPENED)?.let { start(it, handle.read<MacroLifeShown>(SHOWN)) }
        // It may have been deleted, or be another day, on which one that was ahead has begun.
        viewModelScope.launch { model.moves().collect { open?.ask() } }
    }

    /** Opens it on the period with this [id]. Nothing happens while one is open. */
    fun open(id: String) = open(LifeOpened(id, choice = null, key = id))

    /** Opens it on a new one, a [choice] of [MacroLifeChoices], which nothing keeps until it's saved. */
    fun begin(choice: String) = open(LifeOpened(id = null, choice, key = newID()))

    private fun open(on: LifeOpened) {
        if (open != null) return
        handle.write(OPENED, on)
        start(on, before = null)
    }

    private fun start(
        on: LifeOpened,
        before: MacroLifeShown?,
    ) {
        val about = ChangingLife(on.key)
        val show = { draft: MacroLifeDraft? -> draft?.let { LifeAsk.Show(it) } ?: LifeAsk.Open(on) }
        var last = before?.screen
        lateinit var opening: MacroSheet<LifeAsk, MacroLifeDraft?, MacroLifeShown>
        opening =
            MacroSheet(
                sheets,
                about,
                name = { null },
                SheetCalls(
                    ask = { what ->
                        ask(what, about, last, opening).also {
                            last = (it as? BridgeResult.Ok)?.value?.screen ?: last
                        }
                    },
                    draft = { it.screen?.draft },
                    with = { shown, draft -> shown.with(draft) },
                    done = MacroLifeShown::isIn,
                    show = show,
                    about = { about },
                ),
                opening = show(before?.screen?.draft),
                before,
                isGone = { it.screen == null && !it.isIn },
                show = ::show,
            )
        open = opening
        opening.open()
    }

    /** With a change on its way to Swift: the picker shows the day that was picked at once. */
    private fun MacroLifeShown.with(draft: MacroLifeDraft?): MacroLifeShown =
        if (draft == null || screen == null) {
            this
        } else {
            copy(screen = screen.copy(draft = draft, until = draft.end ?: screen.until))
        }

    private fun show(state: MacroSheetState<MacroLifeShown>) {
        val before = shown.value?.screen
        val screen = state.screen
        // A period that has gone is still on the sheet as that goes down.
        shown.value = if (state.done && screen?.screen == null) state.copy(screen = before) else state
        if (state.done) {
            forget()
        } else if (screen != null) {
            handle.write(SHOWN, screen)
        }
    }

    private suspend fun ask(
        what: LifeAsk,
        about: ChangingLife,
        last: MacroLifeScreen?,
        opening: MacroSheet<LifeAsk, MacroLifeDraft?, MacroLifeShown>,
    ): BridgeResult<MacroLifeShown> =
        when (what) {
            is LifeAsk.Open -> {
                read(MacroLifeRequest(what.on.id, what.on.choice, draft = null, moved = null), asSet = null, opening)
            }

            is LifeAsk.Show -> {
                val request = MacroLifeRequest(id = null, choice = null, what.draft, what.moved)
                read(request, asSet = last?.copy(draft = what.draft), opening)
            }

            is LifeAsk.Save -> {
                opening.planOutcome(model.saveLifeMode(MacroLifeSave(what.action, what.kind, what.draft), about)) {
                    MacroLifeShown(shown.value?.screen?.screen, isIn = true)
                }
            }
        }

    /** [asSet] is the period as it was, with the dates that are asked about. */
    private suspend fun read(
        request: MacroLifeRequest,
        asSet: MacroLifeScreen?,
        opening: MacroSheet<LifeAsk, MacroLifeDraft?, MacroLifeShown>,
    ): BridgeResult<MacroLifeShown> =
        when (val answer = model.lifeMode(request)) {
            is BridgeResult.Ok -> {
                val screen = answer.value.screen
                // It has gone, and the sheet goes with it, and with that what was pressed meanwhile: there's nothing left to do it to. Closed
                // already, a save that was asked for goes with what was set, to which Swift has nothing to do either: let go of here, a Try
                // again of it on the page would never be answered.
                if (screen == null && opening.isOpen) opening.letGoOfTheRest()
                BridgeResult.Ok(MacroLifeShown(screen ?: asSet.takeIf { !opening.isOpen }))
            }

            is BridgeResult.Failed -> {
                answer
            }
        }

    /** Moves the first day. An end it passes goes along, which is Swift's to say. */
    fun moveStart(day: String) = move(MacroLifeDates.START) { it.copy(start = day) }

    fun moveEnd(day: String) = move(MacroLifeDates.END) { it.copy(end = day) }

    private fun move(
        date: String,
        change: (MacroLifeDraft) -> MacroLifeDraft,
    ) {
        open?.change(
            { it?.let(change) },
            replaces = date,
        ) { LifeAsk.Show(checkNotNull(it) { "It has no dates yet" }, date) }
    }

    /** "Until it's better", or until a day. */
    fun setOpenEnded(on: Boolean) {
        open?.change({ it?.copy(openEnded = on) }) { LifeAsk.Show(checkNotNull(it) { "It has no dates yet" }) }
    }

    fun save() = finish(MacroLifeSaves.SAVE)

    /** Today is its last day. */
    fun endToday() = finish(MacroLifeSaves.END_TODAY)

    fun delete() = finish(MacroLifeSaves.DELETE)

    private fun finish(kind: String) {
        if (shown.value?.screen?.screen == null) return
        val doing = if (kind == MacroLifeSaves.DELETE) MacroDoing.DELETE else MacroDoing.CHANGE
        open?.finish(doing) { draft, action ->
            LifeAsk.Save(checkNotNull(draft) { "It has nothing to save" }, kind, action)
        }
    }

    fun tryAgain(problem: MacroProblem) = open?.tryAgain(problem) ?: model.tryAgain(problem)

    /** A date that couldn't be read is asked for again. */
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
        handle.remove<String>(OPENED)
        handle.remove<String>(SHOWN)
    }

    override fun onCleared() = sheets.cleared()

    private companion object {
        const val OPENED = "lifeMode.opened"
        const val SHOWN = "lifeMode.shown"
    }
}
