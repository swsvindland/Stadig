package dev.svindland.stadig.macro

import android.app.LocaleManager
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.os.Build
import android.os.LocaleList
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.core.app.ActivityScenario
import androidx.test.filters.SdkSuppress
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.macro.catalog.phoneRegion
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroAppModel
import dev.svindland.stadig.macro.shared.MacroLoggerRequest
import dev.svindland.stadig.macro.shared.MacroNumbers
import dev.svindland.stadig.macro.shared.MacroOnboardingRequest
import dev.svindland.stadig.macro.shared.MacroStoreChoice
import dev.svindland.stadig.macro.shared.RealMacroAppBridge
import dev.svindland.stadig.macro.shared.logger
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.DeviceZone
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.time.DayOfWeek
import java.time.format.TextStyle
import java.util.Collections
import dev.svindland.stadig.macro.shared.R as SharedR

/** The real Swift bridge, keeping the locales setup is asked in. */
private class KeepsTheLocales(
    private val real: MacroAppBridge,
) : MacroAppBridge by real {
    val asked: MutableList<String> = Collections.synchronizedList(mutableListOf())

    override suspend fun onboarding(
        request: MacroOnboardingRequest,
        nowMillis: Long,
        zoneId: String,
    ) = real.onboarding(request.also { asked += it.localeID }, nowMillis, zoneId)
}

/**
 * The app on a phone in another language: its words are English, so the counts and dates in them are too, on the page and in a
 * sheet, and a number keeps the phone's own marks. Swift is told the phone's locale, whose region picks the first units. Stadig
 * Lift's test of the same name has what the two share: the text's size, the night, a turn and a change of language meanwhile.
 *
 * The phone's language is set as the app's own, in the system's settings: the app reads it as the phone's, and nothing else on the
 * device changes. Android has had that since 13.
 */
