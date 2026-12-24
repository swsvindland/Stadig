package dev.svindland.stadig.lift.exercise

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation3.runtime.NavKey
import dev.svindland.stadig.lift.MainStacks
import dev.svindland.stadig.lift.SessionKey
import dev.svindland.stadig.lift.shared.ExerciseViewModel
import dev.svindland.stadig.lift.shared.LiftAppModel
import kotlinx.serialization.Serializable

/** An exercise's page, over the page it was opened from: a day of the plan, a session, or another exercise's. */
@Serializable
data class ExerciseKey(
    val exerciseID: String,
) : NavKey

/**
 * Whether the page of [key] is the first over a session, and so closes; any other goes back. It's the last on the stack, or the one
 * under that, which Back's gesture shows before anything is gone.
 */
internal fun List<NavKey>.closes(key: ExerciseKey): Boolean {
    val place = if (lastOrNull() == key) lastIndex else lastIndexOf(key)
    return getOrNull(place - 1) == SessionKey
}

/** The page of [key], for the entry [stacks] have for an [ExerciseKey]. */
@Composable
internal fun ExerciseEntry(
    model: LiftAppModel,
    stacks: MainStacks,
    key: ExerciseKey,
) {
    // Asked once: as it goes, the last is another page, and what's under that one says nothing of this.
    val closes = remember { stacks.closes(key) }
    val onTop = { stacks.top == key }
    ExercisePage(
        viewModel { ExerciseViewModel(model, key.exerciseID) },
        closes,
        onTop,
        // The last, since a substitute's substitute can be this one again.
        onBack = { if (onTop()) stacks.back() },
        onExercise = { stacks.open(ExerciseKey(it), from = key) },
    )
}
