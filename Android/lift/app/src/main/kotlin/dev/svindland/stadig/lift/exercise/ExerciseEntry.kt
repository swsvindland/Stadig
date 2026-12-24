package dev.svindland.stadig.lift.exercise

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation3.runtime.NavBackStack
import androidx.navigation3.runtime.NavKey
import dev.svindland.stadig.lift.SessionKey
import dev.svindland.stadig.lift.shared.ExerciseViewModel
import dev.svindland.stadig.lift.shared.LiftAppModel
import kotlinx.serialization.Serializable

/** An exercise's page, over the page it was opened from: a day of the plan, a session, or another exercise's. */
@Serializable
data class ExerciseKey(
    val exerciseID: String,
) : NavKey

/** Opens the page of [exerciseID] over [from]. A second tap before it covers the page opens nothing more. */
fun NavBackStack<NavKey>.openExercise(
    exerciseID: String,
    from: NavKey,
) {
    if (lastOrNull() == from) add(ExerciseKey(exerciseID))
}

/**
 * Whether the page of [key] is the first over a session, and so closes; any other goes back. It's the last on the stack, or the one
 * under that, which Back's gesture shows before anything is gone.
 */
internal fun List<NavKey>.closes(key: ExerciseKey): Boolean {
    val place = if (lastOrNull() == key) lastIndex else lastIndexOf(key)
    return getOrNull(place - 1) == SessionKey
}

/** The page of [key], for the entry a `NavDisplay` over [backStack] has for an [ExerciseKey]. */
@Composable
fun ExerciseEntry(
    model: LiftAppModel,
    backStack: NavBackStack<NavKey>,
    key: ExerciseKey,
) {
    // Asked once: as it goes, the last is another page, and what's under that one says nothing of this.
    val closes = remember { backStack.closes(key) }
    val onTop = { backStack.lastOrNull() == key }
    ExercisePage(
        viewModel { ExerciseViewModel(model, key.exerciseID) },
        closes,
        onTop,
        // The last, since a substitute's substitute can be this one again.
        onBack = { if (onTop()) backStack.removeAt(backStack.lastIndex) },
        onExercise = { backStack.openExercise(it, from = key) },
    )
}
