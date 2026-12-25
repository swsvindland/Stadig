package dev.svindland.stadig.lift.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.flow.StateFlow

/** The ViewModel of a finished session's page, the one with [sessionID]. */
class SessionDetailViewModel(
    private val model: LiftAppModel,
    private val sessionID: String,
) : ViewModel() {
    private val page = PageReader(viewModelScope, model) { model.sessionDetail(sessionID) }
    val state: StateFlow<PageState<SessionDetailScreen>> = page.state

    /** Asks again after a failure. */
    fun retry() = page.retry()
}
