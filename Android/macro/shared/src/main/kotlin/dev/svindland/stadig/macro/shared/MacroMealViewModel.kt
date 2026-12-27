package dev.svindland.stadig.macro.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import java.util.UUID

/** The meal that's open: a saved one, or the foods logged so far. */
data class MacroMealState(
    /** The saved meal's id; null for the meal so far, and when nothing is [open]. */
    val saved: String? = null,
    val open: Boolean = false,
    /** Whether Swift has answered: until then there's nothing to say of a [meal] that's null, and after it there is none. */
    val read: Boolean = false,
    /** As Swift last sent it, there while another answer is on its way and where that failed ([problem]). */
    val meal: MacroMeal? = null,
    val problem: BridgeProblem? = null,
    /** The food that's on its way out of it, by its id. */
    val going: String? = null,
    /** Whether its name is being asked for, to save it as a new meal or to rename it. */
    val naming: Boolean = false,
    /** Whether the last one was logged or deleted, which closed it: the words it was found by are to go too ([MacroMealViewModel.took]). */
    val done: Boolean = false,
)

/**
 * A saved meal's page and the meal so far, in the logger. It asks for the meal while it's shown: at first, when the logger's time or what's
 * left out changes, and when the model's status moves. What a change did is said by the root, as for every write.
 *
 * What's open, the foods left out and the name being asked for are in [saved], since the system may end the activity alone.
 */
