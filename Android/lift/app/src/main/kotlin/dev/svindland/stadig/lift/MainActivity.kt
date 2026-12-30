package dev.svindland.stadig.lift

import android.content.Context
import android.content.Intent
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
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.repeatOnLifecycle
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import dev.svindland.stadig.alerts.AppForeground
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.ProvideWindow
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.asOnAPhoneIn
import dev.svindland.stadig.design.inTextLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.takeArguments
import dev.svindland.stadig.lift.rest.RestAlarmReceiver
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.LiftLink
import dev.svindland.stadig.lift.shared.LiftLinks
import dev.svindland.stadig.lift.shared.LiftStoreChoice
import kotlinx.coroutines.launch

/**
 * Stadig Lift on a phone: the root, which shows onboarding or the main screen by what the app model reads. Debug builds read
 * launch arguments from the intent's string-array extra `args` (see [LaunchArguments]).
 */
class MainActivity : ComponentActivity() {
    private var model: LiftAppModel? = null
    private var links: LiftLinks? = null

    /** Before anything is shown: every window's text is in English, in the phone's region. */
    override fun attachBaseContext(newBase: Context) = super.attachBaseContext(newBase.inTextLocale())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (isASecondOne()) return finish()
        enableEdgeToEdge()
        val arguments = LaunchArguments.parse(intent.takeArguments(BuildConfig.DEBUG), BuildConfig.DEBUG)
        val store = if (arguments.inMemoryStore) LiftStoreChoice.InMemory else LiftStoreChoice.File
        // A recreate (savedInstanceState != null) keeps the model the application holds; see LiftModels.
        val fresh = savedInstanceState == null
        val app =
            (application as LiftApplication).model(
                store,
                freshLaunch = fresh,
                uiTesting = arguments.uiTesting,
                liveNotice = arguments.liveNotice,
                homeWidget = arguments.feedsTheWidget,
                health = arguments.health,
            )
        model = app
        // Whichever page comes up first says that there's something to read (`ReportDrawnWhen`). The model reads Stadig Macro after it, and
        // looks at Health Connect: a page that didn't say so would have them two seconds late.
        fullyDrawnReporter.addOnReportDrawnListener { app.firstScreenIsDrawn() }
        val health = (application as LiftApplication).health
        val factory = viewModelFactory { initializer { LiftLinks(app.state, app.data.replacing) } }
        val links = ViewModelProvider(this, factory)[LiftLinks::class]
        this.links = links
        // The tap that opened the app is followed once. The activity made again has its intent still, and so has an app that was left with
        // Back and is opened from the list of recent ones.
        if (fresh && intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0) follow(intent)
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
                        RootScreen(app, arguments, links, onPull = ::pull, health = health)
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

    /**
     * An app that a link opened, with a page of Android's over it, the one a file is picked on say, and opened from its icon then: Android makes
     * another over that page, since the icon's intent isn't the one the task began with. What was there has come forward by now, as it was left.
     */
    private fun isASecondOne() =
        !isTaskRoot && intent.action == Intent.ACTION_MAIN && intent.hasCategory(Intent.CATEGORY_LAUNCHER)

    /** A tap outside the app while it's open. The intent isn't kept: a recreate reads the launch arguments from the first. */
    override fun onNewIntent(intent: Intent) {
        // Android tells its own listeners in the next line, so what else came along goes first.
        intent.takeArguments(BuildConfig.DEBUG)
        super.onNewIntent(intent)
        follow(intent)
    }

    private fun follow(intent: Intent) {
        LiftLink.of(intent.action)?.let { links?.came(it) }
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
        // What's allowed, and what a watch has sent meanwhile. A pull on Today asks for both too.
        (application as LiftApplication).health?.sync?.look()
    }

    private suspend fun pull() {
        model?.refresh()
        (application as LiftApplication).health?.sync?.pull()
    }
}
