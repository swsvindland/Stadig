package dev.svindland.stadig.lift.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

typealias SettingsState = PageState<SettingsScreen>

/**
 * Settings and its Focus page. Each change is saved as it's made, and shows at once: [state] is Swift's answer with what was tapped since
 * in it, until an answer has it too. One that fails goes back to what it was, and the root says so.
 */
class SettingsViewModel(
    private val model: LiftAppModel,
) : ViewModel() {
    /** The person's files. */
    val data: DataWork get() = model.data

    /** Something tapped that no answer has yet: what it does to the screen. */
    private class Tapped(
        val change: (SettingsScreen) -> SettingsScreen,
    ) {
        /** It's saved, and the screen has been asked for since: the next answer has it. */
        var asked = false
    }

    private val tapped = MutableStateFlow<Map<String, Tapped>>(emptyMap())
    private val watching = mutableMapOf<String, Job>()
    private val page = PageReader(viewModelScope, model, answered = ::letGoOfAnswered, ask = model::settings)

    val state: StateFlow<SettingsState> =
        combine(page.state, tapped) { read, tapped ->
            read.copy(screen = read.screen?.let { tapped.values.fold(it) { screen, tap -> tap.change(screen) } })
        }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(), PageState(screen = null, problem = null))

    /** Asks again after a failure. */
    fun retry() = page.retry()

    /** A switch, by its name in [SettingRequest]. */
    fun set(
        name: String,
        on: Boolean,
    ) = send(SettingRequest(name, on, choice = null))

    /** What's picked of a menu; null for a phase is "Not set". */
    fun choose(
        name: String,
        choice: String?,
    ) = send(SettingRequest(name, on = null, choice))

    /** An area to bring up, or not any more. */
    fun focus(
        area: String,
        on: Boolean,
    ) = send(SettingRequest(FOCUS, on, area))

    /** "Prioritise automatically", which Plan's menu has too: it's the same tap. */
    fun prioritise(on: Boolean) =
        show(PRIORITISE, model.tap(NO_PLAN_ANSWER.copy(action = PRIORITISE, on = on))) { it.copy(autoPrioritise = on) }

    private fun send(request: SettingRequest) = show(request.about.toString(), model.set(request), request::applied)

    private fun show(
        about: String,
        tap: Tap<*>,
        change: (SettingsScreen) -> SettingsScreen,
    ) {
        val shown = Tapped(change)
        tapped.update { it + (about to shown) }
        // The one before it is of no interest any more, whether it's saved or not.
        watching.remove(about)?.cancel()
        watching[about] =
            viewModelScope.launch {
                if (tap.state.first { it != TapState.Out } == TapState.Saved) {
                    shown.asked = true
                    page.pull()
                } else {
                    tapped.update { all -> all.filterValues { it !== shown } }
                }
            }
    }

    /** An answer has what was saved before it was asked for. One that failed has nothing, and what's shown is still the one before it. */
    private fun letGoOfAnswered() {
        if (page.failure == null) tapped.update { all -> all.filterValues { !it.asked } }
    }

    private companion object {
        const val FOCUS = "focus"
        const val PRIORITISE = "prioritise"
    }
}

/** What it's about: the setting, or the one area. */
internal val SettingRequest.about: SettingRequest
    get() = copy(on = null, choice = choice.takeIf { name == "focus" })

/** The screen as Swift will answer it once this is saved. */
private fun SettingRequest.applied(screen: SettingsScreen): SettingsScreen =
    when (name) {
        "conditioning" -> {
            screen.copy(conditioning = on == true)
        }

        "mobility" -> {
            screen.copy(mobility = on == true)
        }

        "supersets" -> {
            screen.copy(supersets = on == true)
        }

        "setStyles" -> {
            screen.copy(setStyles = on == true)
        }

        "benchmark" -> {
            screen.copy(benchmark = choice ?: screen.benchmark)
        }

        "phase" -> {
            screen.copy(phase = choice)
        }

        "proportions" -> {
            screen.copy(proportions = choice ?: screen.proportions)
        }

        "focus" -> {
            val picked = screen.focusAreas.map { it.id }.filter { if (it == choice) on == true else it in screen.focus }
            screen.copy(focus = picked, focusFull = picked.size >= screen.focusLimit)
        }

        else -> {
            screen
        }
    }
