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
import java.util.UUID

/** What the Log tab shows. [screen] and [problem] are one answer's, so a day never stands with another's failure. */
data class MacroLogState(
    /** The day chosen, "2026-12-13"; null is today, whichever day that is by now. */
    val day: String?,
    /**
     * The day as Swift last sent it. For a moment after another is chosen it's still the one before, so all of the page but the
     * strip's mark is drawn from it. Null before the first answer, and when the day chosen couldn't be read.
     */
    val screen: MacroLogDay?,
    /** What came of the newest ask, when it failed. [screen] is that day as it was before, and [MacroLogViewModel.retry] asks again. */
    val problem: BridgeProblem?,
    /** Whether the list has yet to be opened at [MacroLogDay.opening]: once for each day, and when today is asked for again. */
    val opens: Boolean,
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
        MutableStateFlow(MacroLogState(day = saved[DAY], screen = null, problem = null, opens = false))
    val state: StateFlow<MacroLogState> = mutableState.asStateFlow()

    private val shown get() = mutableState.subscriptionCount.value > 0
    private val status get() = (model.state.value as? MacroAppState.Ready)?.status

    /** What the newest ask was for. */
    private var asked: Asked? = null
    private var newest = 0

    /** The visit [MacroLogState.screen] was asked for with: its chips are Swift's by that one. */
    private var visit = 0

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
            combine(model.state, mutableState.subscriptionCount.map { it > 0 }) { _, _ -> }.collect { follow() }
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
        choose(day)
        ask()
    }

    /** Today, opened at the hour it is, even when it's today that is shown. */
    fun showToday() {
        opensAgain = true
        choose(null)
        ask()
    }

    /** Asks again after a failure. */
    fun retry() = ask()

    /** The page has opened the list for [day], a [MacroLogDay.day]. */
    fun opened(day: String) = mutableState.update { if (it.screen?.day == day) it.copy(opens = false) else it }

    /** The Log tab has been left. It's back on today, and the Now row is another visit's. */
    fun leave() {
        model.endLogVisit()
        choose(null, shown = false)
    }

    /**
     * The app has gone to the background, and not only to make its screen again. The first time is kept, should it be said twice:
     * a while away is counted from there, and from before the process ended if it did.
     */
    fun wentToBackground(nowMillis: Long) {
        if (saved.get<Long>(AWAY) == null) saved[AWAY] = nowMillis
        model.endLogVisit()
    }

    /** The app is in front again: after [AWAY_MILLIS] on today, unless something is [midway]. */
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
        if (!shown) return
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
                        MacroLogState(request.day, answer.value, problem = null, opens)
                    }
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

    /** What a chip of the Now row offers, now. */
    fun log(chip: MacroNowChip) = log(MacroAgain.CHIP, chip.name, listOf(chip.id))

    /** A usual meal, at its time. */
    fun log(usual: MacroUsualMeal) = log(MacroAgain.USUAL, usual.fullName, toMillis = usual.timeMillis)

    /** Everything a past day has still to catch up. */
    fun logAllUsual() = log(MacroAgain.ALL_USUAL, name = null)

    fun delete(food: MacroFoodRow) = delete(food.fullName, listOf(food.id))

    fun delete(meal: MacroMealCard) = delete(meal.title, meal.foods.map { it.id })

    /** It's for the day the tap was made on, which is the one shown and not yet another that has been chosen. */
    private fun log(
        kind: String,
        name: String?,
        ids: List<String> = emptyList(),
        toMillis: Long? = null,
    ) {
        val screen = mutableState.value.screen ?: return
        val day = screen.day.takeIf { it != screen.today }
        val request = MacroAgainRequest(newAction(), day, visit, kind, ids, toMillis)
        viewModelScope.launch { model.logAgain(request, name) }
    }

    private fun delete(
        name: String,
        ids: List<String>,
    ) {
        val request = MacroFoodsRequest(newAction(), ids)
        viewModelScope.launch { model.deleteFoods(request, name) }
    }

    private fun newAction() = UUID.randomUUID().toString()

    private companion object {
        const val DAY = "log.day"
        const val TODAY = "log.today"
        const val AWAY = "log.away"
        const val MIDWAY = "log.midway"

        /**
         * How long away counts as a new visit: iOS's `awayLimit` (AppModel.swift). It's how the app treats its own comings and
         * goings, on both platforms, and not a rule about food.
         */
        const val AWAY_MILLIS = 10 * 60_000L
    }
}
