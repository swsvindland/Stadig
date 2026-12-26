package dev.svindland.stadig.lift.shared

import androidx.compose.ui.semantics.text
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.OwnProblems
import dev.svindland.stadig.swift.SheetCalls
import dev.svindland.stadig.swift.SheetEditor
import dev.svindland.stadig.swift.SheetState
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/** The dialog that asks how far one exercise's machine moves. */
data class WeightStepSheet(
    val exerciseID: String,
    val answer: WeightStepScreen,
    /** What's in the field, once something was typed there. */
    val typed: String?,
)

/** How far one exercise's machine moves at the person's gym, from its menu in a session. One dialog at a time. */
class WeightStepViewModel(
    private val model: LiftAppModel,
    private val handle: SavedStateHandle,
) : ViewModel() {
    private val problems = OwnProblems(model)
    private val shown = MutableStateFlow<SheetState<WeightStepSheet>?>(null)

    /** Null while there's no dialog. A number that can't be a step is said in it ([WeightStepScreen.refused]), and it stays. */
    val state: StateFlow<SheetState<WeightStepSheet>?> = shown.asStateFlow()
    private var editor: SheetEditor<WeightStepRequest, String?, WeightStepSheet, Nothing>? = null

    init {
        handle.get<String>(EXERCISE_KEY)?.let { start(it, handle[TYPED_KEY]) }
    }

    fun open(exerciseID: String) {
        if (editor != null) return
        handle[EXERCISE_KEY] = exerciseID
        start(exerciseID, typed = null)
    }

    /** Kept here for a process that's made again. Swift reads it once it's saved. */
    fun type(text: String) {
        val exerciseID = handle.get<String>(EXERCISE_KEY) ?: return
        handle[TYPED_KEY] = text
        editor?.change({ text }, replaces = TYPED_KEY) { WeightStepRequest("show", exerciseID, it) }
    }

    /** Saves [text], which is what the field shows: the step there is, when nothing was typed. */
    fun save(text: String) = finish("save", text)

    /** Back to the gym's own. */
    fun reset() = finish("reset", text = null)

    /** The dialog is down. */
    fun close() {
        editor?.close()
        gone()
        shown.value = null
    }

    override fun onCleared() = problems.letGo()

    private fun finish(
        action: String,
        text: String?,
    ) {
        val exerciseID = handle.get<String>(EXERCISE_KEY) ?: return
        editor?.finish { _, _ -> WeightStepRequest(action, exerciseID, text) }
    }

    private fun start(
        exerciseID: String,
        typed: String?,
    ) {
        val calls =
            SheetCalls(
                ask = { request: WeightStepRequest -> ask(request) },
                draft = { sheet: WeightStepSheet -> sheet.typed },
                with = { sheet, text -> sheet.copy(typed = text) },
                done = { it.answer.done != null },
                show = { WeightStepRequest("show", exerciseID, it) },
                about = { "weightStep" to exerciseID },
            )
        editor =
            SheetEditor<WeightStepRequest, String?, WeightStepSheet, Nothing>(
                viewModelScope,
                problems,
                calls,
                WeightStepRequest("show", exerciseID, typed),
                answered = null,
                show = { state, _ -> shown.value = state },
                finished = {
                    gone()
                    shown.value = shown.value?.copy(done = true)
                },
            ).also { it.open() }
    }

    private suspend fun ask(request: WeightStepRequest): BridgeResult<WeightStepSheet> =
        when (val result = model.weightStep(request)) {
            is BridgeResult.Ok -> BridgeResult.Ok(WeightStepSheet(request.exerciseID, result.value, request.text))
            is BridgeResult.Failed -> result
        }

    private fun gone() {
        editor = null
        handle.remove<String>(EXERCISE_KEY)
        handle.remove<String>(TYPED_KEY)
    }

    private companion object {
        const val EXERCISE_KEY = "stepsExercise"
        const val TYPED_KEY = "stepsTyped"
    }
}
