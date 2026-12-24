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
    private val problems = OwnProblems(model)
    private val page = PageReader(viewModelScope, model, ::answered, model::liveBar)
    val state: StateFlow<LiveBarState> = page.state

    /** Whether the page under the bar was read; see [pageRead]. */
    private var pageWasRead: Boolean? = null

    /** The person has let go of the failure there is. */
    private var dismissed = false

    init {
        // Covered, it doesn't wait. Shown again, a rest that ran out meanwhile is still on it, and is asked about then.
        viewModelScope.launch {
            page.shown.collectLatest { shown -> if (shown) page.latest.collectLatest(::askAtTheRestsEnd) }
        }
    }

    /** Asks again after a failed read. */
    fun refresh() = page.retry()

    /**
     * The session is over. The bar comes back without what it said of it, which would otherwise show for as long as Swift takes to say
     * there's none.
     */
    fun sessionEnded() {
        page.forget()
        saySo()
    }

    /**
     * How the newest read of the page under the bar went ([worked]; null while it's out). A store that won't read fails both, and the
     * page's words do for the two: its Try again is the bar's as well ([refresh]). What fails of the bar alone is the root's to say,
     * since a bar that isn't there has nowhere to say it.
     */
    fun pageRead(worked: Boolean?) {
        pageWasRead = worked
        saySo()
    }

    private fun answered() {
        dismissed = false
        saySo()
    }

    private fun saySo() {
        val failure = page.failure
        if (failure == null || pageWasRead == false) return problems.settle(READ)
        // The page may be about to say it for both.
        if (pageWasRead == null || dismissed) return
        problems.say(READ, AppProblem(failure, write = false, letGo = { dismissed = true }, again = ::refresh))
    }

    /** Until another answer takes the place of [shown]: one that still has the same rest is no change, and is asked about again. */
    private suspend fun askAtTheRestsEnd(shown: LiveBarState) {
        val end = shown.screen?.live?.restEndsAtMillis
        if (end == null || shown.problem != null) return
        while (true) {
            delay((end + REST_GRACE_MILLIS - clock()).coerceAtLeast(MIN_WAIT_MILLIS))
            page.pull().join()
        }
    }

    override fun onCleared() = problems.letGo()

    private companion object {
        /** What a failed read of the bar is about. */
        const val READ = "read"
    }
}
