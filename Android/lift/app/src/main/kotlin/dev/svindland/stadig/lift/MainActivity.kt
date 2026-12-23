package dev.svindland.stadig.lift

import android.annotation.SuppressLint
import android.content.res.Configuration
import android.os.Bundle
import android.os.LocaleList
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.repeatOnLifecycle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.rest.AppForeground
import dev.svindland.stadig.lift.shared.DebugSession
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.LiftStoreChoice
import kotlinx.coroutines.launch
import java.util.Locale

/**
 * Stadig Lift on a phone: the root, which shows onboarding or the main screen by what the app model reads. Debug builds read
 * launch arguments from the intent's string-array extra `args` (see [LaunchArguments]).
 */
class MainActivity : ComponentActivity() {
    private var model: LiftAppModel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val arguments = LaunchArguments.parse(intent.getStringArrayExtra("args")?.toList().orEmpty(), BuildConfig.DEBUG)
        val store = if (arguments.inMemoryStore) LiftStoreChoice.InMemory else LiftStoreChoice.File
        // A recreate (savedInstanceState != null) keeps the model the application holds; see LiftModels.
        val fresh = savedInstanceState == null
        val app = (application as LiftApplication).model(store, freshLaunch = fresh, uiTesting = arguments.uiTesting)
        model = app
        // Midnight with the app open moves Today on within a minute; onResume reads for a night in the background.
        lifecycleScope.launch { repeatOnLifecycle(Lifecycle.State.RESUMED) { app.followTheClock() } }
        // `-skipOnboarding` finishes onboarding, and `-startSession`, `-sessionAt` and `-gymSauna` move the app to their state,
        // once, on a fresh launch (not a recreate, which would start the session again), before the root shows anything.
        val debugSession =
            DebugSession(
                seedSampleData = false,
                forgotClass = false,
                askRecovery = false,
                startSession = arguments.startSession,
                sessionAt = arguments.sessionAt,
                gymSauna = arguments.gymSauna,
            )
        val movesSession =
            debugSession.seedSampleData || debugSession.forgotClass || debugSession.askRecovery ||
                debugSession.startSession || debugSession.sessionAt != null || debugSession.gymSauna
        var waiting by mutableStateOf((arguments.skipOnboarding || movesSession) && fresh)
        if (waiting) {
            // In the application's scope, not the activity's: a rotation mid-skip leaves it to finish.
            (application as LiftApplication).scope.launch {
                if (arguments.skipOnboarding) app.skipOnboarding()
                if (movesSession) app.debugSession(debugSession)
                waiting = false
            }
        }
        val locale = arguments.locale
        setContent {
            // `-locale`: what the screens read as the device's locale, as the configuration says it.
            val configuration = LocalConfiguration.current
            val shown =
                remember(configuration, locale) {
                    if (locale == null) configuration else inLocale(configuration, locale)
                }
            CompositionLocalProvider(LocalConfiguration provides shown) {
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
    }

    override fun onPause() {
        AppForeground.paused()
        super.onPause()
    }

    override fun onResume() {
        super.onResume()
        AppForeground.resumed()
        // A night in the background moves today on, and a flight the zone, whose broadcast only reaches a running process: read
        // the status now, not up to a minute on. The model checks the zone before every read it makes (LiftAppModel's checkZone).
        model?.refresh()
    }
}

/**
 * [configuration] with [tag] as its locale, for the debug `-locale`. Lint's warning is about a bundle splitting its languages
 * and a person changing one at runtime; this is a debug launch argument, and the app has one language.
 */
@SuppressLint("AppBundleLocaleChanges")
private fun inLocale(
    configuration: Configuration,
    tag: String,
): Configuration = Configuration(configuration).apply { setLocales(LocaleList(Locale.forLanguageTag(tag))) }
