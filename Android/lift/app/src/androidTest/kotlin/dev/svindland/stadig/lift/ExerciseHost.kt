package dev.svindland.stadig.lift

import android.app.Activity
import android.app.Instrumentation
import android.content.Intent
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.lifecycle.createSavedStateHandle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.lifecycle.viewmodel.navigation3.rememberViewModelStoreNavEntryDecorator
import androidx.navigation3.runtime.NavBackStack
import androidx.navigation3.runtime.NavKey
import androidx.navigation3.runtime.entryProvider
import androidx.navigation3.runtime.rememberNavBackStack
import androidx.navigation3.runtime.rememberSaveableStateHolderNavEntryDecorator
import androidx.navigation3.ui.NavDisplay
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.exercise.ExerciseEntry
import dev.svindland.stadig.lift.exercise.ExerciseKey
import dev.svindland.stadig.lift.exercise.openExercise
import dev.svindland.stadig.lift.session.SessionPage
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.LiveSessionViewModel

/**
 * The ways to an exercise's page and back, on a stack of a test's own: the session, a page with nothing on it that stands for a day of
 * the plan, and the exercises over either.
 */
internal class ExerciseHost(
    private val model: LiftAppModel,
    private val clock: () -> Long = System::currentTimeMillis,
) {
    /** The stack [Pages] has: what's open, the last on top. */
    lateinit var stack: NavBackStack<NavKey>
        private set

    /** How many times the session's page was minimized. */
    var minimized = 0
        private set

    /** The pages in a window [width] wide, or the phone's own, at [fontScale]. */
    @Composable
    fun Pages(
        vararg initial: NavKey,
        width: Dp? = null,
        fontScale: Float? = null,
        launchSheet: String? = null,
    ) {
        val base = LocalDensity.current
        CompositionLocalProvider(
            LocalDensity provides if (fontScale == null) base else Density(base.density, fontScale),
        ) {
            StadigTheme(accent = Ink.lift) {
                val across = if (width == null) Modifier.fillMaxWidth() else Modifier.requiredWidth(width)
                Box(across.fillMaxHeight().testTag("host")) {
                    Stack(initial, launchSheet)
                }
            }
        }
    }

    @Composable
    private fun Stack(
        initial: Array<out NavKey>,
        launchSheet: String?,
    ) {
        val opened = rememberNavBackStack(*initial)
        stack = opened
        NavDisplay(
            backStack = opened,
            entryDecorators =
                listOf(rememberSaveableStateHolderNavEntryDecorator(), rememberViewModelStoreNavEntryDecorator()),
            entryProvider =
                entryProvider {
                    entry<TodayKey> { Box(Modifier.fillMaxSize().testTag("under")) }
                    entry<SessionKey> {
                        SessionPage(
                            viewModel { LiveSessionViewModel(model, createSavedStateHandle(), clock) },
                            onMinimize = { minimized++ },
                            onEnded = {},
                            onExercise = { opened.openExercise(it, from = SessionKey) },
                            launchSheet = launchSheet,
                        )
                    }
                    entry<ExerciseKey> { ExerciseEntry(model, opened, it) }
                },
        )
    }
}

/** Stands where a browser would: notes each page asked for, and opens none, or answers with [refusal] while there is one. */
internal class Browser : Instrumentation.ActivityMonitor() {
    @Volatile
    var refusal: RuntimeException? = null

    @Volatile
    var asked: List<Intent> = emptyList()

    override fun onStartActivity(intent: Intent): Instrumentation.ActivityResult? {
        if (intent.action != Intent.ACTION_VIEW) return null
        refusal?.let { throw it }
        asked = asked + intent
        return Instrumentation.ActivityResult(Activity.RESULT_OK, null)
    }
}