@SdkSuppress(minSdkVersion = Build.VERSION_CODES.TIRAMISU)
class PhoneLanguageTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val languages = context.getSystemService(LocaleManager::class.java)
    private var scenario: ActivityScenario<MainActivity>? = null

    @After
    fun putBack() {
        scenario?.close()
        phoneIn("")
    }

    private fun phoneIn(tags: String) {
        val asked = LocaleList.forLanguageTags(tags)
        languages.applicationLocales = asked
        // On the device's clock: the test's stands still while there's no page.
        val end = System.currentTimeMillis() + 15_000
        while (!hasHeardOf(asked)) {
            assertTrue("The app hears of $tags within 15 seconds", System.currentTimeMillis() < end)
            Thread.sleep(50)
        }
    }

    /** Android puts English before a language that nothing in the app has. None are the phone's own again. */
    private fun hasHeardOf(asked: LocaleList): Boolean {
        val heard = context.resources.configuration.locales
        if (asked.isEmpty) {
            return heard.size() == languages.systemLocales.size() &&
                heard[0] == languages.systemLocales[0]
        }
        return asked.indexOf(heard[0]) >= 0 && heard.indexOf(asked[0]) >= 0
    }

    private fun launch(vararg args: String) {
        val intent = Intent(context, MainActivity::class.java).putExtra("args", arrayOf("-inMemoryStore", *args))
        scenario = ActivityScenario.launch(intent)
    }

    /** [words] on a page in the app's own window, and in a sheet over it. */
    @OptIn(ExperimentalMaterial3Api::class)
    private fun show(words: @Composable () -> List<String>) {
        checkNotNull(scenario).onActivity { activity ->
            activity.setContent {
                MacroTheme {
                    Column {
                        BasicText(words().joinToString("\n"), Modifier.testTag("page"))
                        ModalBottomSheet(onDismissRequest = {}) {
                            BasicText(words().joinToString("\n"), Modifier.testTag("sheet"))
                        }
                    }
                }
            }
        }
        waitFor("sheet")
    }

    private fun waitFor(tag: String) =
        rule.waitUntil(timeoutMillis = 30_000) { rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty() }

    private fun assertInBothWindows(vararg expected: String) {
        for (window in WINDOWS) assertEquals("In the $window", expected.toList(), saidIn(window))
    }

    private fun saidIn(window: String): List<String> =
        rule
            .onNodeWithTag(window)
            .fetchSemanticsNode()
            .config[SemanticsProperties.Text]
            .joinToString { it.text }
            .split("\n")

    @Test
    fun countsAndDaysAreEnglishWhateverThePhonesLanguage() {
        for (phone in listOf("ar-EG", "fr-FR", "nb-NO")) {
            phoneIn(phone)
            launch()
            show {
                listOf(
                    pluralStringResource(SharedR.plurals.onboarding_days_a_week, 0, 0),
                    strings().plural(SharedR.plurals.onboarding_days_a_week, 1, 1),
                    stringResource(SharedR.string.today_assessment_day, 12, 14),
                    DayOfWeek.MONDAY.getDisplayName(TextStyle.FULL, textLocale()),
                )
            }
            assertInBothWindows("0 days a week", "1 day a week", "Assessment, day 12 of 14", "Monday")
            scenario?.close()
        }
    }

    /** With no space in them, since a phone's mark between thousands can be any of three. */
    @Test
    fun aNumberKeepsThePhonesMarksInEnglishDigits() {
        for ((phone, number) in listOf(
            "de-DE" to "2.670",
            "pt-BR" to "2.670",
            "ar-EG" to "2,670",
            "en-US" to "2,670",
        )) {
            phoneIn(phone)
            launch()
            show { listOf(MacroNumbers.whole(2670, numberLocale())) }
            assertInBothWindows(number)
            scenario?.close()
        }
    }

    /**
     * The activity takes a turn itself, so the language it was given as it was made has to last: on the page and in the sheet that's open. One
     * phone has a language that nothing here is in, with another behind it, and one has digits of its own.
     */
    @Test
    fun aTurnChangesNoWordAndNoNumber() {
        for (phone in listOf("nn-NO,en-US", "ar-EG")) {
            phoneIn(phone)
            launch()
            show {
                listOf(
                    if (LocalConfiguration.current.orientation ==
                        Configuration.ORIENTATION_LANDSCAPE
                    ) {
                        SIDE
                    } else {
                        UPRIGHT
                    },
                    pluralStringResource(SharedR.plurals.onboarding_days_a_week, 0, 0),
                    DayOfWeek.MONDAY.getDisplayName(TextStyle.FULL, textLocale()),
                    MacroNumbers.whole(2670, numberLocale()),
                    textLocale().toLanguageTag(),
                    numberLocale().toLanguageTag(),
                )
            }
            val words = saidIn("page").drop(1)
            assertEquals("On $phone", listOf("0 days a week", "Monday", "2,670"), words.take(3))
            assertInBothWindows(UPRIGHT, *words.toTypedArray())
            turnTo(ActivityInfo.SCREEN_ORIENTATION_LANDSCAPE, SIDE)
            assertInBothWindows(SIDE, *words.toTypedArray())
            turnTo(ActivityInfo.SCREEN_ORIENTATION_PORTRAIT, UPRIGHT)
            assertInBothWindows(UPRIGHT, *words.toTypedArray())
            scenario?.close()
        }
    }

    private fun turnTo(
        orientation: Int,
        says: String,
    ) {
        checkNotNull(scenario).onActivity { it.requestedOrientation = orientation }
        rule.waitUntil(timeoutMillis = 30_000) { WINDOWS.all { saidIn(it).first() == says } }
    }

    /** `-locale` is a phone's language for a test or a picture, so it goes wherever the phone's does. */
    @Test
    fun theLocaleArgumentReachesASheet() {
        launch("-locale", "pt-BR")
        show { listOf(MacroNumbers.whole(2670, numberLocale()), textLocale().toLanguageTag()) }
        assertInBothWindows("2.670", "en-BR")
    }

    /** The app's own pages and its sheet of years: no number in any is in the phone's digits. */
    @Test
    fun setupOnAnArabicPhoneHasNoOtherDigits() {
        phoneIn("ar-EG")
        launch("-onboardingStep", "start")
        waitFor("onboarding.kcal")
        assertNoOtherDigits()
        scenario?.close()
        launch("-onboardingStep", "about")
        waitFor("onboarding.birthYear")
        rule.onNodeWithTag("onboarding.birthYear").performScrollTo().performClick()
        waitFor("onboarding.birthYears")
        assertNoOtherDigits()
    }

    /** Brazil's marks aren't those of the English Android has for it, so a number that went by the window's language would show here. */
    @Test
    fun setupOnABrazilianPhoneHasItsMarks() {
        phoneIn("pt-BR")
        launch("-onboardingStep", "start")
        waitFor("onboarding.kcal")
        val said = saidInEveryWindow()
        assertTrue("There's a number over a thousand: $said", said.any { Regex("""[0-9]\.[0-9]{3}""") in it })
        assertEquals(emptyList<String>(), said.filter { Regex("""[0-9],[0-9]""") in it })
    }

    private fun assertNoOtherDigits() {
        val said = saidInEveryWindow()
        assertTrue("There are numbers: $said", said.any { words -> words.any { it in '0'..'9' } })
        assertEquals(emptyList<String>(), said.filter { words -> words.any { it.isDigit() && it !in '0'..'9' } })
    }

    private fun saidInEveryWindow(): List<String> {
        val says =
            SemanticsMatcher("says something") {
                it.config.getOrNull(SemanticsProperties.Text) != null ||
                    it.config.getOrNull(SemanticsProperties.ContentDescription) != null
            }
        return rule.onAllNodes(says, useUnmergedTree = true).fetchSemanticsNodes().flatMap { node ->
            node.config
                .getOrNull(SemanticsProperties.Text)
                .orEmpty()
                .map { it.text } + node.config.getOrNull(SemanticsProperties.ContentDescription).orEmpty()
        }
    }

    @Test
    fun swiftIsToldThePhonesLocale() {
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
        val bridge = KeepsTheLocales(RealMacroAppBridge("", catalogPath = { null }, region = { "US" }, inMemory = true))
        val model =
            MacroAppModel(bridge, System::currentTimeMillis, DeviceZone.zone, { DeviceZone.check().join() }, scope)
        try {
            for ((phone, argument) in listOf("ar-EG" to null, "nb-NO" to null, "en-US" to "nb-NO")) {
                phoneIn(phone)
                launch()
                bridge.asked.clear()
                checkNotNull(scenario).onActivity { activity ->
                    // Setup's own model is the activity's: this one is to be made anew.
                    activity.viewModelStore.clear()
                    activity.setContent {
                        MacroTheme {
                            RootScreen(
                                model,
                                LaunchArguments.NONE.copy(locale = argument),
                            )
                        }
                    }
                }
                rule.waitUntil(timeoutMillis = 30_000) { bridge.asked.isNotEmpty() }
                assertEquals(argument ?: phone, bridge.asked.first())
                scenario?.close()
            }
        } finally {
            model.close()
            scope.cancel()
        }
    }

    /**
     * Packaged foods sold where the phone is used come first, whatever language the app's words are in. For Nynorsk, which nothing here is in,
     * Android has the next language at the head of the configuration's list, and the first country there is that one's.
     */
    @Test
    fun theRegionIsOfTheLanguageTheyPutFirst() {
        fun region(tags: String): String {
            phoneIn(tags)
            // What else goes with the change is in the same turn of the main thread.
            InstrumentationRegistry.getInstrumentation().waitForIdleSync()
            return phoneRegion()
        }
        assertEquals("NO", region("nn-NO,en-US"))
        val heard = context.resources.configuration.locales
        assertEquals("Or it's no test", "en-US", heard[0].toLanguageTag())
        assertEquals("NO", region("nb-NO,en-US"))
        assertEquals("US", region("en-US,nn-NO"))
        assertEquals("English without a country", "NO", region("en,nn-NO"))
    }

    /** The process can live for days, so the foods are opened for the region at each start of the activity: chips are another food in Britain. */
    @Test
    fun aStartInAnotherLanguageHasItsRegionsFoods() {
        phoneIn("en-US")
        launch("-skipOnboarding")
        val app = (context.applicationContext as MacroApplication).model(MacroStoreChoice.InMemory, freshLaunch = false)

        fun chips(): String {
            val asked = MacroLoggerRequest("chips", day = null, pickedMillis = null, search = true)
            val answer = runBlocking { app.logger(asked) } as BridgeResult.Ok
            return checkNotNull(
                answer.value.groups.firstNotNullOfOrNull { group ->
                    group.rows.find { it.best }
                },
            ).fullName
        }

        /** Of the activity's own call, which is ahead of this one, or of this one. */
        fun changed(): Boolean = (runBlocking { app.openCatalogs() } as BridgeResult.Ok).value.changed
        assertTrue(chips(), "Potato chips" in chips())
        assertFalse("The app was opened for it", changed())
        assertEquals(0, app.catalogs.value)

        phoneIn("en-GB")
        rule.waitUntil(timeoutMillis = 30_000) { app.catalogs.value == 1 }
        assertTrue(chips(), "french fries" in chips())

        checkNotNull(scenario).recreate()
        assertFalse(changed())
        assertEquals("The same start again opens nothing", 1, app.catalogs.value)
    }

    private companion object {
        /** The app's own, and a sheet's over it. */
        val WINDOWS = listOf("page", "sheet")

        const val UPRIGHT = "Upright"
        const val SIDE = "On its side"
    }
}
