package dev.svindland.stadig.macro

import android.content.res.Configuration
import android.os.LocaleList
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.macro.catalog.CatalogFile
import dev.svindland.stadig.macro.shared.MacroAppModel
import dev.svindland.stadig.macro.shared.MacroChangePlanViewModel
import dev.svindland.stadig.macro.shared.MacroKinds
import dev.svindland.stadig.macro.shared.MacroReadings
import dev.svindland.stadig.macro.shared.MacroTimings
import dev.svindland.stadig.macro.shared.MacroTodayGrams
import dev.svindland.stadig.macro.shared.MacroTodayHero
import dev.svindland.stadig.macro.shared.MacroTodayPlace
import dev.svindland.stadig.macro.shared.MacroTodayPlaces
import dev.svindland.stadig.macro.shared.MacroTodayScreen
import dev.svindland.stadig.macro.shared.MacroTodayState
import dev.svindland.stadig.macro.shared.MacroTodayViewModel
import dev.svindland.stadig.macro.shared.MacroTodayWeek
import dev.svindland.stadig.macro.shared.MacroWeekAnswersViewModel
import dev.svindland.stadig.macro.shared.MacroWeekAverage
import dev.svindland.stadig.macro.shared.MacroWeekDay
import dev.svindland.stadig.macro.shared.MacroWeekLine
import dev.svindland.stadig.macro.shared.MacroWeekLines
import dev.svindland.stadig.macro.shared.RealMacroAppBridge
import dev.svindland.stadig.macro.today.TodayContent
import dev.svindland.stadig.macro.today.TodayPage
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.DeviceZone
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.io.File
import java.util.Locale
import java.util.UUID

/**
 * Today on a device: over the real Swift app model in memory, with the sample person and on the first day, and over a screen of
 * the test's own for what neither has.
 */
class TodayPageTest {
    @get:Rule
    val rule = createComposeRule()

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val folder = File(context.noBackupFilesDir, "today-test-${UUID.randomUUID()}")
    private val catalog = CatalogFile(folder, "test") { context.assets.open("usda.db") }
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var model: MacroAppModel? = null

    @After
    fun letGo() {
        model?.close()
        scope.cancel()
        folder.deleteRecursively()
    }

    /** The app's model at [NOW], made ready by [fill] before the page asks it for anything. */
    private fun ready(fill: suspend (MacroAppModel) -> Unit): MacroAppModel {
        val built =
            MacroAppModel(
                RealMacroAppBridge("", catalogPath = catalog::path, region = { "US" }, inMemory = true),
                { NOW },
                DeviceZone.zone,
                { DeviceZone.check().join() },
                scope,
            )
        model = built
        runBlocking { fill(built) }
        return built
    }

    private fun sample(): MacroAppModel = ready { it.debugSeed(PLANNED_SAMPLE) }

    private fun firstDay(): MacroAppModel = ready { it.skipOnboarding() }

    private fun host(
        model: MacroAppModel,
        fontScale: Float = 1f,
        width: Int? = null,
    ) {
        val viewModel = MacroTodayViewModel(model)
        val changing = MacroChangePlanViewModel(model)
        val week = MacroWeekAnswersViewModel(model)
        show(fontScale, width) {
            TodayPage(
                viewModel,
                changing,
                week,
                onOpenDay = {},
                onWeighIn = {},
                onTrend = {},
                onShape = {},
                onPlan = {},
                onReplan = {},
                onLogger = {},
            )
        }
        // The first call loads the Swift libraries: a slow emulator takes a while.
        rule.waitUntil(timeoutMillis = 60_000) { count("today.calories") == 1 }
    }

    private fun host(
        screen: MacroTodayScreen,
        fontScale: Float = 1f,
        width: Int? = null,
        locale: Locale = Locale.US,
    ) = show(
        fontScale,
        width,
        locale,
    ) { TodayContent(MacroTodayState(screen, null), emptySet(), emptyMap(), todayTaps()) }

    /** [content] on an American phone, at a font scale and, for a small phone, no wider than [width]. */
    private fun show(
        fontScale: Float,
        width: Int?,
        locale: Locale = Locale.US,
        content: @Composable () -> Unit,
    ) {
        rule.setContent {
            val base = LocalConfiguration.current
            val phones = remember(base) { Configuration(base).apply { setLocales(LocaleList(locale)) } }
            CompositionLocalProvider(
                LocalConfiguration provides phones,
                LocalDensity provides Density(LocalDensity.current.density, fontScale),
            ) {
                MacroTheme {
                    Box(if (width == null) Modifier else Modifier.width(width.dp).fillMaxHeight()) { content() }
                }
            }
        }
    }

