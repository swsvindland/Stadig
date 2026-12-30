package dev.svindland.stadig.macro.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.flow.StateFlow

/** The page of every nutrient, which asks Swift for them while it's shown ([MacroPageReader]). */
class MacroNutrientsViewModel(
    model: MacroAppModel,
) : ViewModel() {
    private val page = MacroPageReader(viewModelScope, model) { model.nutrients() }
    val state: StateFlow<MacroPageState<MacroNutrientsScreen>> = page.state

    /** After a failure: asks again. */
    fun retry() = page.retry()
}
