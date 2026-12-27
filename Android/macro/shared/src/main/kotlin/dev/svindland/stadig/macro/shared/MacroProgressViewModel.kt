package dev.svindland.stadig.macro.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.flow.StateFlow

/**
 * The Progress tab's ViewModel, which asks Swift for the page while it's shown ([MacroPageReader]). The [range] is kept through the app being
 * closed for room, and a new launch begins at two months, as on iOS.
 */
class MacroProgressViewModel(
    private val model: MacroAppModel,
    private val saved: SavedStateHandle,
) : ViewModel() {
    val range: StateFlow<MacroRange> = saved.getStateFlow(RANGE, MacroRange.TWO_MONTHS)

    private val page = MacroPageReader(viewModelScope, model) { model.progress(range.value) }
    val state: StateFlow<MacroPageState<MacroProgressScreen>> = page.state

    /**
     * The weight over [next], which the page asks for at once. What it shows until then says itself what it's over
     * ([MacroProgressScreen.range]), and goes on being shown should that fail.
     */
    fun show(next: MacroRange) {
        if (next == range.value) return
        saved[RANGE] = next
        page.pull()
    }

    /** After a failure: asks again. */
    fun retry() = page.retry()

    private companion object {
        const val RANGE = "progress.range"
    }
}
