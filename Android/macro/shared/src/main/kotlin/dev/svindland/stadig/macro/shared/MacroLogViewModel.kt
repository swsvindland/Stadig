package dev.svindland.stadig.macro.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import java.time.LocalDate
import java.util.UUID

/** What the Log tab shows. [screen] and [problem] are one answer's, so a day never stands with another's failure. */
data class MacroLogState(
    /** The day chosen, "2026-12-13"; null is today, whichever day that is by now. */
    val day: String?,
    /**
     * The day as Swift last sent it. For a moment after another is chosen it's still the one before, so all of the page under the
     * strip is drawn from it. Null before the first answer, and when the day chosen couldn't be read.
     */
    val screen: MacroLogDay?,
    /** The strip of days over it, as Swift last sent it: there whatever comes of the day under it. Null before the first answer. */
    val strip: MacroLogStrip?,
    /** What came of the newest ask, when it failed. [screen] is that day as it was before, and [MacroLogViewModel.retry] asks again. */
    val problem: BridgeProblem?,
    /** Whether the list has yet to be opened at [MacroLogDay.opening]: once for each day, and when today is asked for again. */
    val opens: Boolean,
    /**
     * The foods being deleted: from which revision of the log each is gone, which none is ([Long.MAX_VALUE]) until that's known. A
     * delete that failed has its foods taken out again.
     */
    val deleted: Map<String, Long> = emptyMap(),
    /** The foods picked out to go elsewhere. */
    val selection: MacroSelection = MacroSelection(),
    /** The food that was picked out from its amount, where it may have been given a time on another day, until it's let go of. */
    private val fromItsAmount: String? = null,
    /**
     * How many moves and copies have been tapped, and not how many are answered: a tap can come before what's drawn has heard of an answer. A
     * copy leaves everything where it was, and the second of two taps would be another.
     */
    val placed: Int = 0,
    /** The [MacroDayItem.id]s of cards that go by another than their own ([key]). */
    private val cards: Map<String, String> = emptyMap(),
) {
    /**
     * Where the composer under the page logs, null for today: the day that's on the page, and not yet the one chosen while that's being
     * read. Its field says which day it is, by what Swift says of it.
     */
    val logsTo: String? get() = if (screen == null) day else screen.day.takeIf { it != screen.today }

    /**
     * What the page tells the pieces of [screen] apart by. A card's id is its first food's, and another once that has gone or one is
     * eaten before it. It's the same card all the while, and keeps its place and the finger that's on it.
     */
    fun key(item: MacroDayItem): String = cards[item.id] ?: item.id

    /**
     * This with [next] on the page, its cards known by what they were for as long as one of their foods is left. One that's there under
     * its own id is that card, whichever of its foods an earlier one has now.
     *
     * A food that was on this day and isn't any more is no longer picked out, but for one picked out from its amount: its time is of
     * another day now, as it was set there.
     */
    internal fun with(next: MacroLogDay): MacroLogState {
        val known = HashMap<String, String>()
        for (item in screen?.items.orEmpty()) {
            for (food in item.meal?.foods.orEmpty()) known[food.id] = key(item)
        }
        val taken = HashSet<String>()
        val keys = HashMap<String, String>()
        val before =
            screen
                ?.items
                .orEmpty()
                .filter { it.meal != null }
                .associate { it.id to key(it) }
        for (item in next.items) before[item.id]?.takeIf(taken::add)?.let { keys[item.id] = it }
        for (item in next.items) {
            if (item.id in keys) continue
            val was =
                item.meal
                    ?.foods
                    .orEmpty()
                    .mapNotNull { known[it.id] }
                    .firstOrNull(taken::add)
            if (was != null) keys[item.id] = was
        }
        for (item in next.items) {
            if (item.id in keys) continue
            // Its first food was another card's, and that has its id still.
            var key = item.id
            while (!taken.add(key)) key += "'"
            keys[item.id] = key
        }
        val gone = if (screen?.day == next.day) screen.foods().toSet() - next.foods().toSet() else emptySet()
        return copy(
            screen = next,
            cards = keys.filter { (id, key) -> id != key },
            selection = selection.without(gone - setOfNotNull(fromItsAmount)),
        )
    }

    /** This with [selection] picked out. A food from its amount that isn't among them is as any other from then on. */
    internal fun with(selection: MacroSelection): MacroLogState =
        copy(selection = selection, fromItsAmount = fromItsAmount?.takeIf { it in selection.ids })

    /**
     * The day's foods in their order as [going] are deleted, with the first of those in the place of them all: a focus goes on from there. What's
     * on its way out already isn't among them.
     */
    fun rowsAround(going: List<String>): List<String> {
        val foods = screen?.items.orEmpty().flatMap { it.meal?.foods.orEmpty() }
        val first = foods.firstOrNull { it.id in going }
        val stay = foods.filter { it === first || (it.id !in going && !isGoing(it)) }
        return stay.map { if (it === first) going.first() else it.id }
    }

    private fun MacroLogDay.foods() = items.flatMap { it.meal?.foods.orEmpty() }.map { it.id }

    /**
     * Whether [food] is on its way out of the log, though [screen] has it still: that's a day from before it was gone, asked for by
     * something else. In a day from after that it's back in the log, by an Undo.
     */
    fun isGoing(food: MacroFoodRow): Boolean = screen != null && screen.revision < (deleted[food.id] ?: return false)
}

