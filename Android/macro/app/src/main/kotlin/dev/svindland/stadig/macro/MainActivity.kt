package dev.svindland.stadig.macro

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
import androidx.compose.runtime.Composable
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
import dev.svindland.stadig.design.InkColor
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.macro.shared.MacroAppModel
import dev.svindland.stadig.macro.shared.MacroStoreChoice
import kotlinx.coroutines.launch
import java.util.Locale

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
    private lateinit var model: MacroAppModel

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val arguments = LaunchArguments.parse(intent.getStringArrayExtra("args")?.toList().orEmpty(), BuildConfig.DEBUG)
        val store = if (arguments.inMemoryStore) MacroStoreChoice.InMemory else MacroStoreChoice.File
        // A recreate (savedInstanceState != null) keeps the model the application holds; see MacroModels.
        val fresh = savedInstanceState == null
        val application = application as MacroApplication
        val app = application.model(store, freshLaunch = fresh)
        model = app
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
        val locale = arguments.locale
        setContent {
            // `-locale`: what the screens read as the device's locale, as the configuration says it.
            val configuration = LocalConfiguration.current
            val shown =
                remember(configuration, locale) {
                    if (locale == null) configuration else inLocale(configuration, locale)
                }
            CompositionLocalProvider(LocalConfiguration provides shown) {
                MacroTheme {
                    if (waiting) {
                        Box(Modifier.fillMaxSize().background(Ink.ground.resolve()))
                    } else {
                        RootScreen(app, arguments)
                    }
                }
            }
        }
    }

    /** Reads the status on each minute while the app is in front, so midnight reaches a page left open. */
    private fun followTheClock(app: MacroAppModel) {
        lifecycleScope.launch {
            repeatOnLifecycle(Lifecycle.State.RESUMED) { app.followTheClock() }
        }
    }

    override fun onResume() {
        super.onResume()
        // A night in the background moves today on, and a flight the zone, whose broadcast only reaches a running process. The
        // model checks the zone before every read it makes (MacroAppModel's checkZone), so this one is in the phone's.
        model.refresh()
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
