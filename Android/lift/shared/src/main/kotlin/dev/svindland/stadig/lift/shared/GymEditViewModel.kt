package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.SheetCalls
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.launch

/** Both halves of the gym page's copy. */
data class GymEdit(
    val original: GymDraft,
    val draft: GymDraft,
)

internal typealias EditedGym = EditedPage<GymEditRequest, GymEdit, GymEditScreen, GymTap>

internal val OPEN_GYM = GymEditRequest(save = false, original = null, draft = null, tap = null)

internal fun GymEdit.request(
    save: Boolean = false,
    tap: GymTap? = null,
) = GymEditRequest(save, original, draft, tap)

internal fun LiftAppModel.gymCalls() =
    SheetCalls(
        ask = ::gymEdit,
        draft = { screen: GymEditScreen -> GymEdit(screen.original, screen.draft) },
        with = { screen, edit -> screen.copy(original = edit.original, draft = edit.draft) },
        done = { it.done != null },
        show = { edit: GymEdit -> edit.request() },
        about = { "gym" },
        pending = { it.draft != it.original },
    )

/** Two taps on the same thing are about one, whichever way they go: the last of them counts. */
internal val GymTap.about: Any get() = if (what == "kind" || what == "unit") what else what to id

/** What the page's chips show: what was last tapped, for as long as Swift hasn't answered it, and the draft after that. */
class GymShown(
    screen: GymEditScreen,
    private val taps: List<GymTap>,
) {
    private val gym = screen.draft
    val kind: String = last("kind") ?: gym.kind
    val unit: String = last("unit") ?: gym.unit

    /** By name, without those that go by the gym's again. */
    val ownSteps: List<OwnStepView> =
        screen.ownSteps.filter { step -> taps.none { it.what == "clearStep" && it.id == step.exerciseID } }

    /** Whether it has [id]: "equipment", a "fixture" or a "recovery" room. */
    fun has(
        what: String,
        id: String,
    ): Boolean {
        val there = if (what == "equipment") gym.equipment else gym.apparatus
        return taps.lastOrNull { it.what == what && it.id == id }?.on ?: (id in there)
    }

    private fun last(what: String) = taps.lastOrNull { it.what == what }?.id
}

/** The gym's page: its equipment, plates and steps. What a tap comes to is Swift's; what's changed is saved as the page is left. */
class GymEditViewModel(
    model: LiftAppModel,
    private val handle: SavedStateHandle,
) : ViewModel() {
    private val page = model.gymPage
    val state: StateFlow<EditedState<GymEditScreen, GymTap>> = page.state

    init {
        page.open(handle[KEPT_KEY])
        // Changed elsewhere, a machine's own step in a session say: a page with nothing of its own on it catches up.
        viewModelScope.launch { model.marks.drop(1).collect { page.editor?.ask() } }
        viewModelScope.launch { state.collect { handle[KEPT_KEY] = page.keepsake() } }
    }

    fun rename(name: String) {
        page.editor?.change({ it.copy(draft = it.draft.copy(name = name)) }, replaces = "name") { it.request() }
    }

    /** What the gym should have, or be: said twice it's the same. */
    fun set(tap: GymTap) {
        page.editor?.tap(tap) { it.request(tap = tap) }
    }

    /** One step of a load. Each counts, however quick they come. */
    fun step(
        what: String,
        up: Boolean,
    ) {
        val tap = GymTap(what, id = null, on = null, up = up)
        page.editor?.change({ it }) { it.request(tap = tap) }
    }

    /** The app is left with the page open: it may be ended there. */
    fun leave() = page.keep()

    override fun onCleared() = page.close()

    private companion object {
        const val KEPT_KEY = "gymEdit"
    }
}
