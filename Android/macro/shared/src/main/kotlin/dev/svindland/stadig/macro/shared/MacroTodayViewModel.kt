package dev.svindland.stadig.macro.shared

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
 * What Today shows: Swift's [screen] as it last sent it (null before the first answer), and [problem] when the newest call
 * failed (the screen before it is kept, and [MacroTodayViewModel.retry] asks again).
 */
data class MacroTodayState(
    val screen: MacroTodayScreen?,
    val problem: BridgeProblem?,
)

/**
 * Today's ViewModel. It asks Swift for the screen when it is made, and again whenever the model's ready status moves to another
 * revision (a write), another analysis (what follows a write, or food for later that has come due) or another day, and not when
 * a read finds the same ones. Each ask has a number, and an answer to an older one is dropped, so a slow answer never replaces a
 * newer one.
 */
class MacroTodayViewModel(
    private val model: MacroAppModel,
) : ViewModel() {
    private val mutableState = MutableStateFlow(MacroTodayState(screen = null, problem = null))
    val state: StateFlow<MacroTodayState> = mutableState.asStateFlow()

    private var newest = 0

    init {
        viewModelScope.launch {
            model.state
                .map { (it as? MacroAppState.Ready)?.status }
                .filterNotNull()
                .distinctUntilChanged()
                .collect { pull() }
        }
    }

    /** Asks again after a failure. */
    fun retry() = pull()

    private fun pull() {
        val mine = ++newest
        viewModelScope.launch {
            val answer = model.today()
            if (mine != newest) return@launch
            mutableState.value =
                when (answer) {
                    is BridgeResult.Ok -> MacroTodayState(answer.value, null)
                    is BridgeResult.Failed -> MacroTodayState(mutableState.value.screen, answer.problem)
                }
        }
    }
}
