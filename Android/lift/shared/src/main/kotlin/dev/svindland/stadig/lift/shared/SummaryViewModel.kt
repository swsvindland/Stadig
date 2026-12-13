package dev.svindland.stadig.lift.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/**
 * What the summary shows: Swift's [screen] (null before the first answer), and [problem] when the newest call failed
 * ([SummaryViewModel.retry] asks again; a screen already held is kept).
 */
data class SummaryState(
    val screen: SummaryScreen?,
    val problem: BridgeProblem?,
)

/**
 * The ViewModel of the finished session [id]'s summary. It asks Swift for it when it is made, and again on [retry]; reading it
 * is what clears the status's pending summary, so the app doesn't open it twice. A summary doesn't change once it is made, so
 * there is no other reason to ask again; one ask is out at a time.
 */
class SummaryViewModel(
    private val model: LiftAppModel,
    private val id: String,
) : ViewModel() {
    private val mutableState = MutableStateFlow(SummaryState(screen = null, problem = null))
    val state: StateFlow<SummaryState> = mutableState.asStateFlow()

    private var asking = false

    init {
        pull()
    }

    /** Asks again after a failure. Ignored while an ask is out. */
    fun retry() = pull()

    private fun pull() {
        if (asking) return
        asking = true
        viewModelScope.launch {
            try {
                mutableState.value =
                    when (val answer = model.summary(id)) {
                        is BridgeResult.Ok -> SummaryState(answer.value, null)
                        is BridgeResult.Failed -> SummaryState(mutableState.value.screen, answer.problem)
                    }
            } finally {
                asking = false
            }
        }
    }
}
