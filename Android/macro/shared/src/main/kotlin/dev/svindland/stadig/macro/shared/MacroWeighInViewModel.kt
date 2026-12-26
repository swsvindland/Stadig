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

/** What's done to a weigh-in that's kept is about that one, and the next thing done to it settles one that failed. */
private data class ReadingOf(
    val id: String,
)

/** What a weigh-in is called, of its weight and when it was. The screen has the words for it. */
typealias MacroWeighInName = (weight: MacroWeight, dateMillis: Long) -> String

/** What the sheet said as Save was pressed. That's what's saved, whenever it gets to Swift: tried again the next morning it's this morning's. */
private data class PressedOn(
    val text: String?,
    val unit: String,
    val dateMillis: Long,
)

/** One opening of the sheet, the [nth] of this screen's, for the weigh-in that has the id [record]. It's what that one's save is about. */
private class WeighInOpening(
    val record: String,
    val nth: Int,
) {
    lateinit var sheet: MacroSheet<WeighInAsk, MacroWeighInDraft, MacroWeighInShown>

    /** For what's said of it if it can't be saved: there can be another day's that couldn't either. */
    var named: MacroWeighInName? = null

    var pressed: PressedOn? = null
        private set

    /** What one that was [pressed] is called, with the [text] it goes with. */
    fun name(
        pressed: PressedOn,
        text: String? = pressed.text,
    ): String? = named?.invoke(MacroWeight(text.orEmpty(), pressed.unit), pressed.dateMillis)

    /** Save is pressed on what the sheet has [shown]. */
    fun press(shown: MacroWeighInShown?) {
        val comesTo = shown?.comesTo ?: return
        pressed = PressedOn(shown.draft.text, comesTo.unit, shown.draft.pickedMillis ?: comesTo.dateMillis)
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
        val pressed: PressedOn,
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
        val opening = WeighInOpening(record, openings)
        opening.sheet =
            MacroSheet(
                sheets,
                opening,
                name = { opening.pressed?.let(opening::name) },
                SheetCalls(
                    ask = { ask(it, opening) },
                    draft = MacroWeighInShown::draft,
                    with = { screen, draft -> screen.copy(draft = draft) },
                    done = MacroWeighInShown::isIn,
                    show = { WeighInAsk.Show(it) },
                    about = { opening },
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
                val pressed = what.pressed
                // The steps that were waiting then are in it. Read in another unit they're from another weight, or the same digits.
                val isStillOfThat = draft.unit == null || draft.unit == pressed.unit
                val save =
                    MacroWeighInSave(
                        what.action,
                        MacroWeighIns.SAVE,
                        opening.record,
                        draft.day,
                        if (isStillOfThat) draft.text else pressed.text,
                        pressed.dateMillis,
                        pressed.unit,
                        id = null,
                    )
                opening.sheet.isCalled(opening.name(pressed, save.text))
                val answer = model.saveWeighIn(save, opening)
                opening.sheet
                    .outcome(answer) { MacroWeighInShown(draft, shown.value?.screen?.comesTo, isIn = true) }
                    .also { if (it is BridgeResult.Ok) letGoOfTheEarlier(opening, pressed) }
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
     * [saved] is in as it was [pressed], so nobody wants what an earlier opening couldn't save for the same day: tried again it would be a
     * second, of a weight they've entered since. Which day that is goes by the two weigh-ins, whenever they were entered. Another day's is
     * still all there is of that day.
     */
    private fun letGoOfTheEarlier(
        saved: WeighInOpening,
        pressed: PressedOn,
    ) = model.letGo { problem ->
        val other = problem.about as? WeighInOpening
        val then = other?.pressed
        then != null && other.nth < saved.nth && model.areOnOneDay(then.dateMillis, pressed.dateMillis)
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

    /**
     * Saves what the sheet shows, at the moment and in the unit it shows, as iOS does: open since seven, it's a weigh-in at seven. [named]
     * is for what's said if that fails.
     */
    fun save(named: MacroWeighInName) {
        val opening = open ?: return
        if (shown.value?.screen?.comesTo == null) return
        opening.named = named
        opening.sheet.finish(MacroDoing.SAVE, press = { opening.press(shown.value?.screen) }) { draft, action ->
            WeighInAsk.Save(draft, checkNotNull(opening.pressed), action)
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

    /** Try again, for the sheet's own [problem]. A save goes as the sheet is by now, and is [named] by that. */
    fun tryAgain(
        problem: MacroProblem,
        named: MacroWeighInName,
    ) {
        val opening = open ?: return model.tryAgain(problem)
        opening.named = named
        opening.sheet.tryAgain(problem)
    }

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