    private fun count(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().size

    /** What a screen reader hears of the node: its texts, in order. */
    private fun heard(tag: String): String {
        val config = rule.onNodeWithTag(tag).fetchSemanticsNode().config
        assertEquals("$tag is said twice", null, config.getOrNull(SemanticsProperties.ContentDescription))
        return config.getOrNull(SemanticsProperties.Text).orEmpty().joinToString { it.text }
    }

    /** A day of this week, before what a tap on it does. */
    private fun heardDay(index: Int): String {
        val config = rule.onNodeWithTag("today.thisWeek.day.$index").fetchSemanticsNode().config
        val said = config.getOrNull(SemanticsProperties.ContentDescription).orEmpty().joinToString()
        assertTrue(said, said.endsWith(". Opens the day on Log"))
        return said.removeSuffix(". Opens the day on Log")
    }

    private fun top(macro: String): Float {
        val node = rule.onNodeWithText("$macro, ", substring = true).fetchSemanticsNode()
        return node.boundsInRoot.top
    }

    // MARK: The sample person

    @Test
    fun theSampleSaysWhatsLeft() {
        host(sample())
        val calories = heard("today.calories")
        assertTrue(calories, Regex("""[\d,]+ kcal (left|over)""").matches(calories))
        val under = heard("today.eatenOfTarget")
        assertTrue(under, Regex("""[\d,]+ eaten( · [\d,]+ planned)?, [\d,]+ target""").matches(under))
        assertTrue(heard("today.date"), Regex("""\w{3}, \w{3} \d+ · .+, week 1 of \d+""").matches(heard("today.date")))
        for (index in 0..6) assertEquals(1, count("today.thisWeek.day.$index"))
        rule.onAllNodesWithTag("today.thisWeek.day.7").assertCountEquals(0)
        assertEquals("One day is today", 1, (0..6).count { heardDay(it).startsWith("Today, ") })
        assertTrue(Regex("""[\d,]+ kcal, a day · .+""").matches(heard("today.thisWeek.kcal")))
        assertTrue(Regex("""[\d,]+ g protein, a day, of \d+ g""").matches(heard("today.thisWeek.protein")))
    }

    // MARK: The first day

    @Test
    fun theFirstDayHasNothingEaten() {
        host(firstDay())
        assertEquals("0 kcal eaten", heard("today.calories"))
        assertEquals(
            "Eat as you normally do and log everything. No deficit or surplus yet.",
            heard("today.targetsNote"),
        )
        assertTrue(heard("today.date"), heard("today.date").endsWith(" · Assessment, day 1 of 21"))
        // No target to draw a ruler to, and no day that says anything to average.
        for (tag in listOf("today.eatenOfTarget", "today.thisWeek.kcal", "today.thisWeek.protein")) {
            assertEquals(tag, 0, count(tag))
        }
        assertEquals(1, count("today.thisWeek.day.6"))
    }

    // MARK: What a screen reader hears

    @Test
    fun everyPartIsOnePhrase() {
        host(OVER)
        assertEquals("Wed, Dec 16 · Mini-cut, maintenance week", heard("today.date"))
        assertEquals("12,345 kcal over", heard("today.calories"))
        assertEquals("14,545 eaten · 1,624 planned, 2,200 target", heard("today.eatenOfTarget"))
        for (macro in listOf("Protein, 0 g left of 180 g", "Carbs, 1130 g logged", "Fat, 60 g left of 60 g")) {
            rule.onNodeWithText(macro).assertExists()
        }
        assertEquals("Monday, 2,180 kcal, target 2,200", heardDay(0))
        assertEquals("Today, 14,545 kcal so far, 1,624 planned, target 2,200", heardDay(2))
        assertEquals("Friday, nothing yet, target 2,200", heardDay(4))
        assertEquals("12,981 kcal, a day · 2 logged, 5 planned", heard("today.thisWeek.kcal"))
        assertEquals("1,157 g protein, a day, of 180 g", heard("today.thisWeek.protein"))
    }

    /** Its own digits are others, and the text is English: so are the numbers the page writes in it. */
    @Test
    fun anArabicPhonesNumbersAreTheTexts() {
        host(OVER, locale = Locale.forLanguageTag("ar-EG"))
        assertEquals("12,345 kcal over", heard("today.calories"))
        assertEquals("14,545 eaten · 1,624 planned, 2,200 target", heard("today.eatenOfTarget"))
        assertEquals("Monday, 2,180 kcal, target 2,200", heardDay(0))
        assertTrue(heard("today.thisWeek.kcal"), heard("today.thisWeek.kcal").startsWith("12,981 kcal, "))
        assertTrue(heard("today.thisWeek.protein"), heard("today.thisWeek.protein").startsWith("1,157 g protein, "))
    }

    /** The marks are the phone's own, which its English doesn't have: Android knows no English for Brazil. The days are English. */
    @Test
    fun aBrazilianPhonesNumbersHaveItsMarks() {
        host(OVER, locale = Locale.forLanguageTag("pt-BR"))
        assertEquals("12.345 kcal over", heard("today.calories"))
        assertEquals("14.545 eaten · 1.624 planned, 2.200 target", heard("today.eatenOfTarget"))
        assertEquals("Monday, 2.180 kcal, target 2.200", heardDay(0))
        assertTrue(heard("today.thisWeek.kcal"), heard("today.thisWeek.kcal").startsWith("12.981 kcal, "))
        assertTrue(heard("today.thisWeek.protein"), heard("today.thisWeek.protein").startsWith("1.157 g protein, "))
    }

    @Test
    fun proteinAloneKeepsItsThird() {
        host(OVER.copy(hero = OVER.hero.copy(macros = OVER.hero.macros.take(1))))
        rule.onAllNodesWithText("Carbs", substring = true).assertCountEquals(0)
        val page = rule.onNodeWithTag("today.screen").fetchSemanticsNode().boundsInRoot
        val protein = rule.onNodeWithText("Protein, 0 g left of 180 g").fetchSemanticsNode().boundsInRoot
        assertTrue("$protein of $page", protein.width < page.width / 2)
    }

    // MARK: Large text

    @Test
    fun theSampleIsWholeAtTwiceTheFont() {
        host(sample(), fontScale = 2f)
        rule.assertNothingIsCut(atLeast = 30)
    }

    @Test
    fun theFirstDayIsWholeAtTwiceTheFont() {
        host(firstDay(), fontScale = 2f)
        rule.assertNothingIsCut(atLeast = 24)
    }

    @Test
    fun theLongestNumbersFitASmallPhone() {
        host(OVER, width = 320)
        rule.assertNothingIsCut(atLeast = 30)
        assertEquals("The macros share a line", top("Protein"), top("Fat"), 0.5f)
    }

    /** Just under the size where everything stacks: the macros already do, as a third of this phone is too narrow for them. */
    @Test
    fun theLongestNumbersFitJustBeforeTheyStack() {
        host(OVER, fontScale = 1.45f, width = 320)
        rule.assertNothingIsCut(atLeast = 30)
    }

    @Test
    fun theLongestNumbersFitASmallPhoneAtTwiceTheFont() {
        host(OVER, fontScale = 2f, width = 320)
        rule.assertNothingIsCut(atLeast = 30)
    }

    // MARK: A failure

    @Test
    fun aFailureKeepsThePageAndOffersToTryAgain() {
        var tries = 0
        show(fontScale = 1f, width = null) {
            TodayContent(
                MacroTodayState(OVER, BridgeProblem.Unexpected),
                emptySet(),
                emptyMap(),
                todayTaps(retry = {
                    tries +=
                        1
                }),
            )
        }
        assertEquals("12,345 kcal over", heard("today.calories"))
        rule.onNodeWithTag("today.retry").performClick()
        rule.runOnIdle { assertEquals(1, tries) }
    }

    private companion object {
        /** 16 December 2026, 17:00 UTC: a Wednesday in every zone an emulator is likely to be in. */
        const val NOW = 1_797_440_400_000L

        /** `-seedSampleData -seedPlan -seedToday`. */
        val PLANNED_SAMPLE = NO_SEED.copy(sample = true, plan = true, today = true)

        private fun day(
            day: Int,
            timing: String,
            eaten: Int = 0,
            planned: Int? = null,
            eatenShare: Double = 0.0,
            totalShare: Double = eatenShare,
        ) = MacroWeekDay("2026-12-$day", timing, eaten, planned, eaten > 0, 2200, eatenShare, totalShare, 0.8)

        /** Far over, on every number at once: the longest there are to fit. */
        val OVER =
            MacroTodayScreen(
                day = "2026-12-16",
                place = MacroTodayPlace(MacroTodayPlaces.MINI_CUT_MAINTENANCE, label = null, number = null, of = null),
                hero =
                    MacroTodayHero(
                        calories = 12_345,
                        reading = MacroReadings.OVER,
                        eaten = 14_545,
                        planned = 1624,
                        target = 2200,
                        fraction = 1.0,
                        note = "Maintenance this week, to end the mini-cut. The next phase starts on Monday.",
                        macros =
                            listOf(
                                MacroTodayGrams(MacroKinds.PROTEIN, 1240, MacroReadings.OVER, 0, 180, 1.0),
                                MacroTodayGrams(MacroKinds.CARBS, 1130, MacroReadings.LOGGED, null, null, 0.0),
                                MacroTodayGrams(MacroKinds.FAT, 60, MacroReadings.LEFT, 60, 60, 0.0),
                            ),
                    ),
                week =
                    MacroTodayWeek(
                        line = MacroWeekLine(MacroWeekLines.EACH_DAY, null),
                        days =
                            listOf(
                                day(14, MacroTimings.PAST, eaten = 2180, eatenShare = 0.8),
                                day(15, MacroTimings.PAST),
                                day(
                                    16,
                                    MacroTimings.TODAY,
                                    eaten = 14_545,
                                    planned = 1624,
                                    eatenShare = 0.9,
                                    totalShare = 1.0,
                                ),
                                day(17, MacroTimings.AHEAD, planned = 1900, totalShare = 0.7),
                                day(18, MacroTimings.AHEAD),
                                day(19, MacroTimings.AHEAD),
                                day(20, MacroTimings.AHEAD),
                            ),
                        average =
                            MacroWeekAverage(
                                kcal = 12_981,
                                logged = 2,
                                planned = 5,
                                protein = 1157,
                                proteinTarget = 180,
                            ),
                    ),
            )
    }
}
