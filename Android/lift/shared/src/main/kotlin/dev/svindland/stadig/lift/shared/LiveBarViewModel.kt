package dev.svindland.stadig.lift.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.AppProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.OwnProblems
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
    private val model: LiftAppModel,
    private val clock: () -> Long,
) : ViewModel() {
    private val problems = OwnProblems(model)
    private val page = PageReader(viewModelScope, model, ::answered, model::liveBar)
    val state: StateFlow<LiveBarState> = page.state

    /** Whether the page under the bar was read; see [pageRead]. */
    private var pageWasRead: Boolean? = null

    /** The root says the failure there is. */
    private var said = false

    /** The person has let go of it. */
    private var dismissed = false

    init {
        // Covered, it doesn't wait. Shown again, a rest that ran out meanwhile is still on it, and is asked about then.
        viewModelScope.launch {
            page.shown.collectLatest { shown -> if (shown) page.latest.collectLatest(::askAtTheRestsEnd) }
        }
    }

    /**
     * Whether Swift says that no session runs, for a page that was opened from one and is put back after the app was closed. A read that
     * fails doesn't say so.
     */
    suspend fun noneRuns(): Boolean {
        val answer = model.liveBar()
        return answer is BridgeResult.Ok && answer.value.live == null
    }

    /** Asks again after a failed read. */
    fun refresh() = page.retry()

    /**
     * The session is over. The bar comes back without what it said of it, which would otherwise show for as long as Swift takes to say
     * there's none.
     */
    fun sessionEnded() {
        page.forget()
        settle()
    }

    /**
     * How the newest read of the page under the bar went ([worked]; null while it's out). A store that won't read fails both, and the
     * page's words do for the two: its Try again is the bar's as well ([refresh]). What fails of the bar alone is the root's to say,
     * since a bar that isn't there has nowhere to say it. Said, it stays as it is until the bar's next answer, whichever tab they go to
     * meanwhile: said anew it would be read out again.
     */
    fun pageRead(worked: Boolean?) {
        pageWasRead = worked
        if (worked == false) {
            settle()
        } else if (!said) {
            saySo()
        }
    }

    private fun answered() {
        said = false
        dismissed = false
        if (page.failure == null) settle() else saySo()
    }

    private fun settle() {
        said = false
        problems.settle(READ)
    }

    /** Unless the page says it for both, or may be about to; and not while the bar is being read again. */
    private fun saySo() {
        val failure = page.failure
        if (failure == null || pageWasRead != true || dismissed) return
        said = true
        problems.say(READ, AppProblem(failure, write = false, letGo = { dismissed = true }, again = ::refresh))
    }

    /** Until another answer takes the place of [shown]: one that still has the same rest is no change, and is asked about again. */
    private suspend fun askAtTheRestsEnd(shown: LiveBarState) {
        val end = shown.screen?.live?.restEndsAtMillis
        if (end == null || shown.problem != null) return
        while (true) {
            model.waitUntil(maxOf(end + REST_GRACE_MILLIS, clock() + MIN_WAIT_MILLIS), clock)
            page.pull().join()
        }
    }

    override fun onCleared() = problems.letGo()

    private companion object {
        /** What a failed read of the bar is about. */
        const val READ = "read"
    }
}
