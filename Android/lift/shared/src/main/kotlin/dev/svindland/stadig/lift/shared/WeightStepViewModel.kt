package dev.svindland.stadig.lift.shared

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
    /** How many saves were refused: a screen reader is told of each, also of the same number again. */
    val refusals: Int = 0,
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
    private var refusals = 0

    init {
        handle.get<String>(EXERCISE_KEY)?.let { start(it, handle[TYPED_KEY]) }
    }

    fun open(exerciseID: String) {
        // One whose first read failed has no dialog, and is asked for again.
        if (editor != null && shown.value?.screen != null) return
        close()
        handle[EXERCISE_KEY] = exerciseID
        start(exerciseID, typed = null)
    }

    /**
     * Kept here for a process that's made again. Swift reads it once it's saved. Nothing's taken while a Save is out: it would be shown, and
     * go with the dialog without being saved.
     */
    fun type(text: String) {
        if (shown.value?.saving == true) return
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
        val request = WeightStepRequest(action, exerciseID, text)
        val asked = shown.value?.screen?.typed
        // Tried again after something else was typed, it's that which is meant, and which the dialog shows.
        editor?.finish { typed, _ ->
            if (typed == asked) request else WeightStepRequest("save", exerciseID, typed)
        }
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
            is BridgeResult.Ok -> {
                if (result.value.refused) refusals += 1
                BridgeResult.Ok(WeightStepSheet(request.exerciseID, result.value, request.text, refusals))
            }

            is BridgeResult.Failed -> {
                result
            }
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