class MacroMealViewModel(
    private val model: MacroAppModel,
    private val saved: SavedStateHandle,
) : ViewModel() {
    private val mutableState = MutableStateFlow(MacroMealState())
    val state: StateFlow<MacroMealState> = mutableState.asStateFlow()

    /** What's asked for, with a number that a retry moves. */
    private val asked = MutableStateFlow<Pair<MacroMealRequest, Int>?>(null)

    /** The change that's out: one at a time, so that a second tap isn't another. */
    private var changing = false

    /** How many times a meal has been closed: by the time a change is in there can be another one open, or none. */
    private var closed = 0

    private val records = NewMealRecords(saved)

    init {
        if (saved.get<Boolean>(OPEN) == true) {
            val skipping = saved.get<ArrayList<String>>(SKIPPING).orEmpty()
            asked.value = MacroMealRequest(saved[MEAL], saved[DAY], saved[PICKED], skipping) to 0
            mutableState.value = MacroMealState(saved[MEAL], open = true, naming = saved.contains(NAMING))
        }
        viewModelScope.launch {
            combine(asked, model.state, mutableState.subscriptionCount.map { it > 0 }) { asked, app, shown ->
                (app as? MacroAppState.Ready)?.takeIf { shown && asked != null }?.let { asked to it.status }
            }.distinctUntilChanged().collectLatest { newest -> newest?.first?.let { read(it.first) } }
        }
    }

    /** Opens the saved [meal], or with null the meal so far, at the logger's time. */
    fun open(
        meal: String?,
        day: String?,
        pickedMillis: Long?,
    ) {
        mutableState.value = MacroMealState(meal, open = true)
        ask(MacroMealRequest(meal, day, pickedMillis, emptyList()))
    }

    /** The logger's time is another. */
    fun at(
        day: String?,
        pickedMillis: Long?,
    ) {
        val request = asked.value?.first ?: return
        ask(request.copy(day = day, pickedMillis = pickedMillis))
    }

    fun close() {
        closed += 1
        mutableState.value = MacroMealState()
        asked.value = null
        for (key in listOf(OPEN, MEAL, DAY, PICKED, SKIPPING, NAMING)) saved.remove<Any>(key)
    }

    /** The words have gone, after a meal that's [MacroMealState.done]. */
    fun took() = mutableState.update { it.copy(done = false) }

    /** Asks once more, after a [MacroMealState.problem]. */
    fun retry() = asked.update { it?.copy(second = it.second + 1) }

    /** Leaves a food of the saved meal out this time, or takes it in again. */
    fun toggle(food: MacroMealFood) {
        val request = asked.value?.first ?: return
        val id = food.food.id
        // By what's asked for and not by the row, whose answer may be on its way: two quick taps are out and in again.
        ask(request.copy(skipping = if (id in request.skipping) request.skipping - id else request.skipping + id))
    }

    private fun ask(request: MacroMealRequest) {
        asked.value = request to 0
        saved[OPEN] = true
        saved[MEAL] = request.saved
        saved[DAY] = request.day
        saved[PICKED] = request.pickedMillis
        saved[SKIPPING] = ArrayList(request.skipping)
    }

    private suspend fun read(request: MacroMealRequest) {
        val answer = model.meal(request)
        mutableState.update {
            when {
                it.saved != request.saved || !it.open -> {
                    it
                }

                // What a food that's going has left is another answer's.
                answer is BridgeResult.Ok -> {
                    it.copy(read = true, meal = answer.value.meal, problem = null, going = it.going.takeIf { changing })
                }

                answer is BridgeResult.Failed -> {
                    it.copy(problem = answer.problem)
                }

                else -> {
                    it
                }
            }
        }
    }

    // Changes

    /**
     * Logs the saved meal without what's left out. It closes once that's in, also by trying it again, if it's still open then: what's on
     * screen after that has nothing to do with it.
     */
    fun log() {
        val request = asked.value?.first ?: return
        val meal = mutableState.value.meal ?: return
        change(
            MacroMealChanges.LOG,
            meal.name,
            foods = request.skipping,
            day = request.day,
            pickedMillis = request.pickedMillis,
            ends = true,
        )
    }

    /** Deletes the saved meal, which its page has asked about. It closes once it's gone, as with [log]. */
    fun delete() = change(MacroMealChanges.DELETE, mutableState.value.meal?.name, ends = true)

    /** Takes a food out of the saved meal for good, or with the meal so far out of the log. [goes] is called if it does, and before that. */
    fun remove(
        food: MacroMealFood,
        goes: () -> Unit = {},
    ) {
        if (changing) return
        goes()
        val id = food.food.id
        mutableState.update { it.copy(going = id) }
        if (mutableState.value.saved != null) {
            change(MacroMealChanges.REMOVE, food.food.fullName, foods = listOf(id))
        } else {
            once { model.deleteFoods(MacroFoodsRequest(UUID.randomUUID().toString(), listOf(id)), food.food.fullName) }
        }
    }

    /** Puts the amounts on screen in the saved meal that these foods are. */
    fun update() {
        val meal = mutableState.value.meal ?: return
        val save = meal.save ?: return
        change(MacroMealChanges.UPDATE, save.name, meal = save.meal, foods = meal.foods.map { it.food.id })
    }

    /** Asks for a name: the saved meal's new one, or that of the meal these foods make. */
    fun askName() {
        saved[NAMING] = true
        mutableState.update { it.copy(naming = true) }
    }

    fun dropName() {
        saved.remove<Boolean>(NAMING)
        mutableState.update { it.copy(naming = false) }
    }

    /**
     * The name is given: [typed], as it is. The dialog goes with it, and what fails is said by the root, with Try again. It's given once: a
     * dialog on its way out can hear another tap, which would be another meal. Saved again after it failed, it's the same meal
     * ([NewMealRecords]).
     */
    fun name(typed: String) {
        val state = mutableState.value
        if (!state.naming) return
        dropName()
        if (state.saved != null) return change(MacroMealChanges.RENAME, state.meal?.name, name = typed)
        val meal = state.meal ?: return
        val name = typed.ifBlank { meal.save?.suggestedName }
        val foods = meal.foods.map { it.food.id }
        // The meal they are is in, also where the answer to its Save was lost: a new one isn't written over it.
        meal.save?.meal?.let(records::isIn)
        change(
            MacroMealChanges.SAVE,
            name,
            meal = null,
            record = records.of(foods),
            foods = foods,
            name = typed,
        )
    }

    private fun change(
        kind: String,
        said: String?,
        meal: String? = mutableState.value.saved,
        record: String? = null,
        foods: List<String> = emptyList(),
        name: String? = null,
        day: String? = null,
        pickedMillis: Long? = null,
        ends: Boolean = false,
    ) {
        val action = UUID.randomUUID().toString()
        val change = MacroMealChange(action, kind, meal, record, foods, name, day, pickedMillis, amount = null)
        val before = closed
        once {
            model.changeMeal(change, said) {
                if (it.canRetry != null) return@changeMeal
                record?.let(records::isIn)
                if (ends && closed == before) {
                    close()
                    mutableState.value = MacroMealState(done = true)
                }
            }
        }
    }

    private fun once(write: suspend () -> BridgeResult<MacroReceipt>) {
        if (changing) return
        changing = true
        viewModelScope.launch {
            val answer = write()
            changing = false
            val isIn = answer is BridgeResult.Ok && answer.value.canRetry == null
            // It's out of the way until it's gone, and an Undo that brings it back finds it in its place.
            mutableState.update { it.copy(going = it.going.takeIf { id -> isIn && it.has(id) }) }
        }
    }

    private fun MacroMealState.has(food: String?) = meal?.foods.orEmpty().any { it.food.id == food }

    private companion object {
        const val OPEN = "meal.open"
        const val MEAL = "meal.saved"
        const val DAY = "meal.day"
        const val PICKED = "meal.picked"
        const val SKIPPING = "meal.skipping"
        const val NAMING = "meal.naming"
    }
}
