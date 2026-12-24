package dev.svindland.stadig.macro

import android.content.res.Configuration
import android.os.LocaleList
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.LayoutDirection
import dev.svindland.stadig.macro.shared.MacroAgain
import dev.svindland.stadig.macro.shared.MacroAgainRequest
import dev.svindland.stadig.macro.shared.MacroAppModel
import dev.svindland.stadig.macro.shared.MacroDebugSeed
import dev.svindland.stadig.macro.shared.MacroLogRequest
import dev.svindland.stadig.macro.shared.RealMacroAppBridge
import dev.svindland.stadig.macro.shared.logAgain
import dev.svindland.stadig.macro.shared.logDay
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.DeviceZone
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import java.util.Locale
import java.util.UUID

/**
 * The app is English only, so on a right-to-left phone its layout still runs left to right, as iOS's does, and what it says of a
 * write has English numbers in it.
 */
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

    private fun rootOnAnArabicPhone(): MacroAppModel {
        val built =
            MacroAppModel(
                RealMacroAppBridge("", catalogPath = { null }, inMemory = true),
                { NOW },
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
        return built
    }

    @Test
    fun anArabicPhoneSaysWhatWasLoggedInEnglish() {
        val model = rootOnAnArabicPhone()
        val food =
            runBlocking {
                model.debugSeed(SAMPLE)
                val day = model.logDay(MacroLogRequest(day = null, visit = model.logVisit)) as BridgeResult.Ok
                day.value.items
                    .flatMap { it.meal?.foods.orEmpty() }
                    .first()
            }
        val again =
            MacroAgainRequest(
                UUID.randomUUID().toString(),
                null,
                model.logVisit,
                MacroAgain.FOOD,
                listOf(food.id),
                null,
            )
        rule.runOnUiThread { scope.launch { model.logAgain(again, food.fullName) } }
        val said = hasText("Logged ${food.name} · ", substring = true)
        rule.waitUntil(timeoutMillis = 30_000) { rule.onAllNodes(said).fetchSemanticsNodes().isNotEmpty() }
        rule.onNode(said).assertTextEquals("Logged ${food.name} · ${food.kcal} kcal")
    }

    @Test
    fun anArabicPhoneShowsTheRootLeftToRight() {
        rootOnAnArabicPhone()
        val button = rule.onNodeWithTag("onboarding.getStarted").fetchSemanticsNode()
        assertEquals(LayoutDirection.Ltr, button.layoutInfo.layoutDirection)
    }

    private companion object {
        /** 16 December 2026, 17:00 UTC: a Wednesday in every zone an emulator is likely to be in. */
        const val NOW = 1_797_440_400_000L

        /** `-seedSampleData -seedPlan -seedToday`. */
        val SAMPLE =
            MacroDebugSeed(
                sample = true,
                plan = true,
                today = true,
                ownTargets = false,
                imperial = false,
                processed = false,
                emptyYesterday = false,
                noMeals = false,
                upcoming = false,
                longHistoryYears = null,
            )
    }
}
