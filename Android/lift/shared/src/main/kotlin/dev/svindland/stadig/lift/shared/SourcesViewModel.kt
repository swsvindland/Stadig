package dev.svindland.stadig.lift.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/** Every source there is, for Settings' page of them. They're the app's own text, so they're asked for once. */
class SourcesViewModel(
    private val ask: suspend () -> BridgeResult<SourcesView> = { liftSources("settings") },
) : ViewModel() {
    private val answer = MutableStateFlow(PageState<SourcesView>(screen = null, problem = null))
    val state: StateFlow<PageState<SourcesView>> = answer.asStateFlow()
    private var asking: Job

    init {
        asking = read()
    }

    /** Asks again after a failure, once however often it's tapped. */
    fun retry() {
        if (!asking.isActive && answer.value.problem != null) asking = read()
    }

    private fun read() =
        viewModelScope.launch {
            answer.value =
                when (val got = ask()) {
                    is BridgeResult.Ok -> PageState(got.value, null)
                    is BridgeResult.Failed -> PageState(null, got.problem)
                }
        }
}
