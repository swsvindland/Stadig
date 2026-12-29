package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn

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

/** The column the table is sorted by, as [HistoryTableRequest.column], and which way. */
data class HistorySort(
    val column: String,
    val descending: Boolean,
)

/**
 * The ViewModel of History as a wide window has it, a table: what's typed, the column it's sorted by and how far it has come, all three
 * kept through the app being closed for room. Swift finds and sorts, over the whole history. Each letter asks, and an answer to an older
 * one is dropped.
 */
class HistoryTableViewModel(
    private val model: LiftAppModel,
    private val saved: SavedStateHandle,
) : ViewModel() {
    /** What's typed in the search field. */
    val query: StateFlow<String> = saved.getStateFlow(QUERY, "")
    private val column: StateFlow<String> = saved.getStateFlow(COLUMN, NEWEST_FIRST.column)
    private val descending: StateFlow<Boolean> = saved.getStateFlow(DESCENDING, NEWEST_FIRST.descending)

    val sort: StateFlow<HistorySort> =
        combine(column, descending, ::HistorySort)
            .stateIn(viewModelScope, SharingStarted.Eagerly, HistorySort(column.value, descending.value))

    private var limit: Int
        get() = saved[LIMIT] ?: PAGE
        set(value) {
            saved[LIMIT] = value
        }

    private val page =
        PageReader(viewModelScope, model) {
            model.historyTable(HistoryTableRequest(query.value, column.value, descending.value, limit))
        }
    val state: StateFlow<PageState<HistoryTableScreen>> = page.state

    /** As [HistoryViewModel.away]. */
    val away: StateFlow<Set<String>> = model.away

    /** The zone the rows' times are in. */
    val zone: StateFlow<String?> = model.zone

    fun type(text: String) {
        if (text == query.value) return
        saved[QUERY] = text
        fromTheTop()
    }

    /** A column's heading is pressed: the table goes by it, the least first, and pressed again the other way. */
    fun sort(by: String) {
        saved[DESCENDING] = by == column.value && !descending.value
        saved[COLUMN] = by
        fromTheTop()
    }

    private fun fromTheTop() {
        limit = PAGE
        page.pull()
    }

    /** As [HistoryViewModel.more]. */
    fun more() {
        val screen = page.state.value.screen ?: return
        if (!screen.more || screen.rows.size < limit || limit >= MOST) return
        limit = minOf(limit + PAGE, MOST)
        page.pull()
    }

    /** Deletes [rows] at once, with one Undo for all of them, said at the root. */
    fun delete(rows: List<HistoryTableRowView>) = model.delete(rows.map { RecordItem(it.row.kind, it.row.id) })

    /** Asks again after a failure. */
    fun retry() = page.retry()

    private companion object {
        const val QUERY = "historyTable.query"
        const val COLUMN = "historyTable.column"
        const val DESCENDING = "historyTable.descending"
        const val LIMIT = "historyTable.limit"
        const val PAGE = 200

        /** What Swift sends at most. */
        const val MOST = 5000

        val NEWEST_FIRST = HistorySort("date", descending = true)
    }
}

/** The table with the rows in [away] left out. */
fun HistoryTableScreen.without(away: Set<String>): HistoryTableScreen =
    if (away.isEmpty()) this else copy(rows = rows.filter { it.row.id !in away })
