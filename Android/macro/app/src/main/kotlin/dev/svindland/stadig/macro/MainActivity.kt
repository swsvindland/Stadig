package dev.svindland.stadig.macro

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
import dev.svindland.stadig.design.InkColor
import dev.svindland.stadig.design.ProvideWindow
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.asOnAPhoneIn
import dev.svindland.stadig.design.inTextLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.takeArguments
import dev.svindland.stadig.macro.shared.MacroAppModel
import dev.svindland.stadig.macro.shared.MacroStoreChoice
import dev.svindland.stadig.macro.shared.MacroWayIn
import dev.svindland.stadig.macro.shared.MacroWaysIn
import kotlinx.coroutines.launch

/** Words and marks on Stadig Macro's green (Theme.swift's `onAccent`). */
private val OnMacro = InkColor(light = 0xFFFFFF, dark = 0x04291A)

/** Stadig Macro's look: Ink with the app's green. */
@Composable
fun MacroTheme(content: @Composable () -> Unit) = StadigTheme(accent = Ink.macro, onAccent = OnMacro, content = content)

/**
 * Stadig Macro on a phone: the root, which shows setup or the main screen by what the app model reads. Debug builds read
 * launch arguments from the intent's string-array extra `args` (see [LaunchArguments]).
 */
class MainActivity : ComponentActivity() {
    private var model: MacroAppModel? = null
    private var waysIn: MacroWaysIn? = null

    /** Before anything is shown: every window's text is in English, in the phone's region. */
    override fun attachBaseContext(newBase: Context) = super.attachBaseContext(newBase.inTextLocale())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (isASecondOne()) return finish()
        enableEdgeToEdge()
        val arguments = LaunchArguments.parse(intent.takeArguments(BuildConfig.DEBUG), BuildConfig.DEBUG)
        val store = if (arguments.inMemoryStore) MacroStoreChoice.InMemory else MacroStoreChoice.File
        // A recreate (savedInstanceState != null) keeps the model the application holds; see MacroModels.
        val fresh = savedInstanceState == null
        val lastTab =
            if (arguments.inMemoryStore) LastTab.NONE else LastTab(getSharedPreferences("main", Context.MODE_PRIVATE))
        val application = application as MacroApplication
        application.pretendCatalogs(arguments.catalogs)
        val app = application.model(store, freshLaunch = fresh, tellsOutside = arguments.tellsOutside)
        model = app
        val waysIn =
            ViewModelProvider(this, viewModelFactory { initializer { MacroWaysIn(app.state) } })[MacroWaysIn::class]
        this.waysIn = waysIn
        // The tap that opened the app is followed once. The activity made again has its intent still, and so has an app that was left with
        // Back and is opened from the list of recent ones.
        if (fresh && intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0) follow(intent)
        // `-seedSampleData` fills an empty store and `-skipOnboarding` finishes setup, once, on a fresh launch, before the root
        // shows anything.
        val seed = arguments.seed
        var waiting by mutableStateOf((seed != null || arguments.skipOnboarding) && fresh)
        if (waiting) {
            // In the application's scope, not the activity's: a rotation meanwhile leaves them to finish.
            application.scope.launch {
                if (seed != null) app.debugSeed(seed)
                if (arguments.skipOnboarding) app.skipOnboarding()
                waiting = false
            }
        }
        followTheClock(app)
        val screens: @Composable () -> Unit = {
            ProvideWindow {
                MacroTheme {
                    if (waiting) {
                        Box(Modifier.fillMaxSize().background(Ink.ground.resolve()))
                    } else {
                        RootScreen(app, arguments, lastTab, waysIn = waysIn)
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
     * An app that a reminder opened, with a page of Android's over it, the one a file is picked on say, and opened from its icon then: Android
     * makes another over that page, since the icon's intent isn't the one the task began with. What was there has come forward by now, as it
     * was left.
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
        MacroWayIn.of(intent.action)?.let { waysIn?.came(it) }
    }

    /** Reads the status on each minute while the app is in front, so midnight reaches a page left open. */
    private fun followTheClock(app: MacroAppModel) {
        lifecycleScope.launch {
            repeatOnLifecycle(Lifecycle.State.RESUMED) { app.followTheClock() }
        }
    }

    override fun onStart() {
        super.onStart()
        // The process may be from days ago: the phone's languages can be others by now, and a catalog can have come since. Nothing says that
        // one is never moved under a process that lives, either.
        lifecycleScope.launch { val _ = model?.openCatalogs() }
    }

    override fun onPause() {
        AppForeground.paused()
        model?.leavesTheFront()
        super.onPause()
    }

    override fun onResume() {
        super.onResume()
        AppForeground.resumed()
        // A night in the background moves today on, and a flight the zone, whose broadcast only reaches a running process. The
        // model checks the zone before every read it makes (MacroAppModel's checkZone), so this one is in the phone's.
        model?.refresh()
    }
}
