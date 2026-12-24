package dev.svindland.stadig.lift

import android.app.LocaleManager
import android.app.UiModeManager
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.os.Build
import android.os.LocaleList
import android.os.ParcelFileDescriptor
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.DatePicker
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.LayoutDirection
import androidx.test.core.app.ActivityScenario
import androidx.test.filters.SdkSuppress
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.clockHas24Hours
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.shared.DayText
import dev.svindland.stadig.lift.shared.formatNumber
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.time.DayOfWeek
import java.time.format.TextStyle
import java.util.Locale
import dev.svindland.stadig.lift.shared.R as SharedR

/**
 * The app on a phone in another language: its words are English, so what stands in them is too, on the page and in a sheet, which
 * is a window of its own. The counts are in English's digits and by English's rules for one and many, whatever the phone's are; a
 * number keeps the phone's own marks. What else the person has set (text size, the night, the way the phone is held) is still theirs.
 *
 * The phone's language is set as the app's own, in the system's settings: the app reads it as the phone's, and nothing else on the
 * device changes. Android has had that since 13.
 *
 * The text's size is the one thing here that's set for the whole device, and put back after. Elsewhere a test gives its page a density of
 * its own, but what's asked here is whether Android's setting gets through to the activity, and nothing smaller than the setting says so.
 * If a run is killed meanwhile: `adb shell settings put system font_scale 1.0`.
 */
