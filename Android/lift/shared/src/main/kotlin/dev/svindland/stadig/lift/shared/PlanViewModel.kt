package dev.svindland.stadig.lift.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.flow.StateFlow

typealias PlanState = PageState<PlanScreen>

/** Plan's ViewModel, for its page and the two it opens over the same screen, Why this plan? and the block's days. */
class PlanViewModel(
    model: LiftAppModel,
) : ViewModel() {
    private val page = PageReader(viewModelScope, model, model::plan)
    val state: StateFlow<PlanState> = page.state

    private val problems = OwnProblems(model)
    private val taps = PlanTaps(viewModelScope, model, problems)

    /** Asks again after a failure. */
    fun retry() = page.retry()

    /** "Prioritise automatically", on or off. */
    fun prioritise(on: Boolean) = taps.send(PRIORITISE, NO_PLAN_ANSWER.copy(action = PRIORITISE, on = on))

    /** For someone who's set up and has no block ([PlanScreen.canStartAssessment]). */
    fun startAssessment() = taps.send(START_ASSESSMENT, NO_PLAN_ANSWER.copy(action = START_ASSESSMENT))

    override fun onCleared() = problems.letGo()

    private companion object {
        const val PRIORITISE = "prioritise"
        const val START_ASSESSMENT = "startAssessment"
    }
}
