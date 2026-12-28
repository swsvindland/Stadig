package dev.svindland.stadig.macro.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import java.util.UUID

/** Of the buttons that were tapped, those that take no tap on a page read at [revision]: it doesn't have what they did yet. */
fun Map<MacroChangingPlan, Long>.heldOn(revision: Long): Set<MacroChangingPlan> = filterValues { revision < it }.keys

/** "Use the plan's targets" on Plan, as one of the buttons that wait. It's no [MacroPlanChanges]: the targets sheet has the same. */
val USING_THE_PLANS = MacroChangingPlan(kind = "usePlans", of = "")

/**
 * Does what the buttons on the plan's cards ask for, [MacroPlanChanges]. It's the activity's own rather than the Plan tab's, whose page
 * can go while a change is under way.
 */
class MacroChangePlanViewModel(
    private val model: MacroAppModel,
) : ViewModel() {
    private val mutableSent = MutableStateFlow<Map<MacroChangingPlan, Long>>(emptyMap())

    /**
     * The buttons that have been tapped, each with the [MacroAppStatus.revision] its change was saved with. Until the page has read that,
     * the card is there still and its button takes no tap ([heldOn]). One whose change came to nothing isn't here.
     */
    val sent: StateFlow<Map<MacroChangingPlan, Long>> = mutableSent.asStateFlow()

    /**
     * Does what [button] says, tapped on a page read at [revision]. The model says what there is to say of it. A refusal may leave the
     * status as it was, so [onRefused] is to have the page read again. [onSaved] is for what comes after it, with the change in the store.
     */
    fun change(
        button: MacroChangingPlan,
        revision: Long,
        onSaved: () -> Unit = {},
        onRefused: () -> Unit,
    ) = send(button, revision, onRefused, onSaved) {
        model.changePlan(MacroPlanChange(UUID.randomUUID().toString(), button.kind, button.of))
    }

    /** Goes back from the person's own targets to the plan's, or to eating as usual in the assessment. Otherwise as [change]. */
    fun usePlansTargets(
        revision: Long,
        onRefused: () -> Unit,
    ) = send(USING_THE_PLANS, revision, onRefused, onSaved = {}) {
        model.saveTargets(
            MacroTargetsSave(UUID.randomUUID().toString(), numbers = null),
            MacroTap(MacroDoing.CHANGE, null),
        )
    }

    private fun send(
        button: MacroChangingPlan,
        revision: Long,
        onRefused: () -> Unit,
        onSaved: () -> Unit,
        call: suspend () -> BridgeResult<MacroPlanResult>,
    ) {
        if (button in sent.value.heldOn(revision)) return
        mutableSent.update { it + (button to NOT_SAVED_YET) }
        viewModelScope.launch {
            val answer = call()
            val result = (answer as? BridgeResult.Ok)?.value
            val refused = result?.result in REFUSALS
            mutableSent.update {
                if (result == null || refused) it - button else it + (button to result.status.revision)
            }
            if (refused) onRefused()
            if (result?.result == MacroPlanResults.SAVED) onSaved()
        }
    }
}
