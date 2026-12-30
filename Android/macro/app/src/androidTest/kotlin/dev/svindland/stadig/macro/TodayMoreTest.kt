package dev.svindland.stadig.macro

import android.content.res.Configuration
import android.os.LocaleList
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroChoice
import dev.svindland.stadig.macro.shared.MacroDayState
import dev.svindland.stadig.macro.shared.MacroFitsRequest
import dev.svindland.stadig.macro.shared.MacroFoodRow
import dev.svindland.stadig.macro.shared.MacroLogRequest
import dev.svindland.stadig.macro.shared.MacroReceipt
import dev.svindland.stadig.macro.shared.MacroRelativeDay
import dev.svindland.stadig.macro.shared.MacroRelativeDays
import dev.svindland.stadig.macro.shared.MacroShapeRow
import dev.svindland.stadig.macro.shared.MacroTodayMore
import dev.svindland.stadig.macro.shared.MacroTodayState
import dev.svindland.stadig.macro.shared.MacroUpNextActions
import dev.svindland.stadig.macro.shared.MacroUpNextFood
import dev.svindland.stadig.macro.shared.MacroUpNextItem
import dev.svindland.stadig.macro.shared.MacroUpNextKinds
import dev.svindland.stadig.macro.shared.MacroVerdicts
import dev.svindland.stadig.macro.shared.MacroWeight
import dev.svindland.stadig.macro.shared.MacroWeightTile
import dev.svindland.stadig.macro.shared.MacroWeightTiles
import dev.svindland.stadig.macro.shared.logDay
import dev.svindland.stadig.macro.shared.todayMore
import dev.svindland.stadig.macro.today.TodayContent
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.Locale
import java.util.concurrent.CopyOnWriteArrayList

