package dev.svindland.stadig.lift

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.lifecycle.viewmodel.compose.viewModel
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.TextLayoutDirection
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.LiftStoreChoice
import dev.svindland.stadig.lift.shared.newSampleSessionViewModel
import dev.svindland.stadig.swift.DeviceZone
import kotlinx.coroutines.launch

/**
 * Stadig Lift on a phone: the root, which shows onboarding or the main screen by what the app model reads, or with
 * `-sampleSession` (debug builds only) the M1 sample session. Debug builds read launch arguments from the intent's
 * string-array extra `args` (see [LaunchArguments]).
 */
class MainActivity : ComponentActivity() {
    private var model: LiftAppModel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val arguments = LaunchArguments.parse(intent.getStringArrayExtra("args")?.toList().orEmpty(), BuildConfig.DEBUG)
        if (arguments.sampleSession) {
            setContent {
                StadigTheme(accent = Ink.lift) {
                    // Held by the activity's ViewModel store, so a rotation, a resize or recreate() keeps the same
                    // session and the same set; a new one is built only when the process is.
                    val sample = viewModel { newSampleSessionViewModel() }
                    TextLayoutDirection { SampleSessionScreen(sample) }
                }
            }
            return
        }
        val store = if (arguments.inMemoryStore) LiftStoreChoice.InMemory else LiftStoreChoice.File
        // A recreate (savedInstanceState != null) keeps the model the application holds; see LiftModels.
        val fresh = savedInstanceState == null
        val app = (application as LiftApplication).model(store, freshLaunch = fresh)
        model = app
        // `-skipOnboarding` finishes onboarding once, on a fresh launch, before the root shows anything.
        var waiting by mutableStateOf(arguments.skipOnboarding && fresh)
        if (waiting) {
            // In the application's scope, not the activity's: a rotation mid-skip leaves it to finish.
            (application as LiftApplication).scope.launch { app.skipOnboarding().also { waiting = false } }
        }
        setContent {
            StadigTheme(accent = Ink.lift) {
                if (waiting) {
                    Box(
                        Modifier.fillMaxSize().background(Ink.ground.resolve()),
                    )
                } else {
                    RootScreen(app, arguments)
                }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        // A zone change the process slept through: the broadcast only reaches a running process.
        DeviceZone.check()
        // A night in the background moves today on: read the status again. (A clock that moves Today at midnight
        // while the app stays open comes with M2c.)
        model?.refresh()
    }
}
