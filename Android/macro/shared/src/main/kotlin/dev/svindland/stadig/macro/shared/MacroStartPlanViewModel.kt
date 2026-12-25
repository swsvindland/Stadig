package dev.svindland.stadig.macro.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/**
 * Starts what's on offer from its card. It's the activity's own rather than the Plan tab's, whose page can go while a start is under way.
 * A start that failed is the same action when the card is tapped again ([MacroStarts]).
 */
class MacroStartPlanViewModel(
    private val model: MacroAppModel,
) : ViewModel() {
    private val mutableSent = MutableStateFlow<String?>(null)

    /**
     * The id of the offer whose Start takes no tap: it's under way, or it's over and the offer is only there until the page has read
     * itself again. Null once it has come to something that leaves the offer to start.
     */
    val sent: StateFlow<String?> = mutableSent.asStateFlow()

    /**
     * Starts the [offer] with this id, as its card has it. The status moves when it's saved, and the page reads itself by that. What
     * else there is to say the model says, with Try again on a failure. A refusal may leave the status as it was, so [onRefused] is to
     * have the page read again. [check] is the check-in that found it, if one did ([MacroOffer.checkIn]).
     */
    fun start(
        offer: String,
        check: String? = null,
        onRefused: () -> Unit,
    ) {
        if (mutableSent.value == offer) return
        mutableSent.value = offer
        viewModelScope.launch {
            val answer = model.startPlan(offer, choice = null, check)
            val result = (answer as? BridgeResult.Ok)?.value?.result
            // A newer version of the app has the store's plan, and this one is on offer as it was.
            if (result == null || result == MacroPlanResults.NOT_SAVED) mutableSent.compareAndSet(offer, null)
            if (result == MacroPlanResults.CHANGED || result == MacroPlanResults.NOT_SAVED) onRefused()
        }
    }
}
