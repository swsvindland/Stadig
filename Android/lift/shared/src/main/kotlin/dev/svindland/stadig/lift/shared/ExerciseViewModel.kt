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

    private val problems = OwnProblems(model)
    private val taps = PlanTaps(viewModelScope, model, problems)

    /** Asks again after a failure. */
    fun retry() = page.retry()

    /** Sets it aside, so no block uses it, or allows it back. */
    fun setAside(aside: Boolean) {
        val action = if (aside) "setAside" else "allowBack"
        taps.send(About(exerciseID, periodID = null), NO_PLAN_ANSWER.copy(action = action, exerciseID = exerciseID))
    }

    /**
     * Rules it out while the injury [periodID] lasts, or allows it despite that. An injury's sheet whose Save failed and was left has the
     * older answer in its draft, and tried again would take this one back, so that Save is let go.
     */
    fun ruleOut(
        periodID: String,
        out: Boolean,
    ) {
        val action = if (out) "ruleOut" else "allow"
        taps.send(
            about = About(exerciseID, periodID),
            answer = NO_PLAN_ANSWER.copy(action = action, exerciseID = exerciseID, periodID = periodID),
            heard = { problem -> if (problem == null) model.settle(TodaySheet.LifeMode(periodID, choice = null)) },
        )
    }

    override fun onCleared() = problems.letGo()

    /** What a tap is about: the exercise in every block, or what one injury says of it. */
    private data class About(
        val exerciseID: String,
        val periodID: String?,
    )
}
