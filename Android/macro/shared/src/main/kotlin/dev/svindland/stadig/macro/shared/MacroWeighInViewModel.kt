package dev.svindland.stadig.macro.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SheetCalls
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable

/** What the person has set on the weigh-in's sheet. */
@Serializable
data class MacroWeighInDraft(
    /** The day it's for; null is today. */
    val day: String?,
    /** What's in the field; null until Swift has said what it opens with. */
    val text: String?,
    /** Whether that's as it was typed. Else it's Swift's, with a point for its mark, and the field has the phone's own there. */
    val isTyped: Boolean,
    /** What Swift's is in; null for one that's typed, which is in the unit it's saved with. */
    val unit: String?,
    /** The time picked; null while it's as it was. */
    val pickedMillis: Long?,
)

/** What the weigh-in's sheet has: what's set, and what it comes to. */
@Serializable
data class MacroWeighInShown(
    val draft: MacroWeighInDraft,
    /** Of the draft as far as Swift has read it; null before the first answer. */
    val comesTo: MacroWeighInScreen?,
    val isIn: Boolean,
)

/** What a weigh-in is about: the one its sheet was opened for, as the [nth] of this screen's, while it was [today]. */
private data class WeighInOf(
    val record: String,
    val nth: Int,
    val today: String?,
)

/** What's done to a weigh-in that's kept is about that one, and the next thing done to it settles one that failed. */
private data class ReadingOf(
    val id: String,
)

/**
 * What was beside the [text] as Save was pressed. That's what's saved with it, whenever it gets to Swift: tried again the next morning it's
 * still this morning's.
 */
private data class PressedOn(
    val text: String?,
    val unit: String?,
    val dateMillis: Long?,
)

/** One opening of the sheet. */
private class WeighInOpening(
    val about: WeighInOf,
) {
    lateinit var sheet: MacroSheet<WeighInAsk, MacroWeighInDraft, MacroWeighInShown>

    var pressed: PressedOn? = null
        private set

    /** Save is pressed on what the sheet has [shown]. The same number again is in what it was in, though the unit beside it is another now. */
    fun press(shown: MacroWeighInShown?) {
        val text = shown?.draft?.text
        val unit = pressed?.takeIf { it.text == text }?.unit ?: shown?.comesTo?.unit
        pressed = PressedOn(text, unit, shown?.comesTo?.dateMillis)
    }
}

private sealed interface WeighInAsk {
    val draft: MacroWeighInDraft

    /** The sheet, [nudge] steps up from what's in the field. */
    data class Show(
        override val draft: MacroWeighInDraft,
        val nudge: Int = 0,
    ) : WeighInAsk

    data class Save(
        override val draft: MacroWeighInDraft,
        val pressed: PressedOn?,
        val action: String,
    ) : WeighInAsk
}

/**
 * A weigh-in, ready with the last weight so most mornings it's a nudge and Save, with the last few to ignore or delete. What a weight
 * is, what a step comes to and whether it can be saved are Swift's, asked for with each key and each step.
 *
 * It's the main screen's, and not a page's: whatever page has a way to weigh in opens the same one.
 */
