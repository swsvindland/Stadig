package dev.svindland.stadig.macro.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.flow.StateFlow

/**
 * The check-ins' ViewModel, which asks Swift for them while they're shown ([MacroPageReader]). The answers given to the newest one's
 * questions are [MacroWeekAnswersViewModel]'s.
 */
class MacroCheckInsViewModel(
    model: MacroAppModel,
) : ViewModel() {
    private val reader = MacroPageReader(viewModelScope, model) { model.checkIns() }
    val state: StateFlow<MacroPageState<MacroCheckInsScreen>> = reader.state

    /** After a failure: asks again. */
    fun retry() = reader.retry()

    /** An answer was refused: the week can't be answered any more. */
    fun readAgain() = reader.readAgain()
}
