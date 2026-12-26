package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.flow.StateFlow

/**
 * History's ViewModel. The page has the newest [PAGE] at first and as many more each time its end comes near ([more]). How many is kept
 * through the app being closed for room: the place in the list is, and it would be past the end of a shorter one. Each answer is the
 * whole list so far.
 */
class HistoryViewModel(
    private val model: LiftAppModel,
    private val saved: SavedStateHandle,
) : ViewModel() {
    private var limit: Int
        get() = saved[LIMIT] ?: PAGE
        set(value) {
            saved[LIMIT] = value
        }

    private val page = PageReader(viewModelScope, model) { model.history(limit) }
    val state: StateFlow<PageState<HistoryScreen>> = page.state

    /** The rows that were deleted a moment ago: the list is without them before Swift has answered ([without]). */
    val away: StateFlow<Set<String>> = model.away

    /** The zone the rows' times are in. */
    val zone: StateFlow<String?> = model.zone

    /** The end of the list comes near: asks for more, if there are, and once however often it's said. */
    fun more() {
        val screen = page.state.value.screen ?: return
        val sent = screen.months.sumOf { it.rows.size }
        if (!screen.more || sent < limit || limit >= MOST) return
        limit = minOf(limit + PAGE, MOST)
        page.pull()
    }

    /** Deletes [row] at once. The way to take it back is said at the root. */
    fun delete(row: HistoryRowView) = model.delete(row.kind, row.id)

    /** Asks again after a failure. */
    fun retry() = page.retry()

    private companion object {
        const val LIMIT = "history.limit"
        const val PAGE = 60

        /** What Swift sends at most. */
        const val MOST = 5000
    }
}

/** History with the rows in [away] left out, and a month that has none left. */
fun HistoryScreen.without(away: Set<String>): HistoryScreen {
    if (away.isEmpty()) return this
    val left = months.map { month -> month.copy(rows = month.rows.filter { it.id !in away }) }
    return copy(months = left.filter { it.rows.isNotEmpty() })
}