class MacroWeighInViewModel(
    private val model: MacroAppModel,
    private val handle: SavedStateHandle,
) : ViewModel() {
    private val shown = MutableStateFlow<MacroSheetState<MacroWeighInShown>?>(null)
    private val sheets = MacroSheets(model, viewModelScope)
    private var open: WeighInOpening? = null
    private var openings = 0

    /** What the sheet shows; null while it isn't open. */
    val state: StateFlow<MacroSheetState<MacroWeighInShown>?> = shown.asStateFlow()

    /** What couldn't be done to one of the recent ones, for the sheet to say while it's open. */
    val readingProblem: StateFlow<MacroProblem?> =
        problemsOfTheRecent().stateIn(viewModelScope, SharingStarted.Eagerly, null)

    init {
        val record = handle.get<String>(RECORD)
        val before = handle.read<MacroWeighInShown>(SHOWN)
        if (record != null && before != null) start(record, before)
        // One of the recent ones was changed, or it's another day, whose weigh-in is another moment.
        viewModelScope.launch { model.moves().collect { open?.sheet?.ask() } }
    }

    @OptIn(ExperimentalCoroutinesApi::class)
    private fun problemsOfTheRecent(): Flow<MacroProblem?> =
        shown
            .map { sheet ->
                sheet
                    ?.screen
                    ?.comesTo
                    ?.recent
                    .orEmpty()
                    .map { it.id }
            }.distinctUntilChanged()
            .flatMapLatest { ids ->
                if (ids.isEmpty()) return@flatMapLatest flowOf(null)
                combine(ids.map { model.sheetProblem(ReadingOf(it)) }) { all -> all.lastOrNull { it != null } }
            }

    /**
     * Opens it for [day], or for today without one. Today has to be without: with its date in it, a sheet that's open past midnight goes to
     * the morning of the day before, and not to now. Nothing happens while it's open.
     */
    fun open(day: String? = null) {
        if (open != null) return
        val draft = MacroWeighInDraft(day, text = null, isTyped = false, unit = null, pickedMillis = null)
        val record = newID()
        handle[RECORD] = record
        start(record, MacroWeighInShown(draft, comesTo = null, isIn = false))
    }

    private fun start(
        record: String,
        before: MacroWeighInShown,
    ) {
        openings += 1
        val opening = WeighInOpening(WeighInOf(record, openings, model.today))
        opening.sheet =
            MacroSheet(
                sheets,
                opening.about,
                name = { null },
                SheetCalls(
                    ask = { ask(it, opening) },
                    draft = MacroWeighInShown::draft,
                    with = { screen, draft -> screen.copy(draft = draft) },
                    done = MacroWeighInShown::isIn,
                    show = { WeighInAsk.Show(it) },
                    about = { opening.about },
                ),
                opening = WeighInAsk.Show(before.draft),
                before,
                isGone = { false },
                show = ::show,
            )
        open = opening
        opening.sheet.open()
    }

    private fun show(state: MacroSheetState<MacroWeighInShown>) {
        shown.value = state
        val screen = state.screen
        if (state.done) {
            forget()
        } else if (screen != null) {
            handle.write(SHOWN, screen)
        }
    }

    private suspend fun ask(
        what: WeighInAsk,
        opening: WeighInOpening,
    ): BridgeResult<MacroWeighInShown> {
        val draft = what.draft
        return when (what) {
            is WeighInAsk.Show -> {
                when (val answer = read(draft, what.nudge)) {
                    is BridgeResult.Ok -> {
                        val text = answer.value.text
                        val unit = answer.value.unit
                        val read = if (text == null) draft else draft.copy(text = text, isTyped = false, unit = unit)
                        BridgeResult.Ok(MacroWeighInShown(read, answer.value, isIn = false))
                    }

                    is BridgeResult.Failed -> {
                        answer
                    }
                }
            }

            is WeighInAsk.Save -> {
                val save =
                    MacroWeighInSave(
                        what.action,
                        MacroWeighIns.SAVE,
                        opening.about.record,
                        draft.day,
                        draft.text,
                        draft.pickedMillis ?: what.pressed?.dateMillis,
                        draft.unit ?: what.pressed?.unit,
                        id = null,
                    )
                val answer = model.saveWeighIn(save, opening.about)
                opening.sheet
                    .outcome(answer) { MacroWeighInShown(draft, shown.value?.screen?.comesTo, isIn = true) }
                    .also { if (it is BridgeResult.Ok) letGoOfTheEarlier(opening.about) }
            }
        }
    }

    /**
     * What a [nudge] and the rest come to. A number that nobody has typed is Swift's own, from the last weight. Once the unit is another
     * that's another weight, 82.3 lb for 82.3 kg, so it's asked for anew, and a step is from there.
     */
    private suspend fun read(
        draft: MacroWeighInDraft,
        nudge: Int,
    ): BridgeResult<MacroWeighInScreen> {
        val request = MacroWeighInRequest(draft.day, draft.text, nudge, draft.pickedMillis)
        val answer = model.weighIn(request)
        val isInAnother = answer is BridgeResult.Ok && draft.unit != null && draft.unit != answer.value.unit
        return if (isInAnother) model.weighIn(request.copy(text = null)) else answer
    }

    /**
     * [saved] is in, so nobody wants what an earlier opening of the same day couldn't save: tried again it would be a second, of a weight
     * they've entered since. Yesterday's is still all there is of yesterday.
     */
    private fun letGoOfTheEarlier(saved: WeighInOf) =
        model.letGo { problem ->
            val other = problem.about as? WeighInOf
            other != null && other.today == saved.today && other.nth < saved.nth
        }

    /** What's in the field now. Of a run of typing only the last waits for Swift. */
    fun type(text: String) {
        open?.sheet?.change(
            { it.copy(text = text, isTyped = true, unit = null) },
            replaces = TEXT,
        ) { WeighInAsk.Show(it) }
    }

    /** A step up ([by] 1) or down (-1) from what's in the field: 0.1 kg, or 0.2 lb. Each one counts. */
    fun nudge(by: Int) {
        open?.sheet?.change({ it }) { WeighInAsk.Show(it, by) }
    }

    /** When it was. */
    fun pick(millis: Long) {
        open?.sheet?.change({ it.copy(pickedMillis = millis) }, replaces = TIME) { WeighInAsk.Show(it) }
    }

    /** Saves what the sheet shows, at the moment it shows, as iOS does: open since seven, it's a weigh-in at seven. */
    fun save() {
        val opening = open ?: return
        opening.sheet.finish(MacroDoing.SAVE, press = { opening.press(shown.value?.screen) }) { draft, action ->
            WeighInAsk.Save(draft, opening.pressed, action)
        }
    }

    /**
     * Leaves one of the recent ones out of the trend, or has it count again. The sheet stays, with what's set on it. [name] is what it's
     * called if that fails.
     */
    fun ignoreOrUse(
        row: MacroWeighInRow,
        name: String,
    ) {
        val kind = if (row.ignored) MacroWeighIns.USE else MacroWeighIns.IGNORE
        viewModelScope.launch { model.changeReading(kind, row, name) }
    }

    /** Deletes one of the recent ones. It goes with the answer: asked for twice, it's gone already, and nothing comes of it. */
    fun delete(
        row: MacroWeighInRow,
        name: String,
    ) {
        viewModelScope.launch { model.changeReading(MacroWeighIns.DELETE, row, name) }
    }

    /** Try again, for the sheet's own [problem]. */
    fun tryAgain(problem: MacroProblem) = open?.sheet?.tryAgain(problem) ?: model.tryAgain(problem)

    /** The same for a [readingProblem], which has nothing to do with what's set on the sheet. */
    fun tryAgainWithTheReading(problem: MacroProblem) = model.tryAgain(problem)

    fun dismissTheReadings(problem: MacroProblem) = model.dismiss(problem)

    /** What's typed stays in its field, so if it couldn't be read it's asked for again, as on quick add's sheet. */
    fun dismiss(problem: MacroProblem) {
        val isUnread = problem.tap == null || shown.value?.waiting == true
        model.dismiss(problem)
        if (isUnread) open?.sheet?.ask()
    }

    /** The sheet was closed, or has gone down by itself. */
    fun close() {
        open?.sheet?.close()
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
        const val RECORD = "weighIn.record"
        const val SHOWN = "weighIn.shown"
        const val TEXT = "text"
        const val TIME = "time"

        /** The day it is, by Swift's status. */
        val MacroAppModel.today get() = (state.value as? MacroAppState.Ready)?.status?.today

        /** Another tap is another action, and the model says what goes wrong: to the sheet while it's open, and then to the root. */
        suspend fun MacroAppModel.changeReading(
            kind: String,
            row: MacroWeighInRow,
            name: String,
        ): BridgeResult<MacroReceipt> {
            val doing = if (kind == MacroWeighIns.DELETE) MacroDoing.DELETE else MacroDoing.SAVE
            val save =
                MacroWeighInSave(
                    newID(),
                    kind,
                    record = null,
                    day = null,
                    text = null,
                    dateMillis = null,
                    unit = null,
                    id = row.id,
                )
            return saveWeighIn(save, ReadingOf(row.id), MacroTap(doing, name))
        }
    }
}
