package dev.svindland.stadig.macro

import android.content.res.Configuration
import android.os.LocaleList
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.LayoutDirection
import dev.svindland.stadig.macro.shared.MacroAppModel
import dev.svindland.stadig.macro.shared.RealMacroAppBridge
import dev.svindland.stadig.swift.DeviceZone
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import java.util.Locale

/** The app is English only, so on a right-to-left phone its layout still runs left to right, as iOS's does. */
class RootLayoutDirectionTest {
    @get:Rule
    val rule = createComposeRule()

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var model: MacroAppModel? = null

    @After
    fun letGo() {
        model?.close()
        scope.cancel()
    }

    @Test
    fun anArabicPhoneShowsTheRootLeftToRight() {
        val built =
            MacroAppModel(
                RealMacroAppBridge("", catalogPath = { null }, inMemory = true),
                System::currentTimeMillis,
                DeviceZone.zone,
                { DeviceZone.check().join() },
                scope,
            )
        model = built
        rule.setContent {
            val base = LocalConfiguration.current
            val arabic =
                remember(base) { Configuration(base).apply { setLocales(LocaleList(Locale.forLanguageTag("ar-EG"))) } }
            // What an Arabic phone gives the app: its locale, and a right-to-left layout direction.
            CompositionLocalProvider(
                LocalConfiguration provides arabic,
                LocalLayoutDirection provides LayoutDirection.Rtl,
            ) {
                MacroTheme { RootScreen(built, LaunchArguments.NONE) }
            }
        }
        // The first call loads the Swift libraries: a slow emulator takes a while.
        rule.waitUntil(timeoutMillis = 30_000) {
            rule.onAllNodesWithTag("onboarding.getStarted").fetchSemanticsNodes().isNotEmpty()
        }
        val button = rule.onNodeWithTag("onboarding.getStarted").fetchSemanticsNode()
        assertEquals(LayoutDirection.Ltr, button.layoutInfo.layoutDirection)
    }
}
