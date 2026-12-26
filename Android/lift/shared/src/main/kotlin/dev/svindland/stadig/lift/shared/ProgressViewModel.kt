package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.flow.StateFlow

/** What the changes on Progress and Your shape are over. */
enum class ProgressRange(
    /** What Swift calls it. */
    val token: String,
) {
    MONTH("month"),
    YEAR("year"),
}

/**
 * Progress's ViewModel, for its page and the ratings' over it, which is drawn from the same screen. The [range] is kept through the app
 * being closed for room; until the person has picked one it's [first].
 */
class ProgressViewModel(
    private val model: LiftAppModel,
    private val saved: SavedStateHandle,
    first: ProgressRange = ProgressRange.MONTH,
) : ViewModel() {
    val range: StateFlow<ProgressRange> = saved.getStateFlow(RANGE, first)

    private val page = PageReader(viewModelScope, model) { model.progress(range.value.token) }
    val state: StateFlow<PageState<ProgressScreen>> = page.state

    /** Whether the newest read worked; null while it's out. For what stands beside the page: it has nothing read. */
    val read: StateFlow<Boolean?> = page.read

    /** The changes over [next], which the page asks for at once. What it shows until then says itself what it's over. */
    fun show(next: ProgressRange) {
        if (next == range.value) return
        saved[RANGE] = next
        page.pull()
    }

    /** Asks again after a failure. */
    fun retry() = page.retry()

    private companion object {
        const val RANGE = "progress.range"
    }
}

/** Your shape's ViewModel. Its changes are over the [range] Progress shows, under it. */
class ShapeViewModel(
    private val model: LiftAppModel,
    private val range: StateFlow<ProgressRange>,
) : ViewModel() {
    private val page = PageReader(viewModelScope, model) { model.shape(range.value.token) }
    val state: StateFlow<PageState<ShapeScreen>> = page.state

    /** Asks again after a failure. */
    fun retry() = page.retry()
}

/** The ViewModel of one score's own page, by its [stat]: "endurance", "agility" or "discipline". */
class ScoreViewModel(
    private val model: LiftAppModel,
    private val stat: String,
) : ViewModel() {
    private val page = PageReader(viewModelScope, model) { model.score(stat) }
    val state: StateFlow<PageState<ScoreScreen>> = page.state

    /** Asks again after a failure. */
    fun retry() = page.retry()
}
