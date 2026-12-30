package dev.svindland.stadig.macro.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.flow.StateFlow

/** Your shape's ViewModel, which asks Swift for the page while it's shown ([MacroPageReader]). */
class MacroShapeViewModel(
    model: MacroAppModel,
) : ViewModel() {
    private val page = MacroPageReader(viewModelScope, model) { model.shape() }
    val state: StateFlow<MacroPageState<MacroShapeScreen>> = page.state

    /** After a failure: asks again. */
    fun retry() = page.retry()
}
