package dev.svindland.stadig.lift.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch

/**
 * What Today shows: Swift's [screen] as it last sent it (null before the first answer), and [problem] when the newest
 * call failed (the screen before it is kept, and [TodayViewModel.retry] asks again).
 */
data class TodayState(
    val screen: TodayScreen?,
    val problem: BridgeProblem?,
)

/**
 * Today's ViewModel. It asks Swift for the screen when it is made, and again whenever the model's ready status moves to
 * another revision (a write) or another day, and not when a read finds the same ones. Each ask has a number, and an
 * answer to an older one is dropped, so a slow answer never replaces a newer one.
 */
class TodayViewModel(
    private val model: LiftAppModel,
) : ViewModel() {
    private val mutableState = MutableStateFlow(TodayState(screen = null, problem = null))
    val state: StateFlow<TodayState> = mutableState.asStateFlow()

    private var newest = 0

    init {
        viewModelScope.launch {
            model.state
                .map { (it as? AppState.Ready)?.status?.let { status -> status.revision to status.today } }
                .filterNotNull()
                .distinctUntilChanged()
                .collect { pull() }
        }
    }

    /** Asks again after a failure. */
    fun retry() {
        viewModelScope.launch { pull() }
    }

    private fun pull() {
        val mine = ++newest
        viewModelScope.launch {
            val answer = model.today()
            if (mine != newest) return@launch
            mutableState.value =
                when (answer) {
                    is BridgeResult.Ok -> TodayState(answer.value, null)
                    is BridgeResult.Failed -> TodayState(mutableState.value.screen, answer.problem)
                }
        }
    }
}
