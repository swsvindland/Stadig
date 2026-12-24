package dev.svindland.stadig.lift.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.flow.StateFlow

typealias PlanState = PageState<PlanScreen>

/** Plan's ViewModel, for its page and the two it opens over the same screen, Why this plan? and the block's days. */
class PlanViewModel(
    private val model: LiftAppModel,
) : ViewModel() {
    private val page = PageReader(viewModelScope, model, ask = model::plan)
    val state: StateFlow<PlanState> = page.state

    /** Whether the newest read worked; null while it's out. For what stands beside the page: it has nothing read. */
    val read: StateFlow<Boolean?> = page.read

    /** Asks again after a failure. */
    fun retry() = page.retry()

    /** "Prioritise automatically", on or off. */
    fun prioritise(on: Boolean) {
        model.tap(NO_PLAN_ANSWER.copy(action = "prioritise", on = on))
    }

    /** For someone who's set up and has no block ([PlanScreen.canStartAssessment]). */
    fun startAssessment() {
        model.tap(NO_PLAN_ANSWER.copy(action = "startAssessment"))
    }
}
