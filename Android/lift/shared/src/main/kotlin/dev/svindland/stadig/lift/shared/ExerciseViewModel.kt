package dev.svindland.stadig.lift.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.flow.StateFlow

typealias ExerciseState = PageState<ExerciseScreen>

/** The page of the exercise [exerciseID], and what its buttons change: whether blocks may use it, and what an injury says of it. */
class ExerciseViewModel(
    private val model: LiftAppModel,
    private val exerciseID: String,
) : ViewModel() {
    private val page = PageReader(viewModelScope, model) { model.exercise(exerciseID) }
    val state: StateFlow<ExerciseState> = page.state

    /** Asks again after a failure. */
    fun retry() = page.retry()

    /** Sets it aside, so no block uses it, or allows it back. */
    fun setAside(aside: Boolean) {
        val action = if (aside) "setAside" else "allowBack"
        model.tap(NO_PLAN_ANSWER.copy(action = action, exerciseID = exerciseID))
    }

    /** Rules it out while the injury [periodID] lasts, or allows it despite that. */
    fun ruleOut(
        periodID: String,
        out: Boolean,
    ) {
        val action = if (out) "ruleOut" else "allow"
        model.tap(NO_PLAN_ANSWER.copy(action = action, exerciseID = exerciseID, periodID = periodID))
    }
}
