package dev.svindland.stadig.lift.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.flow.StateFlow

typealias LiveBarState = PageState<LiveBarScreen>

/**
 * The bar over the tabs while a session runs behind them. Starting, logging, finishing and the rest's buttons all move the revision, so
 * it asks as the pages do. A rest that runs out moves nothing: the bar's own clock sees that, and calls [refresh].
 *
 * It only asks. The rest's alarm is the session's ([LiftAppModel.session]), and still has to ring.
 */
class LiveBarViewModel(
    model: LiftAppModel,
) : ViewModel() {
    private val page = PageReader(viewModelScope, model, model::liveBar)
    val state: StateFlow<LiveBarState> = page.state

    /** Asks again now: the rest on the bar is over, or the last read failed. */
    fun refresh() = page.pull()
}
