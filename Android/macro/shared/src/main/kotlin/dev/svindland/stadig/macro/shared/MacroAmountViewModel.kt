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

/** The food whose amount is open, and what the page that opened it asked for. */
@Serializable
data class MacroAmountSheet(
    /** The food that's logged ([MacroFoodRow.id]), or the food of [meal]; null for one to log. */
    val entry: String?,
    /** The saved meal [entry] is a food of: its amount there is what's set, from now on. */
    val meal: String?,
    /** The catalog's food to log; null for one that's logged. */
    val food: String?,
    /** What the page calls it. */
    val name: String,
    /** How a food to log was found, as [MacroAmountSave.source] has it. */
    val source: String?,
    /** The day a food to log is for; null is today. */
    val day: String?,
    /** When it was eaten, if a time was picked before the sheet opened. */
    val toMillis: Long?,
    /** The id a food to log will have ([MacroAmountSave.record]). */
    val record: String?,
    /** What a save of it is about ([MacroAmountViewModel.openFood]). */
    val about: AmountOf,
)

/**
 * What a save from an amount's sheet is about: the food logged, or in a saved [meal], or for one to log the catalog's food with the day and
 * the time it's for.
 * Those are the same each time the sheet is opened for it, so a food that's logged from the second is the end of what the first couldn't
 * log, and trying that again can't log another. Someone who means the same food twice in one meal, the first of which failed, finds one.
 */
@Serializable
data class AmountOf(
    val food: String,
    val meal: String?,
    val day: String?,
    val toMillis: Long?,
)

/** What the amount's sheet has: Swift's answer, and the time picked on it. */
@Serializable
data class MacroAmountShown(
    /** Null when the food has gone. */
    val amount: MacroAmount?,
    /** The day it's logged on, for one to log; null is today. */
    val day: String?,
    /** When it was eaten, if the person has picked a time; null keeps the food's own, or is now for one to log. */
    val toMillis: Long?,
    /** Whether it's saved, logged or deleted. */
    val isIn: Boolean,
    /**
     * Something else has changed the food since the sheet opened, so what was set on it is lost, and [amount] is of the food as it is now.
     * The sheet says so until the person sets another.
     */
    val hasChanged: Boolean,
)

/** What a change on the sheet is made to. */
private data class AmountDraft(
    val state: MacroAmountState?,
    val day: String?,
    val toMillis: Long?,
    val hasChanged: Boolean = false,
    /** Whether the amount is another than it opened at. */
    val isAnother: Boolean = false,
) {
    /** Whether anything was set here. The day and the time that a food to log goes to are its page's. */
    fun isSetOn(sheet: MacroAmountSheet) = isAnother || (sheet.food == null && toMillis != sheet.toMillis)
}

/** The day and the time that a food goes to. */
private data class LogsAt(
    val day: String?,
    val toMillis: Long?,
)

private sealed interface AmountAsk {
    data class Show(
        val draft: AmountDraft,
        val key: MacroAmountKey?,
    ) : AmountAsk

    data class Save(
        val draft: AmountDraft,
        val action: String,
        /** What's done with it once it's in, for [MacroAmountViewModel.take]. */
        val taken: (() -> Unit)?,
    ) : AmountAsk

    data class Delete(
        val action: String,
    ) : AmountAsk
}

/**
 * A food's amount: of one that's logged, to change it, its time or both, or to delete it; of one in a saved meal; and of one to log. Every
 * number is Swift's: a key, a chip and the ruler are sent in the order they're pressed, each with what the one before came to, and Save
 * goes after them. So 1, 5, 0 and Save is 150 however slow Swift is.
 *
 * The sheet closes once what it was opened for is in, or its food has gone. What failed leaves it as it is, with what was entered.
 */