@SdkSuppress(minSdkVersion = Build.VERSION_CODES.TIRAMISU)
class PhoneLanguageTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context = instrumentation.targetContext
    private val languages = context.getSystemService(LocaleManager::class.java)
    private var scenario: ActivityScenario<MainActivity>? = null

    @After
    fun putBack() {
        scenario?.close()
        phoneIn("")
    }

    /** [tags] are the person's languages, the first one first. */
    private fun phoneIn(tags: String) {
        languages.applicationLocales = LocaleList.forLanguageTags(tags)
        val own = tags.substringBefore(',').ifEmpty { languages.systemLocales[0].toLanguageTag() }
        waitUntil("The app hears of $own") {
            context.resources.configuration.locales[0]
                .toLanguageTag() == own
        }
    }

    /** Waits on the device and not on the test's clock, which stands still while there's no page. */
    private fun waitUntil(
        what: String,
        done: () -> Boolean,
    ) {
        val end = System.currentTimeMillis() + 15_000
        while (!done()) {
            assertTrue("$what, within 15 seconds", System.currentTimeMillis() < end)
            Thread.sleep(50)
        }
    }

    private fun launch(vararg args: String) {
        val intent =
            Intent(
                context,
                MainActivity::class.java,
            ).putExtra("args", arrayOf("-inMemoryStore", "-uiTesting", *args))
        scenario = ActivityScenario.launch(intent)
    }

    /** What the activity's resources go by now. */
    private fun configuration(): Configuration {
        var found: Configuration? = null
        checkNotNull(scenario).onActivity { found = Configuration(it.resources.configuration) }
        return checkNotNull(found)
    }

    /** [words] on a page in the app's own window, and in a sheet over it. */
    @OptIn(ExperimentalMaterial3Api::class)
    private fun show(words: @Composable () -> List<String>) {
        checkNotNull(scenario).onActivity { activity ->
            activity.setContent {
                StadigTheme(accent = Ink.lift) {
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
        for (window in listOf("page", "sheet")) {
            val said =
                rule
                    .onNodeWithTag(window)
                    .fetchSemanticsNode()
                    .config[SemanticsProperties.Text]
                    .joinToString { it.text }
            assertEquals("In the $window", expected.toList(), said.split("\n"))
        }
    }

    private fun showCountsAndADate() =
        show {
            listOf(
                pluralStringResource(SharedR.plurals.activity_rounds, 0, 0),
                strings().plural(SharedR.plurals.activity_rounds, 1, 1),
                stringResource(SharedR.string.live_header_pick_weight, 12),
                DayText.day("2026-12-14", dayPatterns(), textLocale()),
            )
        }

    private fun english(date: String) =
        arrayOf("0 sparring rounds", "1 sparring round", "Pick a weight you think you can do for 12", date)

    @Test
    fun onAnArabicPhoneCountsAndDatesAreEnglish() {
        phoneIn("ar-EG")
        launch()
        showCountsAndADate()
        assertInBothWindows(*english("Mon, Dec 14"))
        for (window in listOf("page", "sheet")) {
            val node = rule.onNodeWithTag(window).fetchSemanticsNode()
            assertEquals("The $window", LayoutDirection.Ltr, node.layoutInfo.layoutDirection)
        }
    }

    @Test
    fun onAFrenchPhoneNoneIsMany() {
        phoneIn("fr-FR")
        launch()
        showCountsAndADate()
        assertInBothWindows(*english("Mon, 14 Dec"))
    }

    @Test
    fun soTheyAreOnANorwegianPhone() {
        phoneIn("nb-NO")
        launch()
        showCountsAndADate()
        assertInBothWindows(*english("Mon, 14 Dec"))
    }

    /** iOS's `en_NO` too has the region's marks. Android has English for some regions only, and for the rest the phone's own are kept. */
    @Test
    fun aNumberKeepsThePhonesMarksInEnglishDigits() {
        for ((phone, number) in listOf(
            "nb-NO" to "82,5",
            "fr-FR" to "82,5",
            "pt-BR" to "82,5",
            "ar-EG" to "82.5",
            "en-US" to "82.5",
        )) {
            phoneIn(phone)
            launch()
            show { listOf(formatNumber(82.5, 1, numberLocale())) }
            assertInBothWindows(number)
            scenario?.close()
        }
    }

    /** A second language whose digits they've picked: the phone is still Norwegian, in its marks, its dates and its week. */
    @Test
    fun aSecondLanguageIsntTakenForTheFirst() {
        phoneIn("nb-NO,ar-EG-u-nu-latn")
        launch()
        show { listOf(formatNumber(82.5, 1, numberLocale()), DayText.day("2026-12-14", dayPatterns(), textLocale())) }
        assertInBothWindows("82,5", "Mon, 14 Dec")
        assertEquals("NO", configuration().locales[0].country)
    }

    /** Material's own calendar, as a sheet has it. The region says which day is first, unless the person has. */
    @OptIn(ExperimentalMaterial3Api::class)
    @Test
    fun theDatePickersWeekStartsOnThePersonsFirstDay() {
        for ((phone, first) in listOf(
            "nb-NO" to "Monday",
            "nb-NO-u-fw-sun" to "Sunday",
            "en-US" to "Sunday",
            "en-US-u-fw-mon" to "Monday",
        )) {
            phoneIn(phone)
            launch()
            checkNotNull(scenario).onActivity { activity ->
                activity.setContent {
                    StadigTheme(accent = Ink.lift) {
                        ModalBottomSheet(onDismissRequest = {}) { DatePicker(rememberDatePickerState()) }
                    }
                }
            }
            rule.waitUntil(timeoutMillis = 30_000) { columns().size == 7 }
            assertEquals("On a phone in $phone", first, columns().minBy { it.value }.key)
            scenario?.close()
        }
    }

    /** Where the calendar has each day of the week, by the name a reader says. */
    private fun columns(): Map<String, Float> =
        DayOfWeek.entries
            .map { it.getDisplayName(TextStyle.FULL, Locale.ENGLISH) }
            .mapNotNull { day ->
                val found = rule.onAllNodesWithContentDescription(day, useUnmergedTree = true).fetchSemanticsNodes()
                found.firstOrNull()?.let { day to it.positionInRoot.x }
            }.toMap()

    /** `-locale` is a phone's language for a test or a picture, so it goes wherever the phone's does. */
    @Test
    fun theLocaleArgumentReachesASheet() {
        launch("-locale", "pt-BR")
        show { listOf(formatNumber(1601.5, 1, numberLocale()), textLocale().toLanguageTag()) }
        assertInBothWindows("1.601,5", "en-BR")
    }

    /** A phone whose own language has a clock of twelve hours, where English in its region has twenty-four. */
    @Test
    fun theClockIsThePhones() {
        phoneIn("nb-NO-u-hc-h12")
        launch()
        show { listOf(clockHas24Hours().toString()) }
        assertInBothWindows("false")
        scenario?.close()
        phoneIn("nb-NO")
        launch()
        show { listOf(clockHas24Hours().toString()) }
        assertInBothWindows("true")
        scenario?.close()
        // As `-locale` has it, whatever the phone's is.
        for ((phone, hours) in listOf("en-US" to "false", "fr-FR" to "true")) {
            launch("-locale", phone)
            show { listOf(clockHas24Hours().toString()) }
            assertInBothWindows(hours)
            scenario?.close()
        }
    }

    /** The app's own page and sheet: no number in either is in the phone's digits. */
    @Test
    fun theSessionOnAnArabicPhoneHasNoOtherDigits() {
        phoneIn("ar-EG")
        launch("-skipOnboarding", "-startSession", "-sessionAt", "set")
        waitFor("logger.ratingRed")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("logger.ratingRed").performClick()
        waitFor("logger.missedSheet")
        val said = saidInEveryWindow()
        assertTrue("There are numbers: $said", said.any { words -> words.any { it in '0'..'9' } })
        assertEquals(emptyList<String>(), said.filter { words -> words.any { it.isDigit() && it !in '0'..'9' } })
    }

    /** Brazil's marks aren't those of the English Android has for it, so a number that went by the window's language would show here. */
    @Test
    fun theSessionOnABrazilianPhoneHasItsMarks() {
        phoneIn("pt-BR")
        launch("-skipOnboarding", "-startSession", "-sessionAt", "set")
        waitFor("logger.ratingRed")
        val said = saidInEveryWindow()
        assertTrue("There's a number with a decimal: $said", said.any { Regex("""[0-9],[0-9]""") in it })
        assertEquals(emptyList<String>(), said.filter { Regex("""[0-9]\.[0-9]""") in it })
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

    private fun assertFollowed(
        what: String,
        language: String,
        done: (Configuration) -> Boolean,
    ) {
        waitUntil(what) { done(configuration()) }
        assertEquals(language, configuration().locales[0].toLanguageTag())
    }

    @Test
    fun aLanguageChangedMeanwhileIsFollowed() {
        phoneIn("nb-NO")
        launch()
        assertFollowed("English in Norway", "en-NO") { it.locales[0].country == "NO" }
        phoneIn("ar-EG")
        assertFollowed("English in Egypt", "en-EG") { it.locales[0].country == "EG" }
        showCountsAndADate()
        assertInBothWindows(*english("Mon, Dec 14"))
    }

    @Test
    fun theTextsSizeIsThePersonsAndFollowed() {
        phoneIn("nb-NO")
        launch()
        val usual = configuration().fontScale
        try {
            shell("settings put system font_scale 2.0")
            assertFollowed("The text is twice as large", "en-NO") { it.fontScale == 2f }
        } finally {
            shell("settings put system font_scale $usual")
        }
        assertFollowed("The text is as it was", "en-NO") { it.fontScale == usual }
    }

    /** The night is set for this app alone, as its language is. */
    @Test
    fun theNightIsThePersonsAndFollowed() {
        phoneIn("nb-NO")
        launch()
        val modes = context.getSystemService(UiModeManager::class.java)
        try {
            modes.setApplicationNightMode(UiModeManager.MODE_NIGHT_YES)
            assertFollowed("It's night", "en-NO") { it.isNightModeActive }
            modes.setApplicationNightMode(UiModeManager.MODE_NIGHT_NO)
            assertFollowed("It's day", "en-NO") { !it.isNightModeActive }
        } finally {
            modes.setApplicationNightMode(UiModeManager.MODE_NIGHT_AUTO)
        }
    }

    @Test
    fun aTurnOfThePhoneIsFollowed() {
        phoneIn("nb-NO")
        launch()
        checkNotNull(scenario).onActivity { it.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_LANDSCAPE }
        assertFollowed("It lies on its side", "en-NO") {
            it.orientation == Configuration.ORIENTATION_LANDSCAPE &&
                it.screenWidthDp > it.screenHeightDp
        }
    }

    /** A shell command as the shell runs it, read to its end so it has finished when this returns. */
    private fun shell(command: String) {
        val output = instrumentation.uiAutomation.executeShellCommand(command)
        val said = ParcelFileDescriptor.AutoCloseInputStream(output).use { it.readBytes().decodeToString() }
        assertEquals("$command says nothing", "", said)
    }
}
