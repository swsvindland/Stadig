package dev.svindland.stadig.macro.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.flow.StateFlow

/** What the Plan tab shows. */
typealias MacroPlanState = MacroPageState<MacroPlanScreen>

/** The Plan tab's ViewModel, which asks Swift for the page while it's shown ([MacroPageReader]). */
class MacroPlanViewModel(
    model: MacroAppModel,
) : ViewModel() {
    private val reader = MacroPageReader(viewModelScope, model) { model.plan() }
    val state: StateFlow<MacroPlanState> = reader.state

    /** After a failure: asks again. */
    fun retry() = reader.retry()

    /** A tap on the page was refused: what's there now is another. */
    fun readAgain() = reader.readAgain()
}