class MacroAmountViewModel(
    private val model: MacroAppModel,
    private val handle: SavedStateHandle,
) : ViewModel() {
    private val opened = MutableStateFlow<MacroAmountSheet?>(null)
    private val shown = MutableStateFlow<MacroSheetState<MacroAmountShown>?>(null)
    private val sheets = MacroSheets(model, viewModelScope)
    private var open: MacroSheet<AmountAsk, AmountDraft, MacroAmountShown>? = null

    /** What its page last said a food to log goes to ([logAt]). A change that takes it there can wait behind what Swift lets go of. */
    private var logsAt: LogsAt? = null

    /** The food whose sheet is open, the way down included; null for none. */
    val sheet: StateFlow<MacroAmountSheet?> = opened.asStateFlow()

    /** What the sheet shows; null while none is open. */
    val state: StateFlow<MacroSheetState<MacroAmountShown>?> = shown.asStateFlow()

    init {
        handle.read<MacroAmountSheet>(SHEET)?.let { start(it, handle.read<MacroAmountShown>(SHOWN)) }
        // A food can be deleted or moved behind the sheet: by an Undo, or from another device.
        viewModelScope.launch { model.moves().collect { open?.ask() } }
    }

    /** Opens the amount of a food that's logged. Nothing happens while a sheet is open: that's the second of two taps. */
    fun openLogged(row: MacroFoodRow) =
        open(
            MacroAmountSheet(
                entry = row.id,
                meal = null,
                food = null,
                name = row.fullName,
                source = null,
                day = null,
                toMillis = null,
                record = null,
                about = AmountOf(row.id, meal = null, day = null, toMillis = null),
            ),
        )

    /** Opens the amount of a food of the saved [meal], which has it at that amount from then on. */
    fun openInMeal(
        row: MacroFoodRow,
        meal: String,
    ) = open(
        MacroAmountSheet(
            entry = row.id,
            meal,
            food = null,
            name = row.fullName,
            source = null,
            day = null,
            toMillis = null,
            record = null,
            about = AmountOf(row.id, meal, day = null, toMillis = null),
        ),
    )

    /**
     * Opens the amount of a food to log, by its id in the catalog, on [day], or today without one, at [toMillis] if a time was picked.
     * [source] is how it was found. Once it's logged, by Add or by trying that again after the sheet has gone, [whenIn] is called.
     */
    fun openFood(
        food: String,
        name: String,
        source: String,
        day: String?,
        toMillis: Long?,
        whenIn: () -> Unit = {},
    ) = open(
        MacroAmountSheet(
            entry = null,
            meal = null,
            food,
            name,
            source,
            day,
            toMillis,
            record = newID(),
            about = toLog(food, LogsAt(day, toMillis)),
        ),
        whenIn,
    )

    /** What logging [food] is about. Today by its date: tomorrow the same food is another day's. */
    private fun toLog(
        food: String,
        at: LogsAt,
    ) = AmountOf(
        food,
        meal = null,
        at.day ?: (model.state.value as? MacroAppState.Ready)?.status?.today,
        at.toMillis,
    )

    private fun open(
        sheet: MacroAmountSheet,
        whenIn: () -> Unit = {},
    ) {
        if (open != null) return
        handle.write(SHEET, sheet)
        start(sheet, before = null, whenIn)
    }

    private fun start(
        sheet: MacroAmountSheet,
        before: MacroAmountShown?,
        whenIn: () -> Unit = {},
    ) {
        opened.value = sheet
        logsAt = null
        lateinit var opening: MacroSheet<AmountAsk, AmountDraft, MacroAmountShown>
        opening =
            MacroSheet(
                sheets,
                sheet.about,
                name = { sheet.name },
                SheetCalls(
                    ask = { ask(it, sheet, opening, whenIn) },
                    draft = {
                        AmountDraft(
                            it.amount?.state,
                            it.day,
                            it.toMillis,
                            it.hasChanged,
                            it.amount?.changed == true,
                        )
                    },
                    with = {
                        screen,
                        draft,
                        ->
                        screen.copy(day = draft.day, toMillis = draft.toMillis, hasChanged = draft.hasChanged)
                    },
                    done = MacroAmountShown::isIn,
                    show = { AmountAsk.Show(it, key = null) },
                    about = { opening.about },
                ),
                opening = AmountAsk.Show(AmountDraft(state = null, sheet.day, sheet.toMillis), key = null),
                before,
                isGone = { it.amount == null },
                show = { show(it) },
            )
        open = opening
        opening.open()
    }

    private fun show(state: MacroSheetState<MacroAmountShown>) {
        val before = shown.value?.screen
        val screen = state.screen
        // A food that has gone is still on the sheet as that goes down.
        shown.value = if (state.done && screen?.amount == null) state.copy(screen = before) else state
        if (state.done) {
            forget()
        } else if (screen != null) {
            handle.write(SHOWN, screen)
        }
    }

    private suspend fun ask(
        what: AmountAsk,
        sheet: MacroAmountSheet,
        opening: MacroSheet<AmountAsk, AmountDraft, MacroAmountShown>,
        whenIn: () -> Unit,
    ): BridgeResult<MacroAmountShown> =
        when (what) {
            is AmountAsk.Show -> {
                show(what.draft, what.key, sheet, opening)
            }

            is AmountAsk.Save -> {
                if (what.taken != null && !what.draft.isSetOn(sheet)) {
                    what.taken()
                    BridgeResult.Ok(done())
                } else {
                    val answer = save(what, sheet, opening.about)
                    asItIsNow(answer, sheet, what.draft, opening)
                        ?: opening.outcome(answer) { done().also { whenIn() } }.also {
                            // Closed meanwhile, or tried again from the page, it's only saved: nobody waits for the food to be picked out then.
                            if (it is BridgeResult.Ok && opening.isOpen) what.taken?.invoke()
                        }
                }
            }

            is AmountAsk.Delete -> {
                val food = MacroFoodsRequest(what.action, listOfNotNull(sheet.entry))
                opening.outcome(model.deleteFood(food, opening.about), ::done)
            }
        }

    private suspend fun show(
        draft: AmountDraft,
        key: MacroAmountKey?,
        sheet: MacroAmountSheet,
        opening: MacroSheet<AmountAsk, AmountDraft, MacroAmountShown>,
    ): BridgeResult<MacroAmountShown> =
        when (val answer = model.amount(MacroAmountRequest(sheet.entry, sheet.food, sheet.meal, draft.state, key))) {
            is BridgeResult.Ok -> {
                val now = answer.value.amount
                BridgeResult.Ok(
                    if (!answer.value.letGo) {
                        MacroAmountShown(now, draft.day, draft.toMillis, isIn = false, draft.hasChanged)
                    } else if (opening.isOpen) {
                        val isSet = draft.isSetOn(sheet) || key != null
                        val pressed = opening.letGoOfTheRest()
                        // With nothing set on it there's nothing lost, and the sheet only shows what's there now.
                        opened(now, sheet, draft, hasChanged = draft.hasChanged || isSet || pressed)
                    } else {
                        // Nobody sees what's there now. A save that was asked for goes with what was set on the food as it was, which Swift
                        // refuses and the root says, and a delete goes too.
                        val asSet = now?.copy(state = draft.state ?: now.state)
                        MacroAmountShown(asSet, draft.day, draft.toMillis, isIn = false, draft.hasChanged)
                    },
                )
            }

            is BridgeResult.Failed -> {
                answer
            }
        }

    /**
     * The food as it is now, in the place of what was set on it as it was: one that's logged at its own time, and one to log at its page's by
     * now ([logsAt]), or at the [draft]'s while that has said none. Midnight may have moved it since it was opened.
     */
    private fun opened(
        amount: MacroAmount?,
        sheet: MacroAmountSheet,
        draft: AmountDraft,
        hasChanged: Boolean,
    ) = if (sheet.food != null) {
        val at = logsAt ?: LogsAt(draft.day, draft.toMillis)
        MacroAmountShown(amount, at.day, at.toMillis, isIn = false, hasChanged)
    } else {
        MacroAmountShown(amount, sheet.day, sheet.toMillis, isIn = false, hasChanged)
    }

    private fun done() = MacroAmountShown(amount = null, day = null, toMillis = null, isIn = true, hasChanged = false)

    /**
     * The food as it is now, when the save [answered] that something else has changed it, for the sheet to go on with. Null for any other
     * answer, and when there's nothing to go on with: the food has gone, or the sheet has. Then it's said as a save that failed.
     *
     * What was set on a food to log stays: only its numbers are others, and Save is of those once they're shown.
     */
    private suspend fun asItIsNow(
        answered: BridgeResult<MacroReceipt>,
        sheet: MacroAmountSheet,
        draft: AmountDraft,
        opening: MacroSheet<AmountAsk, AmountDraft, MacroAmountShown>,
    ): BridgeResult<MacroAmountShown>? {
        if ((answered as? BridgeResult.Ok)?.value?.kind != MacroReceipts.TOO_LATE || !opening.isOpen) return null
        val set = draft.state.takeIf { sheet.food != null }
        val now = model.amount(MacroAmountRequest(sheet.entry, sheet.food, sheet.meal, set, key = null))
        if (now !is BridgeResult.Ok) return null
        if (now.value.amount == null) opening.goes()
        if (!opening.isOpen) return null
        opening.letGoOfTheRest()
        return BridgeResult.Ok(opened(now.value.amount, sheet, draft, hasChanged = true))
    }

    private suspend fun save(
        what: AmountAsk.Save,
        sheet: MacroAmountSheet,
        about: Any,
    ): BridgeResult<MacroReceipt> {
        val amount = MacroAmountRequest(sheet.entry, sheet.food, sheet.meal, what.draft.state, key = null)
        if (sheet.meal != null) return model.replaceInMeal(what.action, sheet.meal, amount, about)
        val save =
            MacroAmountSave(what.action, amount, sheet.record, what.draft.toMillis, what.draft.day, sheet.source)
        return model.saveAmount(save, about)
    }

    /** A key of the keypad, one of [MacroAmountKeys]. Each counts, however fast they come: 5 and 5 is 55. */
    fun press(
        kind: String,
        value: String? = null,
    ) = send(MacroAmountKey(kind, value, number = null))

    /** One of the chips of half to twice the usual amount. */
    fun choose(choice: MacroAmountChoice) = send(MacroAmountKey(MacroAmountKeys.CHOOSE, value = null, choice.value))

    /** A place on the ruler. While a finger goes along it only the last one waits for Swift. */
    fun slide(place: Double) =
        send(MacroAmountKey(MacroAmountKeys.RULER, value = null, place), replaces = MacroAmountKeys.RULER)

    private fun send(
        key: MacroAmountKey,
        replaces: Any? = null,
    ) {
        open?.change({ it.copy(hasChanged = false) }, replaces) { AmountAsk.Show(it, key) }
    }

    /** When it was eaten, which can be later than now: food planned. */
    fun setTime(millis: Long) {
        open?.change({ it.copy(toMillis = millis, hasChanged = false) }) { AmountAsk.Show(it, key = null) }
    }

    /**
     * The day and the time that a food to log goes to are others by now, as at midnight: they're those of the page it was opened from when it's
     * added, and not when it was opened.
     */
    fun logAt(
        day: String?,
        toMillis: Long?,
    ) {
        if (opened.value?.food == null) return
        logsAt = LogsAt(day, toMillis)
        val screen = shown.value?.screen ?: return
        if (screen.day == day && screen.toMillis == toMillis) return
        open?.change({ it.copy(day = day, toMillis = toMillis) }) { AmountAsk.Show(it, key = null) }
    }

    /** Save, or Add for a food to log. */
    fun save() {
        open?.finish(
            MacroDoing.SAVE,
            press = ::isByNow,
        ) { draft, action -> AmountAsk.Save(draft, action, taken = null) }
    }

    /** A food to log is about the day and the time that its page has as it's added: midnight may have come since it was opened. */
    private fun isByNow() {
        val sheet = opened.value ?: return
        if (sheet.food != null) open?.isNowAbout(toLog(sheet.food, logsAt ?: LogsAt(sheet.day, sheet.toMillis)))
    }

    /**
     * Move or Copy, which are the page's: it's told of a food that's logged by [taken], once what was set here is saved, since the food goes
     * as it stands on the sheet. What can't be saved stays here, and isn't taken.
     */
    fun take(taken: (food: String) -> Unit) {
        val food = opened.value?.takeIf { it.meal == null }?.entry ?: return
        open?.finish(MacroDoing.SAVE) { draft, action -> AmountAsk.Save(draft, action, taken = { taken(food) }) }
    }

    /** Takes a food that's logged out of the log. One of a saved meal is taken out on the meal's page. */
    fun delete() {
        val sheet = opened.value
        if (sheet?.entry == null || sheet.meal != null) return
        open?.finish(MacroDoing.DELETE) { _, action -> AmountAsk.Delete(action) }
    }

    fun tryAgain(problem: MacroProblem) = open?.tryAgain(problem) ?: model.tryAgain(problem)

    /** With the keys that couldn't be read: the sheet doesn't show them, so the next one isn't pressed on top of them. */
    fun dismiss(problem: MacroProblem) {
        open?.letGoOfWaiting()
        model.dismiss(problem)
    }

    /** The sheet was closed, or has gone down by itself. */
    fun close() {
        open?.close()
        open = null
        opened.value = null
        shown.value = null
        forget()
    }

    /** A new process doesn't open it again. */
    private fun forget() {
        handle.remove<String>(SHEET)
        handle.remove<String>(SHOWN)
    }

    override fun onCleared() = sheets.cleared()

    private companion object {
        const val SHEET = "amount.sheet"
        const val SHOWN = "amount.shown"
    }
}
