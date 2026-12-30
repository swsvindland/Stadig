package dev.svindland.stadig.lift

import android.app.Activity
import android.app.Instrumentation
import android.content.Intent
import android.os.SystemClock
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.lifecycle.createSavedStateHandle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation3.runtime.NavBackStack
import androidx.navigation3.runtime.NavKey
import androidx.navigation3.runtime.entryProvider
import androidx.navigation3.runtime.rememberNavBackStack
import androidx.navigation3.ui.NavDisplay
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.lift.exercise.ExerciseEntry
import dev.svindland.stadig.lift.exercise.ExerciseKey
import dev.svindland.stadig.lift.session.SessionPage
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.LiveSessionViewModel

/**
 * The ways to an exercise's page and back, on stacks of a test's own: the session, a page with nothing on it that stands for a day of
 * the plan, and the exercises over either.
 */
internal class ExerciseHost(
    private val model: LiftAppModel,
    private val clock: () -> Long = System::currentTimeMillis,
) {
    private var stacks = emptyList<NavBackStack<NavKey>>()

    /** What's open, the last on top: a day's pages, and over them the session's. */
    val stack: List<NavKey>
        get() = stacks.flatten()

    /** How many times the session's page was minimized. */
    var minimized = 0
        private set

    /** The pages in a window [width] wide, or the phone's own, at [fontScale]. */
    @Composable
    fun Pages(
        vararg initial: NavKey,
        width: Dp? = null,
        fontScale: Float? = null,
    ) {
        val base = LocalDensity.current
        CompositionLocalProvider(
            LocalDensity provides if (fontScale == null) base else Density(base.density, fontScale),
        ) {
            StadigTheme(accent = Ink.lift) {
                val across = if (width == null) Modifier.fillMaxWidth() else Modifier.requiredWidth(width)
                Box(across.fillMaxHeight().testTag("host")) {
                    Stack(initial)
                }
            }
        }
    }

    @Composable
    private fun Stack(initial: Array<out NavKey>) {
        val day = rememberNavBackStack(*initial.takeWhile { it != SessionKey }.toTypedArray())
        val plan = rememberNavBackStack(PlanKey)
        val over = rememberNavBackStack(*initial.dropWhile { it != SessionKey }.toTypedArray())
        val tab = remember { mutableStateOf(MainTab.TODAY) }
        val tabs = remember(day, plan) { mapOf(MainTab.TODAY to day, MainTab.PLAN to plan) }
        val opened = remember(tabs, over) { MainStacks(tabs, over, tab, isWide = mutableStateOf(false)) }
        stacks = listOf(day, over)
        val entries =
            opened.entries(
                entryProvider {
                    entry<TodayKey> { Box(Modifier.fillMaxSize().testTag("under")) }
                    // The stacks have it, and nothing here goes to it.
                    entry<PlanKey> {}
                    entry<SessionKey> {
                        SessionPage(
                            viewModel {
                                LiveSessionViewModel(
                                    model,
                                    createSavedStateHandle(),
                                    clock,
                                    SystemClock::elapsedRealtime,
                                )
                            },
                            onMinimize = { minimized++ },
                            onExercise = { opened.open(ExerciseKey(it), from = SessionKey) },
                        )
                    }
                    entry<ExerciseKey> { ExerciseEntry(model, opened, it) }
                },
            )
        // As the main screen's: Close is where the session has Minimize.
        Box(Modifier.ignoringSecondTap(opened.top, fromTheFirst = false)) {
            NavDisplay(entries, onBack = opened::back)
        }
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
