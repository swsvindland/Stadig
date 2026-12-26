package dev.svindland.stadig.lift.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.flow.StateFlow

/** Body's ViewModel, for its page and Proportions over it, which is drawn from the same screen. */
class BodyViewModel(
    private val model: LiftAppModel,
) : ViewModel() {
    private val page = PageReader(viewModelScope, model) { model.body() }
    val state: StateFlow<PageState<BodyScreen>> = page.state

    /** Whether the newest read worked; null while it's out. For what stands beside the page: it has nothing read. */
    val read: StateFlow<Boolean?> = page.read

    /** The records that were deleted a moment ago: the check-ins are without them before Swift has answered ([without]). */
    val away: StateFlow<Set<String>> = model.away

    /** Asks again after a failure. */
    fun retry() = page.retry()

    /** Deletes the check-in [id], which can be undone. */
    fun delete(id: String) = model.delete(MEASUREMENT, id)
}

/** Body with the check-ins in [away] left out. What else it shows is Swift's to work out without them. */
fun BodyScreen.without(away: Set<String>): BodyScreen = copy(checkIns = checkIns.filter { it.id !in away })

/** What a check-in is to [LiftAppModel.delete]. */
internal const val MEASUREMENT = "measurement"
