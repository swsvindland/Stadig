package dev.svindland.stadig.lift.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch

typealias LiveBarState = PageState<LiveBarScreen>

/**
 * The bar over the tabs while a session runs behind them. Starting, logging, finishing and the rest's buttons all move the revision, so
 * it asks as the pages do. A rest that runs out moves nothing, so while the bar is shown it also asks just after the rest's end, by
 * [clock], as the session's page does.
 *
 * It only asks. The rest's alarm is the session's ([LiftAppModel.session]), and still has to ring.
 */
class LiveBarViewModel(
    model: LiftAppModel,
    private val clock: () -> Long,
) : ViewModel() {
    private val page = PageReader(viewModelScope, model, model::liveBar)
    val state: StateFlow<LiveBarState> = page.state

    init {
        // Covered, it doesn't wait. Shown again, a rest that ran out meanwhile is still on it, and is asked about then.
        viewModelScope.launch {
            page.shown.collectLatest { shown -> if (shown) page.latest.collectLatest(::askAtTheRestsEnd) }
        }
    }

    /** Asks again after a failed read. */
    fun refresh() = page.retry()

    /**
     * Its page says the session is over. The bar comes back without what it said of it, which would otherwise show for as long as
     * Swift takes to say there's none.
     */
    fun sessionEnded() = page.forget()

    /** Until another answer takes the place of [shown]: one that still has the same rest is no change, and is asked about again. */
    private suspend fun askAtTheRestsEnd(shown: LiveBarState) {
        val end = shown.screen?.live?.restEndsAtMillis
        if (end == null || shown.problem != null) return
        while (true) {
            delay((end + REST_GRACE_MILLIS - clock()).coerceAtLeast(MIN_WAIT_MILLIS))
            page.pull().join()
        }
    }
}