/** The days over the page, to choose from: a day's own ([MacroLogDay.week]), whichever day it was sent with. */
data class MacroLogStrip(
    val today: String,
    val days: List<MacroStripDay>,
)

/**
 * The Log tab's ViewModel: the day chosen, and what its taps have the model do.
 *
 * It asks Swift for the day only while its page is shown, which is while [state] is collected: at first, when another day or visit
 * is due, and when the model's status moves (a write, the analysis after it, another day), but not when a read finds the same.
 * Each ask has a number, and only the newest one's answer is taken, so none for a day left since is shown.
 *
 * A write goes through [MacroAppModel], which holds what it came to and has the root say it. Nothing here does.
 *
 * The day chosen is in [saved], with the day it was chosen on: today moves on without it, at midnight or with the app ended.
 */
class MacroLogViewModel(
    private val model: MacroAppModel,
    private val saved: SavedStateHandle,
) : ViewModel() {
    private val mutableState =
        MutableStateFlow(
            MacroLogState(
                day = saved[DAY],
                screen = null,
                strip = null,
                problem = null,
                opens = false,
                selection =
                    MacroSelection(
                        saved.get<ArrayList<String>>(SELECTED).orEmpty().toSet(),
                        saved[INTENT] ?: MacroPlaceIntents.MOVE,
                    ),
            ),
        )
    val state: StateFlow<MacroLogState> = mutableState.asStateFlow()

    private val shown get() = mutableState.subscriptionCount.value > 0
    private val status get() = (model.state.value as? MacroAppState.Ready)?.status

    /** What the newest ask was for. */
    private var asked: Asked? = null
    private var newest = 0

    /** The visit [MacroLogState.screen] was asked for with: its chips are Swift's by that one. */
    private var visit = 0

    /**
     * The tab has been left, and its page hasn't gone yet or been shown afresh. What's asked for meanwhile would be the next visit's,
     * and its Now row the one of this hour when the person comes back.
     */
    private var left = false

    /** The next answer opens the list again, though its day is the one shown. */
    private var opensAgain = false

    /**
     * Whether something is half done for the day on screen: a sheet is open, or foods are picked. The page says so. It's saved as
     * those are, since the app can come back to them in another process, and hears that before the page is there to say it again.
     */
    var midway: Boolean
        get() = saved.get<Boolean>(MIDWAY) ?: false
        set(value) {
            saved[MIDWAY] = value
        }

    init {
        viewModelScope.launch {
            combine(model.state, mutableState.subscriptionCount.map { it > 0 }) { _, shown -> shown }.collect { shown ->
                if (!shown) left = false
                follow()
            }
        }
    }

    /** Has the day be right for the status there is, and asks for it if the page is shown and hasn't. */
    private fun follow() {
        val status = status ?: return
        val chosenOn = saved.get<String>(TODAY)
        saved[TODAY] = status.today
        if (chosenOn != null && chosenOn != status.today) choose(null)
        if (asked != Asked(request(), status)) ask()
    }

    private fun request() = MacroLogRequest(mutableState.value.day, model.logVisit)

    /** A day of the strip or the calendar. */
    fun show(day: String) {
        if (day == status?.today) return showToday()
        if (day == mutableState.value.day) return
        left = false
        choose(day)
        ask()
    }

    /** Today, opened at the hour it is, even when it's today that is shown. */
    fun showToday() {
        opensAgain = true
        left = false
        choose(null)
        ask()
    }

    /** Asks again after a failure, which there is only on a page that hasn't been left: [leave] clears it. */
    fun retry() = ask()

    /** The page has opened the list for [day], a [MacroLogDay.day]. */
    fun opened(day: String) = mutableState.update { if (it.screen?.day == day) it.copy(opens = false) else it }

    /**
     * The Log tab has been left. It's back on today with nothing picked out, and the Now row is another visit's. Nothing is asked for as
     * its page fades.
     */
    fun leave() {
        clearSelection()
        model.endLogVisit()
        left = shown
        choose(null, shown = false)
    }

    /**
     * The Log tab has been chosen. Its page asks by itself when it's shown afresh; chosen again while it was still fading, it never
     * went, and only this says so.
     */
    fun arrive() {
        left = false
        follow()
    }

    /**
     * The app has gone to the background: the activity's `ON_STOP`, unless `isChangingConfigurations` says that it's only making its
     * screen again. Not `ProcessLifecycleOwner`'s, which comes some 700 ms later: the state has been saved by then, and [AWAY]
     * wouldn't be in it. The first time is kept, should it be said twice: a while away is counted from there, and from before the
     * process ended if it did.
     */
    fun wentToBackground(nowMillis: Long) {
        if (saved.get<Long>(AWAY) == null) saved[AWAY] = nowMillis
        model.endLogVisit()
    }

    /**
     * The app is in front again (the activity's `ON_START`): after [AWAY_MILLIS] on today, unless something is [midway]. With the
     * clock set back meanwhile it stays on the day, as on iOS.
     */
    fun cameToFront(nowMillis: Long) {
        val since = saved.remove<Long>(AWAY) ?: return
        if (nowMillis - since >= AWAY_MILLIS && !midway) showToday()
    }

    /** Another day is chosen, or today. With nobody looking, what was shown of another goes now, and else with the answer. */
    private fun choose(
        day: String?,
        shown: Boolean = this.shown,
    ) {
        saved[DAY] = day
        // An answer still to come is for the day before this one.
        newest += 1
        asked = null
        val iso = day ?: status?.today
        mutableState.update {
            it.copy(day = day, screen = it.screen?.takeIf { screen -> shown || screen.day == iso }, problem = null)
        }
    }

    private fun ask() {
        val status = status ?: return
        if (!shown || left) return
        val request = request()
        asked = Asked(request, status)
        val mine = ++newest
        viewModelScope.launch {
            val answer = model.logDay(request)
            if (mine != newest) return@launch
            when (answer) {
                is BridgeResult.Ok -> {
                    visit = request.visit
                    mutableState.update {
                        val opens = it.opens || opensAgain || it.screen?.day != answer.value.day
                        val strip = MacroLogStrip(answer.value.today, answer.value.week)
                        it.with(answer.value).copy(day = request.day, strip = strip, problem = null, opens = opens)
                    }
                    save(mutableState.value.selection)
                    opensAgain = false
                }

                is BridgeResult.Failed -> {
                    val iso = request.day ?: status.today
                    mutableState.update {
                        it.copy(screen = it.screen?.takeIf { screen -> screen.day == iso }, problem = answer.problem)
                    }
                }
            }
        }
    }

    /** What an answer is for: another of either is another answer. */
    private data class Asked(
        val request: MacroLogRequest,
        val status: MacroAppStatus,
    )

    // Taps. Each is an action of its own, so another tap logs another.

    /** A food again: now, or on another day that day at this time. */
    fun again(food: MacroFoodRow) = log(MacroAgain.FOOD, food.fullName, listOf(food.id))

    /** A meal's foods again, now. */
    fun repeat(meal: MacroMealCard) = log(MacroAgain.MEAL, meal.title, meal.foods.map { it.id })

    /** What a chip of the Now row offers, now. That a food couldn't be saved is said by its full name, as from its row ([again]). */
    fun log(chip: MacroNowChip) {
        val name = if (chip.kind == MacroNowChips.FOOD) chip.detail ?: chip.name else chip.name
        log(MacroAgain.CHIP, name, listOf(chip.id))
    }

    /** A usual meal, at its time. */
    fun log(usual: MacroUsualMeal) = log(MacroAgain.USUAL, usual.fullName, listOf(usual.id), usual.timeMillis)

    /** Everything a past day has still to catch up. */
    fun log(all: MacroCatchUpAll) = log(MacroAgain.ALL_USUAL, name = null, all.ids)

    /** Marks a past day, or takes the mark back when it's the one it has. */
    fun mark(
        day: MacroDayState,
        choice: MacroChoice,
    ) {
        viewModelScope.launch { model.mark(day, choice) }
    }

    /** Takes a food out of the log. It [isGoing][MacroLogState.isGoing] from now until the page has a day without it. */
    fun delete(food: MacroFoodRow) {
        // Swiped again before its row had heard that it's going.
        if (!state.value.isGoing(food)) delete(food.fullName, listOf(food.id))
    }

    /** The same for a meal's foods. */
    fun delete(meal: MacroMealCard) = delete(meal.title, meal.foods.map { it.id })

    private val records = NewMealRecords(saved)

    /**
     * Saves a meal's foods as one to log again, under [name] as it's typed; a blank one takes the name that's suggested. Saved again after
     * it failed, it's the same meal ([NewMealRecords]).
     */
    fun save(
        meal: MacroMealCard,
        name: String,
    ) = change(
        MacroMealChanges.SAVE,
        meal,
        name.ifBlank { meal.save.suggestedName },
        name = name,
        record = records.of(meal.foods.map { it.id }),
    )

    /** Has the saved meal that these foods are take their amounts. */
    fun update(meal: MacroMealCard) = change(MacroMealChanges.UPDATE, meal, meal.save.name, saved = meal.save.meal)

    private fun change(
        kind: String,
        meal: MacroMealCard,
        said: String?,
        saved: String? = null,
        name: String? = null,
        record: String? = null,
    ) {
        val foods = meal.foods.map { it.id }
        val change =
            MacroMealChange(
                newAction(),
                kind,
                saved,
                record,
                foods,
                name,
                day = null,
                pickedMillis = null,
                amount = null,
            )
        viewModelScope.launch {
            model.changeMeal(change, said) { if (it.canRetry == null) record?.let(records::isIn) }
        }
    }

    /** It's for the day the tap was made on, which is the one shown and not yet another that has been chosen. */
    private fun log(
        kind: String,
        name: String?,
        ids: List<String>,
        toMillis: Long? = null,
    ) {
        val screen = mutableState.value.screen ?: return
        val day = screen.day.takeIf { it != screen.today }
        val request = MacroAgainRequest(newAction(), day, visit, kind, ids, toMillis)
        viewModelScope.launch { model.logAgain(request, name) }
    }

    private fun delete(
        name: String?,
        ids: List<String>,
    ) {
        select { it.without(ids) }
        val request = MacroFoodsRequest(newAction(), ids)
        mutableState.update { it.copy(deleted = it.deleted + ids.associateWith { Long.MAX_VALUE }) }
        viewModelScope.launch {
            val gone =
                when (val answer = model.deleteFoods(request, name)) {
                    is BridgeResult.Ok -> {
                        answer.value
                            .takeIf { it.canRetry == null }
                            ?.status
                            ?.revision
                    }

                    is BridgeResult.Failed -> {
                        null
                    }
                }
            mutableState.update {
                it.copy(deleted = if (gone == null) it.deleted - ids else it.deleted + ids.associateWith { gone })
            }
        }
    }

    // Foods picked out

    /** Whether a move or a copy is out: the second of two taps would copy them twice. */
    private var placing = false

    /** Picks a food out, or lets go of it. */
    fun toggle(food: MacroFoodRow) = select { it.toggled(listOf(food.id)) }

    /** A meal's foods: the rest of them, when only some are picked out. */
    fun toggle(meal: MacroMealCard) = select { it.toggled(meal.foods.map { food -> food.id }) }

    /** One food picked out from its amount, in place of what was, to be moved or copied ([MacroPlaceIntents]). */
    fun pick(
        food: String,
        intent: String,
    ) {
        mutableState.update { it.copy(fromItsAmount = food) }
        select { MacroSelection(setOf(food), intent) }
    }

    /** Copies what it would have moved, or moves it after all. */
    fun switchIntent() = select { it.copy(intent = if (it.moves) MacroPlaceIntents.COPY else MacroPlaceIntents.MOVE) }

    fun clearSelection() = select { MacroSelection() }

    /** Takes what's picked out to a + of the page: the first of them at [toMillis], the others as far after it as they were. */
    fun placeAt(toMillis: Long) = place(toMillis = toMillis)

    /** To now, as a meal just eaten. */
    fun placeNow() = place(now = true)

    fun placeToday() = placeAfter(days = 0)

    fun placeTomorrow() = placeAfter(days = 1)

    /** By today as it is at the tap. */
    private fun placeAfter(days: Long) {
        val today = status?.today ?: return
        placeOn(listOf(LocalDate.parse(today).plusDays(days).toString()))
    }

    /** To [days], each food at its own time of day. */
    fun placeOn(days: List<String>) = place(days = days)

    /** Deletes what's picked out, without asking: the receipt has an Undo. */
    fun deleteSelection() {
        val ids = state.value.selection.ids
        if (ids.isNotEmpty()) delete(nameOf(ids), ids.toList())
    }

    /**
     * A move lets go of what it moved, and keeps what it left where it was. A copy keeps it all, so that the same foods can go to another
     * day next. What failed, or was refused, stays picked out until it's tried again.
     */
    private fun place(
        now: Boolean = false,
        toMillis: Long? = null,
        days: List<String> = emptyList(),
    ) {
        val selection = state.value.selection
        if (selection.isEmpty || placing) return
        placing = true
        mutableState.update { it.copy(placed = it.placed + 1) }
        val request =
            MacroPlaceRequest(newAction(), selection.ids.toList(), selection.intent, now, toMillis, days)
        viewModelScope.launch {
            val _ =
                model.placeFoods(request, nameOf(selection.ids)) { receipt ->
                    val moved = selection.moves && receipt.canRetry == null
                    // None of them is there any more.
                    val gone = receipt.kind == MacroReceipts.TOO_LATE
                    if (moved || gone) select { it.without(selection.ids - receipt.left.orEmpty().toSet()) }
                }
            placing = false
        }
    }

    /** What the one food of [ids] is said by, if it's on the page. Several have no name. */
    private fun nameOf(ids: Set<String>): String? {
        val id = ids.singleOrNull() ?: return null
        return state.value.screen
            ?.items
            .orEmpty()
            .flatMap { it.meal?.foods.orEmpty() }
            .firstOrNull { it.id == id }
            ?.fullName
    }

    private fun select(change: (MacroSelection) -> MacroSelection) {
        mutableState.update { it.with(change(it.selection)) }
        save(mutableState.value.selection)
    }

    private fun save(selection: MacroSelection) {
        saved[SELECTED] = ArrayList(selection.ids)
        saved[INTENT] = selection.intent
    }

    private fun newAction() = UUID.randomUUID().toString()

    private companion object {
        const val DAY = "log.day"
        const val TODAY = "log.today"
        const val AWAY = "log.away"
        const val MIDWAY = "log.midway"
        const val SELECTED = "log.selected"
        const val INTENT = "log.intent"

        /**
         * How long away counts as a new visit: iOS's `awayLimit` (AppModel.swift). It's how the app treats its own comings and
         * goings, on both platforms, and not a rule about food.
         */
        const val AWAY_MILLIS = 10 * 60_000L
    }
}
