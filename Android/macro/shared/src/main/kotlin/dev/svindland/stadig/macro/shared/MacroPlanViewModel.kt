package dev.svindland.stadig.macro.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.launch

/**
 * What the Plan tab shows: Swift's [screen] as it last sent it (null before the first answer), and [problem] when the newest read
 * failed. The screen before it is kept then, and [MacroPlanViewModel.retry] asks again.
 */
data class MacroPlanState(
    val screen: MacroPlanScreen?,
    val problem: BridgeProblem?,
)

/**
 * The Plan tab's ViewModel, which asks Swift for the page as [MacroTodayViewModel] does: only while it's shown, which is while [state]
 * is collected, once for each thing the status has moved by, and dropping an answer to an older ask.
 */
class MacroPlanViewModel(
    private val model: MacroAppModel,
) : ViewModel() {
    private val mutableState = MutableStateFlow(MacroPlanState(screen = null, problem = null))
    val state: StateFlow<MacroPlanState> = mutableState.asStateFlow()

    private var newest = 0

    init {
        viewModelScope.launch {
            combine(model.state, mutableState.subscriptionCount) { state, pages ->
                (state as? MacroAppState.Ready)?.status.takeIf { pages > 0 }
            }.filterNotNull()
                .distinctUntilChanged()
                .collect { pull() }
        }
    }

    /** Asks again after a failure. */
    fun retry() = pull()

    private fun pull() {
        val mine = ++newest
        viewModelScope.launch {
            val answer = model.plan()
            if (mine != newest) return@launch
            mutableState.value =
                when (answer) {
                    is BridgeResult.Ok -> MacroPlanState(answer.value, null)
                    is BridgeResult.Failed -> MacroPlanState(mutableState.value.screen, answer.problem)
                }
        }
    }
}
