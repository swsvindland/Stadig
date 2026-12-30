package dev.svindland.stadig.macro.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch

/** This week's food on Today. */
data class MacroWeekFoodState(
    /** As Swift last sent it, and null before that. Beside a [problem] it's the one before, which says itself what it's from. */
    val food: MacroWeekFood?,
    /** Why the newest read failed. */
    val problem: BridgeProblem?,
    /**
     * The fix's Log takes no tap: its food is on its way, or it's in and [food] is from before that. So it is when [food] couldn't be read
     * since something else was written, but not while it's being read: the button would go off and on with each write.
     */
    val holdsFix: Boolean = false,
)

/**
 * This week's food's ViewModel. It asks Swift for the card while that's shown ([MacroPageReader]), and again when something is put away or
 * the big catalogs have come or gone. The card comes at once, and then with the fix's food if that's still to be looked for: looking takes
 * the catalog.
 */
class MacroWeekFoodViewModel(
    private val model: MacroAppModel,
) : ViewModel() {
    private val reader =
        MacroPageReader(
            viewModelScope,
            model,
            beside = model.putAway,
            namesFoods = true,
            rest = { food -> if (food.finding) suspend { model.weekFood(search = true) } else null },
        ) { model.weekFood(search = false) }

    private val logging = MutableStateFlow(false)

    /** The [revision][MacroWeekFood.revision] of the card whose food went into the log. */
    private val loggedFrom = MutableStateFlow<Long?>(null)
    private val lost = MacroLostTaps(model, MacroFixRequest::action) { it.copy(action = "") }

    val state: StateFlow<MacroWeekFoodState> =
        combine(reader.state, logging, loggedFrom, model.state) { page, logging, loggedFrom, app ->
            val card = page.screen
            val isOver = card != null && (card.revision == loggedFrom || page.problem != null) && card.isBehind(app)
            MacroWeekFoodState(card, page.problem, holdsFix = logging || isOver)
        }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(), MacroWeekFoodState(food = null, problem = null))

    /** After a failure: asks again. */
    fun retry() = reader.retry()

    /**
     * Logs the fix's [food]. A tap while the last one is out does nothing, nor does one before the card has been read since a write: it
     * would log the food twice. One after a failure that can still be tried again is that one again. When Swift doesn't have the food on
     * offer any more, which is so once the app was closed for room, nothing is logged and the card is read again.
     */
    fun log(food: MacroFixFood) {
        val card = reader.state.value.screen ?: return
        if (logging.value || lost.isTriedAgain || card.isBehind(model.state.value)) return
        logging.value = true
        val tap = lost.again(MacroSentTap(MacroFixRequest(newID(), food.id), listOf(food), model.stretch))
        viewModelScope.launch {
            when (val answer = model.logFix(tap.request.action, food)) {
                is BridgeResult.Failed -> {
                    lost.lost(tap)
                }

                is BridgeResult.Ok -> {
                    if (answer.value.canRetry == null) {
                        loggedFrom.value = card.revision
                    } else {
                        reader.pull().join()
                    }
                }
            }
            logging.value = false
        }
    }

    private fun MacroWeekFood.isBehind(app: MacroAppState): Boolean {
        val written = (app as? MacroAppState.Ready)?.status?.revision ?: return true
        return revision < written
    }

    /** "Not now" on the [fix]: it's away for a few days, and the next thing the week calls for is up. */
    fun putAway(fix: MacroWeekFix) {
        viewModelScope.launch { model.putAway(fix.key) }
    }
}
