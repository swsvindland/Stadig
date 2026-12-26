package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.OwnProblems
import dev.svindland.stadig.swift.SheetCalls
import dev.svindland.stadig.swift.SheetEditor
import dev.svindland.stadig.swift.SheetState
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.serialization.SerializationException

/**
 * The tape's sheet: a check-in with a tape measure, a new one or one that's kept. Body has one of these, with Proportions over it, and
 * the check-in's sheet has another, since it opens over either (P226). [SheetEditor] has the rules: one request at a time, and a Save
 * behind every change before it.
 *
 * What's typed goes to Swift when its field is left and ahead of a Save, as text: Swift reads it. Until it has, [typed] has it for the
 * field to show. What's open, what it shows and what's typed are in [handle], so a check-in half taken is still there when the process
 * is made again.
 */
class MeasurementViewModel(
    private val model: LiftAppModel,
    private val handle: SavedStateHandle,
) : ViewModel() {
    private val shown = MutableStateFlow<SheetState<MeasurementScreen>?>(null)

    /** Null while it's closed. */
    val sheet: StateFlow<SheetState<MeasurementScreen>?> = shown.asStateFlow()

    private val texts = MutableStateFlow<Map<String, String>>(emptyMap())

    /** What's in each field that Swift hasn't read yet, by [MeasurementFieldView.field]. */
    val typed: StateFlow<Map<String, String>> = texts.asStateFlow()

    /** Those of [typed] that haven't been sent: they're still being typed. */
    private val unsent = mutableSetOf<String>()

    private var editor: SheetEditor<MeasurementRequest, MeasurementDraftView, MeasurementScreen, Nothing>? = null

    private val isSaving get() = shown.value?.saving == true

    /** Counts the openings: a sheet on its way down closes itself, and not one that was opened since. */
    private var opening = 0
    private val problems = OwnProblems(model)

    init {
        val before = saved<Map<String, String>>(TYPED_KEY)
        handle.get<String>(OPEN_KEY)?.let { start(it.takeIf(String::isNotEmpty)) }
        // Nobody is in a field any more.
        if (editor != null) before?.forEach { (field, text) -> send(field, text) }
        viewModelScope.launch { model.marks.collect { dayIs(it.today) } }
    }

    /**
     * Opens the check-in [id], or a new one. The one that's open already stays as it is: two taps before it covers the page. One that's
     * done has left [handle], and is opened anew.
     */
    fun open(id: String?) {
        if (handle.get<String>(OPEN_KEY) == id.orEmpty()) return
        close()
        handle[OPEN_KEY] = id.orEmpty()
        start(id)
    }

    /** Closes the sheet without saving it. A Save asked for before still goes. [of] is the opening that's down ([SheetState.opening]). */
    fun close(of: Int = opening) {
        if (of != opening) return
        editor?.close()
        forget()
        shown.value = null
    }

    /** The person has seen what the sheet couldn't do, and there's nothing to try again. */
    fun dismissProblem() {
        shown.value?.problem?.let(model::dismiss)
    }

    /** What's in [field] now, as typed. While a Save is out nothing is changed any more: it would be shown, and not be in what's saved. */
    fun type(
        field: String,
        text: String,
    ) {
        if (editor == null || isSaving) return
        // An emptied field is known at once for what it is, and there may be nothing left to save.
        if (text.isBlank()) return send(field, text)
        unsent += field
        keep(texts.value + (field to text))
    }

    /** The person is done with [field]. */
    fun leave(field: String) {
        val text = texts.value[field] ?: return
        if (field in unsent) send(field, text)
    }

    /** A day as the contract has it, "2026-12-16". */
    fun pickDay(day: String) {
        if (isSaving) return
        editor?.change({ it.copy(day = day) }) { REQUEST.copy(draft = it) }
    }

    fun save() {
        unsent.toList().forEach(::leave)
        editor?.finish { draft, _ -> REQUEST.copy(save = true, draft = draft) }
    }

    /** Deletes the check-in that's open, which can be undone, and is done with the sheet. */
    fun delete() {
        val id =
            shown.value
                ?.screen
                ?.draft
                ?.id ?: return
        if (editor == null || isSaving) return
        editor?.close()
        // A Save of it that failed has nothing left to save.
        problems.settle(id)
        done()
        model.delete(MEASUREMENT, id)
    }

    private fun send(
        field: String,
        text: String,
    ) {
        unsent -= field
        keep(texts.value + (field to text))
        editor?.change({ it }) { REQUEST.copy(changed = field, text = text, draft = it) }
    }

    private fun start(id: String?) {
        val mine = ++opening
        val calls =
            SheetCalls(
                model::measurement,
                { it.draft },
                { screen, draft -> screen.copy(draft = draft) },
                { it.done != null },
                show = { REQUEST.copy(draft = it) },
                about = { it.id },
            )
        editor =
            SheetEditor(
                viewModelScope,
                problems,
                calls,
                REQUEST.copy(id = id),
                saved(SCREEN_KEY),
                show = { state, _ ->
                    shown.value = state.copy(opening = mine)
                    state.screen?.let { handle[SCREEN_KEY] = BridgeJson.encodeToString(it) }
                    // Swift has read what was sent, and the screen has it.
                    if (!state.waiting) keep(texts.value.filterKeys(unsent::contains))
                },
                finished = ::done,
            )
        editor?.open()
    }

    /** It's saved or deleted, and goes down. If the process goes before it has, there's nothing to come back to. */
    private fun done() {
        forget()
        shown.value = shown.value?.copy(saving = false, waiting = false, problem = null, done = true)
    }

    /** Nothing more is sent from the sheet, and it doesn't come back. */
    private fun forget() {
        editor = null
        unsent.clear()
        texts.value = emptyMap()
        listOf(OPEN_KEY, SCREEN_KEY, TYPED_KEY).forEach { handle.remove<String>(it) }
    }

    private fun keep(typed: Map<String, String>) {
        texts.value = typed
        if (typed.isEmpty()) handle.remove<String>(TYPED_KEY) else handle[TYPED_KEY] = BridgeJson.encodeToString(typed)
    }

    /** The last day there is to pick is today, so a sheet that's open on another day than it was asked for on is asked for again. */
    private fun dayIs(today: String) {
        val before = handle.get<String>(DAY_KEY)
        if (before == today) return
        handle[DAY_KEY] = today
        if (before != null) editor?.ask()
    }

    override fun onCleared() = problems.letGo()

    /** What a recreated process had; null for nothing, and for what an app from before an update wrote in another shape. */
    private inline fun <reified Saved> saved(key: String): Saved? =
        try {
            handle.get<String>(key)?.let { BridgeJson.decodeFromString<Saved>(it) }
        } catch (_: SerializationException) {
            null
        }

    private companion object {
        /** What's open: a check-in's id, or "" for a new one. */
        const val OPEN_KEY = "measurement"
        const val SCREEN_KEY = "measurementScreen"
        const val TYPED_KEY = "measurementTyped"
        const val DAY_KEY = "measurementDay"

        /** A request with nothing named: it opens a new one, and with a draft it asks for that as it stands. */
        val REQUEST = MeasurementRequest(save = false, id = null, changed = null, text = null, draft = null)
    }
}