/** The real Swift bridge, noting what's sent to be logged of a row. */
private class Dinners(
    private val real: MacroAppBridge,
) : MacroAppBridge by real {
    val sent = CopyOnWriteArrayList<MacroFitsRequest>()

    override suspend fun logFits(
        request: MacroFitsRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> {
        sent += request
        return real.logFits(request, nowMillis, zoneId)
    }
}

/** What Today has besides its numbers, over the real Swift core at six in the evening, and over the longest words there are. */
class TodayMoreTest {
    private lateinit var bridge: Dinners

    @get:Rule(order = 0)
    val app = ModelRule { real -> Dinners(real).also { bridge = it } }

    @get:Rule(order = 1)
    val rule = createComposeRule()

    private fun open(
        vararg arguments: String,
        hour: Int = 18,
    ) {
        app.now += (hour - 12) * 3_600_000
        app.seed("-seedSampleData", "-seedPlan", *arguments)
        val parsed = LaunchArguments.parse(arguments.toList(), debug = true)
        show { RootScreen(app.model, parsed, clock = { app.now }) }
    }

    private fun show(
        fontScale: Float = 1f,
        width: Int? = null,
        density: Float? = null,
        content: @Composable () -> Unit,
    ) = rule.setContent {
        val base = LocalConfiguration.current
        val phones = remember(base) { Configuration(base).apply { setLocales(LocaleList(Locale.US)) } }
        CompositionLocalProvider(
            LocalConfiguration provides phones,
            LocalDensity provides Density(density ?: LocalDensity.current.density, fontScale),
        ) {
            val across = if (width == null) Modifier else Modifier.requiredWidth(width.dp).fillMaxHeight()
            MacroTheme { Box(across) { content() } }
        }
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitUntil(
        what: String = "It's as it should be",
        condition: () -> Boolean,
    ) = rule.waitUntil(what, READY_MILLIS, condition)

    private fun waitFor(tag: String) = waitUntil("$tag is there") { exists(tag) }

    private fun heard(tag: String): String {
        val config = rule.onNodeWithTag(tag).fetchSemanticsNode().config
        return config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString()
            ?: config.getOrNull(SemanticsProperties.Text).orEmpty().joinToString { it.text }
    }

    private fun more(): MacroTodayMore = runBlocking { (app.model.todayMore() as BridgeResult.Ok).value }

    private fun foods(): List<MacroFoodRow> =
        runBlocking { (app.model.logDay(MacroLogRequest(day = null, app.model.logVisit)) as BridgeResult.Ok).value }
            .items
            .flatMap { it.meal?.foods.orEmpty() }

    // MARK: What's waiting

    @Test
    fun anEmptyYesterdayIsOpenedOnTheLog() {
        open("-sampleEmptyYesterday")
        waitFor("today.upNext.0.action")
        val row = more().upNext.first()
        assertEquals(MacroUpNextKinds.CATCH_UP, row.kind)
        assertEquals("${row.title}. ${row.detail}", heard("today.upNext.0.words"))
        assertEquals("Catch up on yesterday", heard("today.upNext.0.action"))
        rule.letADoubleTapPass()
        rule.onNodeWithTag("today.upNext.0.action").performClick()
        waitFor("log.list")
        waitUntil { exists("log.date") && heard("log.date").startsWith("Tue") }
    }

    /** Both foods once for a double tap, and the row goes with them. Undo brings it back. */
    @Test
    fun whatFitsIsLoggedOnce() {
        open("-seedToday")
        waitFor("today.upNext.0.action")
        val at = more().upNext.indexOfFirst { it.kind == MacroUpNextKinds.WHAT_FITS }
        assertTrue("It's six, and there's food left", at >= 0)
        val row = more().upNext[at]
        val before = foods()
        rule.letADoubleTapPass()
        rule.reachOnToday("today.upNext.$at.action").performTouchInput {
            repeat(2) {
                down(center)
                up()
                advanceEventTime(60)
            }
        }
        waitFor("toast.undo")
        waitUntil { more().upNext.none { it.id == row.id } }
        assertEquals(row.foods.size, foods().size - before.size)
        assertEquals(listOf(row.id), bridge.sent.map { it.id })
        rule.letADoubleTapPass()
        rule.onNodeWithTag("toast.undo").performClick()
        waitUntil { foods().size == before.size }
        waitUntil { exists("today.upNext.$at.action") }
    }

    /** From three on, with the logger under its button, as nothing on the row says which food. */
    @Test
    fun theProteinToGoOpensTheLogger() {
        open("-seedToday", hour = 15)
        waitFor("today.upNext.0.action")
        val waiting = more().upNext
        val at = waiting.indexOfFirst { it.kind == MacroUpNextKinds.PROTEIN }
        assertTrue("It's three, and the day is behind: ${waiting.map { it.kind }}", at >= 0)
        assertEquals("Log some protein", heard("today.upNext.$at.action"))
        val before = foods()
        rule.letADoubleTapPass()
        rule.reachOnToday("today.upNext.$at.action").performClick()
        waitFor("logger.search")
        assertEquals("Its Log isn't What fits' Log", emptyList<MacroFitsRequest>(), bridge.sent)
        assertEquals(before, foods())
    }

    // MARK: The tile

    @Test
    fun theTileOpensTheWeighIn() {
        open()
        waitFor("today.glance.weight")
        val said = heard("today.glance.weight")
        assertTrue(said, said.startsWith("Weight, ") && said.endsWith("Opens the weigh-in"))
        rule.letADoubleTapPass()
        rule.reachOnToday("today.glance.weight").performClick()
        waitFor("weighIn.value")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("weighIn.cancel").performClick()
        waitUntil { !exists("weighIn.sheet") }
    }

    // MARK: The day's mark

    @Test
    fun aMarkIsSetAndTakenBack() {
        open("-seedToday")
        waitFor("today.dayState.partial")
        assertEquals(null, more().dayState?.chosen)
        val partial = rule.reachOnToday("today.dayState.partial").assertIsNotSelected()
        assertEquals("Done logging today? Partly logged", heard("today.dayState.partial"))
        rule.letADoubleTapPass()
        partial.performClick()
        waitUntil { more().dayState?.chosen == "partial" }
        waitUntil { runCatching { partial.assertIsSelected() }.isSuccess }
        assertFalse("There's nothing to say of it", exists("toast"))
        rule.letADoubleTapPass()
        partial.performClick()
        waitUntil { more().dayState?.chosen == null }
        waitUntil { runCatching { partial.assertIsNotSelected() }.isSuccess }
    }

    /** Under a day that's over, by the other question. */
    @Test
    fun aPastDaysMarkIsUnderItsFood() {
        open("-tab", "log", "-daysAgo", "1")
        waitFor("log.list")
        waitUntil { runCatching { scrollLogTo("today.dayState.complete") }.isSuccess }
        rule.onNodeWithTag("today.dayState.complete").assertIsSelected()
        assertEquals("How complete is this day? Complete", heard("today.dayState.complete"))
        rule.letADoubleTapPass()
        rule.onNodeWithTag("today.dayState.partial").performClick()
        // Only a whole day has nothing left to catch up on: a usual meal comes in over the mark, and can take it out of sight.
        waitUntil {
            runCatching {
                scrollLogTo("today.dayState.partial")
                rule.onNodeWithTag("today.dayState.partial").assertIsSelected()
            }.isSuccess
        }
        rule.onNodeWithTag("today.dayState.complete").assertIsNotSelected()
    }

    private fun scrollLogTo(tag: String) =
        rule.onNodeWithTag("log.list").performScrollToNode(hasTestTag(tag) and isPlaced)

    // MARK: Its size

    private fun longest(
        fontScale: Float,
        width: Int,
    ) {
        app.seed("-seedSampleData", "-seedPlan")
        val screen = runBlocking { (app.model.today() as BridgeResult.Ok).value }
        show(fontScale, width) {
            TodayContent(
                MacroTodayState(screen, null, LONGEST),
                emptySet(),
                emptyMap(),
                todayTaps(),
            )
        }
        waitFor("today.upNext")
    }

    @Test
    fun theLongestWordsFitASmallPhone() {
        longest(fontScale = 1f, width = 320)
        rule.assertNothingIsCut(atLeast = 40)
    }

    @Test
    fun theLongestWordsFitASmallPhoneAtTwiceTheFont() {
        longest(fontScale = 2f, width = 320)
        rule.assertNothingIsCut(atLeast = 40)
    }

    /** 360 dp across, as so many phones are: a question's answers are on one line, though Up next's card is narrower than Plan's. */
    @Test
    fun aQuestionsAnswersShareALineOnAUsualPhone() {
        app.seed("-seedSampleData", "-seedPlan", "-seedCheckIn")
        val screen = runBlocking { (app.model.today() as BridgeResult.Ok).value }
        val more = more()
        // As sharp as those are too: a width is rounded up to a whole pixel, which are few on the emulator.
        show(width = 360, density = 3f) {
            TodayContent(MacroTodayState(screen, null, more), emptySet(), emptyMap(), todayTaps())
        }
        waitFor("today.upNext")
        val questions = more.upNext.firstNotNullOf { it.questions }.questions
        for (question in questions) {
            val chips = question.choices.map { rule.onNodeWithTag("checkIn.${question.id}.${it.id}") }
            val tops = chips.map { it.fetchSemanticsNode().positionInRoot.y }
            assertEquals("${question.text} $tops", 1, tops.distinct().size)
        }
        assertEquals(3, questions.size)
    }

    /** What the letters and signs of a row stand for, and one phrase for the tile. */
    @Test
    fun aReaderHearsWhatTheSignsStandFor() {
        longest(fontScale = 1f, width = 320)
        assertEquals(
            "What fits tonight. Skyr with blueberries and Chicken and rice, 1,225 kcal, leaves 1,035 kcal",
            heard("today.upNext.1.words"),
        )
        assertEquals(
            "Log Skyr with blueberries and Chicken and rice, 1,225 kcal",
            heard("today.upNext.1.action"),
        )
        assertTrue(heard("today.glance.weight").startsWith("Weight, 182.4 lb, −1.25 a week, slower than planned"))
    }

    private companion object {
        val LONGEST =
            MacroTodayMore(
                revision = 1,
                upNext =
                    listOf(
                        MacroUpNextItem(
                            id = "yesterday-2026-12-15",
                            kind = MacroUpNextKinds.CATCH_UP,
                            actions = listOf(MacroUpNextActions.CATCH_UP),
                            title = "Yesterday is empty",
                            detail = "An unlogged day is unknown, not a miss.",
                            of = null,
                            day = "2026-12-15",
                            said = null,
                            foods = emptyList(),
                            kcal = null,
                            leaves = null,
                            change = null,
                            questions = null,
                            overLimit = null,
                            onTarget = false,
                        ),
                        MacroUpNextItem(
                            id = "1",
                            kind = MacroUpNextKinds.WHAT_FITS,
                            actions = listOf(MacroUpNextActions.LOG),
                            title = null,
                            detail = null,
                            of = null,
                            day = null,
                            said = null,
                            foods =
                                listOf("Skyr with blueberries", "Chicken and rice")
                                    .map { MacroUpNextFood(title = it, short = it, fullName = it) },
                            kcal = 1_225,
                            leaves = 1_035,
                            change = null,
                            questions = null,
                            overLimit = null,
                            onTarget = false,
                        ),
                    ),
                weight =
                    MacroWeightTile(
                        kind = MacroWeightTiles.WEIGHED,
                        weight = MacroWeight("182.4", "lb"),
                        day = MacroRelativeDay(day = "2026-12-16", said = MacroRelativeDays.DATE),
                        weekly = MacroWeight("-1.25", "lb"),
                        verdict = MacroVerdicts.SLOWER,
                        pace = "slower than planned",
                        paceShort = "slower",
                    ),
                dayState =
                    MacroDayState(
                        day = "2026-12-16",
                        chosen = "partial",
                        choices = listOf(MacroChoice("complete", "Complete"), MacroChoice("partial", "Partly logged")),
                    ),
                shape = MacroShapeRow(axes = emptyList(), known = emptyList()),
            )
    }
}
