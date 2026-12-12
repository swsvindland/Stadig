package dev.svindland.stadig.lift

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.onboarding.OnboardingFlow
import dev.svindland.stadig.lift.shared.AppState
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.LiftStoreChoice
import dev.svindland.stadig.lift.shared.OnboardingViewModel
import dev.svindland.stadig.lift.shared.newSampleSessionViewModel
import dev.svindland.stadig.swift.DeviceZone
import java.util.Locale

/**
 * Stadig Lift on a phone. For now it opens on onboarding for a person who hasn't set up (the root, with Navigation 3
 * and the main screen, is Task 10's), or on the M1 sample session with `-sampleSession`.
 *
 * Debug builds read launch arguments from the intent's string-array extra `args`: `-inMemoryStore` (a store in memory
 * alone), `-onboardingStep <step>` (open onboarding on that step) and `-sampleSession`. Task 10's `LaunchArguments.kt`
 * takes this over.
 */
class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val args = if (BuildConfig.DEBUG) intent.getStringArrayExtra("args")?.toList().orEmpty() else emptyList()
        if ("-sampleSession" in args) {
            setContent {
                StadigTheme(accent = Ink.lift) {
                    // Held by the activity's ViewModel store, so a rotation, a resize or recreate() keeps the same
                    // session and the same set; a new one is built only when the process is.
                    val model = viewModel { newSampleSessionViewModel() }
                    SampleSessionScreen(model)
                }
            }
            return
        }
        val store = if ("-inMemoryStore" in args) LiftStoreChoice.InMemory else LiftStoreChoice.File
        // A recreate (savedInstanceState != null) keeps the model the application holds; see LiftModels.
        val model = (application as LiftApplication).model(store, freshLaunch = savedInstanceState == null)
        val firstStep = args.getOrNull(args.indexOf("-onboardingStep") + 1)?.takeIf { "-onboardingStep" in args }
        setContent { StadigTheme(accent = Ink.lift) { FirstRun(model, firstStep) } }
    }

    override fun onResume() {
        super.onResume()
        // A zone change the process slept through: the broadcast only reaches a running process.
        DeviceZone.check()
    }
}

/** Onboarding while the person hasn't set up; nothing else to show until the main screen comes (Task 10). */
@Composable
private fun FirstRun(
    model: LiftAppModel,
    firstStep: String?,
) {
    val state by model.state.collectAsStateWithLifecycle()
    val ready = state as? AppState.Ready
    if (ready != null && !ready.status.onboarded) {
        // Held by the activity's ViewModel store: a recreate keeps the step and the answers.
        val onboarding = viewModel { OnboardingViewModel(model, firstStep, { Locale.getDefault().toLanguageTag() }) }
        OnboardingFlow(onboarding)
    }
}
