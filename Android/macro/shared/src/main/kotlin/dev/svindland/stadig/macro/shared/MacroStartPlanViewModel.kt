package dev.svindland.stadig.macro.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import java.util.UUID

/**
 * Starts what's on offer. It's the activity's own rather than the Plan tab's, whose page can go while a start is under way.
 *
 * An offer's Start is one action for as long as it's on offer, whatever becomes of a tap: a start can stop half way, and only the same
 * action goes on with it. Another offer is another action, and a new day or zone makes another offer. The action is in [saved], since
 * the system may end the activity alone, and Swift remembers the tap for as long as the app runs.
 */
class MacroStartPlanViewModel(
    private val model: MacroAppModel,
    private val saved: SavedStateHandle,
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
     * have the page read again.
     */
    fun start(
        offer: String,
        onRefused: () -> Unit,
    ) {
        if (mutableSent.value == offer) return
        mutableSent.value = offer
        val request = MacroPlanStart(action(offer), offer, choice = null)
        viewModelScope.launch {
            val answer = model.startPlan(request, saysRefusals = true)
            val result = (answer as? BridgeResult.Ok)?.value?.result
            // A newer version of the app has the store's plan, and this one is on offer as it was.
            if (result == null || result == MacroPlanResults.NOT_SAVED) mutableSent.compareAndSet(offer, null)
            if (result == MacroPlanResults.CHANGED || result == MacroPlanResults.NOT_SAVED) onRefused()
        }
    }

    private fun action(offer: String): String {
        if (saved.get<String>(OFFER) != offer) {
            saved[OFFER] = offer
            saved[ACTION] = UUID.randomUUID().toString()
        }
        return checkNotNull(saved[ACTION]) { "An offer is saved with its action" }
    }

    private companion object {
        const val OFFER = "startPlan.offer"
        const val ACTION = "startPlan.action"
    }
}
