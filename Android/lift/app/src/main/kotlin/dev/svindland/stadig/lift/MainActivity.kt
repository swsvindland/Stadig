package dev.svindland.stadig.lift

import android.content.Context
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.ComposeView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.repeatOnLifecycle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.ProvideWindow
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.asOnAPhoneIn
import dev.svindland.stadig.design.inTextLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.rest.AppForeground
import dev.svindland.stadig.lift.rest.RestAlarmReceiver
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.LiftStoreChoice
import kotlinx.coroutines.launch

/**
 * Stadig Lift on a phone: the root, which shows onboarding or the main screen by what the app model reads. Debug builds read
 * launch arguments from the intent's string-array extra `args` (see [LaunchArguments]).
 */
class MainActivity : ComponentActivity() {
    private var model: LiftAppModel? = null

    /** Before anything is shown: every window's text is in English, in the phone's region. */
    override fun attachBaseContext(newBase: Context) = super.attachBaseContext(newBase.inTextLocale())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val arguments = LaunchArguments.parse(intent.getStringArrayExtra("args")?.toList().orEmpty(), BuildConfig.DEBUG)
        val store = if (arguments.inMemoryStore) LiftStoreChoice.InMemory else LiftStoreChoice.File
        // A recreate (savedInstanceState != null) keeps the model the application holds; see LiftModels.
        val fresh = savedInstanceState == null
        val app = (application as LiftApplication).model(store, freshLaunch = fresh, uiTesting = arguments.uiTesting)
        model = app
        // `ReportDrawnWhen` on the first page has said that there's something to read. The model reads Stadig Macro after it.
        fullyDrawnReporter.addOnReportDrawnListener { app.firstScreenIsDrawn() }
        // Midnight with the app open moves Today on within a minute; onResume reads for a night in the background.
        lifecycleScope.launch { repeatOnLifecycle(Lifecycle.State.RESUMED) { app.followTheClock() } }
        // `-skipOnboarding` finishes onboarding, and `-seedSampleData`, `-startSession` and the rest of DebugSession move the app
        // to their state, once, on a fresh launch (not a recreate, which would start the session again), before the root shows
        // anything.
        val debugSession = arguments.debugSession
        var waiting by mutableStateOf((arguments.skipsOnboarding || debugSession != null) && fresh)
        if (waiting) {
            // In the application's scope, not the activity's: a rotation mid-skip leaves it to finish.
            (application as LiftApplication).scope.launch {
                if (arguments.skipsOnboarding) app.skipOnboarding()
                if (debugSession != null) app.debugSession(debugSession)
                waiting = false
            }
        }
        val screens: @Composable () -> Unit = {
            ProvideWindow {
                StadigTheme(accent = Ink.lift) {
                    if (waiting) {
                        Box(Modifier.fillMaxSize().background(Ink.ground.resolve()))
                    } else {
                        RootScreen(app, arguments)
                    }
                }
            }
        }
        val locale = arguments.locale
        if (locale == null) {
            setContent(content = screens)
        } else {
            // `-locale`: a sheet is opened from the view, so its window has the view's language too.
            setContentView(ComposeView(asOnAPhoneIn(locale)).apply { setContent(screens) })
        }
    }

    override fun onPause() {
        AppForeground.paused()
        model?.leavesTheFront()
        super.onPause()
    }

    override fun onResume() {
        super.onResume()
        AppForeground.resumed()
        RestAlarmReceiver.takeBack(this)
        // A night in the background moves today on, and a flight the zone, whose broadcast only reaches a running process: read
        // the status now, not up to a minute on. The model checks the zone before every read it makes (LiftAppModel's checkZone).
        model?.refresh()
    }
}
