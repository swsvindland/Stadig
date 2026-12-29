package dev.svindland.stadig.macro.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

/**
 * What Today shows: Swift's [screen] as it last sent it (null before the first answer), and [problem] when the newest call for it or for
 * [more] failed (what was there before is kept, and [MacroTodayViewModel.retry] asks again).
 */
data class MacroTodayState(
    val screen: MacroTodayScreen?,
    val problem: BridgeProblem?,
    /** What's waiting, the Weight tile and the day's mark. */
    val more: MacroTodayMore? = null,
    /**
     * What fits' Log takes no tap: its dinner is on its way, or it's in and [more] is from before that. So it is when [more] couldn't be
     * read since something else was written, but not while it's being read: the button would go off and on with each write.
     */
    val holdsFits: Boolean = false,
)

/**
 * Today's ViewModel. It asks Swift for the screen only while its page is shown, which is while [state] is collected: at first, and
 * again when the model's ready status is at another revision (a write), another analysis (what follows a write, or food for later
 * that has come due) or another day than it was asked for at. What moves while another tab is shown is asked for once, as the page
 * comes back, and a read that finds the same asks for nothing. Each ask has a number, and an answer to an older one is dropped, so a
 * slow answer never replaces a newer one.
 *
 * What's waiting moves with the clock too: What fits tonight comes at five. So [MacroTodayState.more] is asked for with all of those, on
 * each whole minute, when something has been put away, and at once as the page is shown again, whether another tab was over it or the app
 * was away.
 */
class MacroTodayViewModel(
    private val model: MacroAppModel,
) : ViewModel() {
    private val mutableState = MutableStateFlow(MacroTodayState(screen = null, problem = null))
    val state: StateFlow<MacroTodayState> = mutableState.asStateFlow()

    private var newest = 0
    private var newestMore = 0

    /** What each was last answered with. */
    private var screen: BridgeResult<MacroTodayScreen>? = null
    private var more: BridgeResult<MacroTodayMore>? = null

    /** The foods of a What fits row, on their way into the log. */
    private var logging: Job? = null
    private val lost = MacroLostTaps(model, MacroFitsRequest::action) { it.copy(action = "") }

    init {
        viewModelScope.launch { shownAt().filterNotNull().distinctUntilChanged().collect { pull() } }
        viewModelScope.launch {
            combine(shownAt(), model.putAway, ::Pair).distinctUntilChanged().collectLatest { (status, _) ->
                while (status != null) {
                    pullMore()
                    model.nextMinute()
                }
            }
        }
    }

    /** The status while the page is shown, and null while it isn't. */
    private fun shownAt(): Flow<MacroAppStatus?> =
        combine(model.state, mutableState.subscriptionCount) { state, pages ->
            (state as? MacroAppState.Ready)?.status.takeIf { pages > 0 }
        }

    /** Asks again after a failure, for both: the page says one thing of the two. */
    fun retry() {
        pull()
        viewModelScope.launch { pullMore() }
    }

    private fun pull() {
        val mine = ++newest
        viewModelScope.launch {
            val answer = model.today()
            if (mine != newest) return@launch
            screen = answer
            publish()
        }
    }

    private suspend fun pullMore() {
        val mine = ++newestMore
        val answer = model.todayMore()
        if (mine != newestMore) return
        more = answer
        publish()
    }

    /** The page comes up whole, or what's waiting would push the rest of it down from under a finger. */
    private fun publish() {
        val screen = screen ?: return
        val more = more ?: return
        val before = mutableState.value
        mutableState.value =
            MacroTodayState(
                screen = (screen as? BridgeResult.Ok)?.value ?: before.screen,
                problem = (screen as? BridgeResult.Failed)?.problem ?: (more as? BridgeResult.Failed)?.problem,
                more = (more as? BridgeResult.Ok)?.value ?: before.more,
                holdsFits = before.holdsFits,
            )
        if (logging?.isActive != true) holdOrLetGoOfFits()
    }

    /** What fits takes a tap again once the page has been read since the last write, and none from when that failed until then. */
    private fun holdOrLetGoOfFits() =
        mutableState.update { it.copy(holdsFits = isBehind() && (it.holdsFits || more is BridgeResult.Failed)) }

    private fun isBehind(): Boolean {
        val written = (model.state.value as? MacroAppState.Ready)?.status?.revision ?: return true
        val read = mutableState.value.more?.revision ?: return true
        return read < written
    }

    /**
     * Logs what a What fits [row] offers. It's the evening's one dinner: a tap while the last one is out does nothing, and one after a
     * failure that can still be tried again is that one again. Once it's logged the row takes none until the page has been read since,
     * and what it offers from then on is another, the same foods too: Undo brings back the row as it was.
     */
    fun log(row: MacroUpNextItem) {
        if (logging?.isActive == true || lost.isTriedAgain || isBehind()) return
        mutableState.update { it.copy(holdsFits = true) }
        val tap = lost.again(MacroSentTap(MacroFitsRequest(newID(), row.id), row.foods, model.stretch))
        logging =
            viewModelScope.launch {
                if (model.logFits(tap.request.action, row) is BridgeResult.Failed) lost.lost(tap)
                pullMore()
                holdOrLetGoOfFits()
            }
    }

    /** "Not now" on a nutrient past its limit: it's away for a few days, and what waits after it is up. */
    fun putAway(row: MacroUpNextItem) {
        val key = row.overLimit?.key ?: return
        viewModelScope.launch { model.putAway(key) }
    }

    /** Marks the day, or takes the mark back when it's the one it has. */
    fun mark(
        day: MacroDayState,
        choice: MacroChoice,
    ) {
        viewModelScope.launch { model.mark(day, choice) }
    }
}
