package dev.svindland.stadig.macro

import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertHasClickAction
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasAnyDescendant
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasScrollAction
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performCustomAccessibilityActionWithLabel
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipe
import androidx.compose.ui.test.swipeLeft
import androidx.compose.ui.test.swipeRight
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.SavedStateHandle
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.rememberRowsFocus
import dev.svindland.stadig.macro.log.HourSlots
import dev.svindland.stadig.macro.log.LogPage
import dev.svindland.stadig.macro.log.logFormat
import dev.svindland.stadig.macro.shared.MacroAgainRequest
import dev.svindland.stadig.macro.shared.MacroAmountViewModel
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroAppState
import dev.svindland.stadig.macro.shared.MacroAppStatus
import dev.svindland.stadig.macro.shared.MacroDayItem
import dev.svindland.stadig.macro.shared.MacroDayItems
import dev.svindland.stadig.macro.shared.MacroFoodRow
import dev.svindland.stadig.macro.shared.MacroFoodsRequest
import dev.svindland.stadig.macro.shared.MacroHours
import dev.svindland.stadig.macro.shared.MacroLogDay
import dev.svindland.stadig.macro.shared.MacroLogRequest
import dev.svindland.stadig.macro.shared.MacroLogViewModel
import dev.svindland.stadig.macro.shared.MacroNowChips
import dev.svindland.stadig.macro.shared.MacroPlaceIntents
import dev.svindland.stadig.macro.shared.MacroReceipt
import dev.svindland.stadig.macro.shared.MacroSelection
import dev.svindland.stadig.macro.shared.logDay
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.concurrent.ConcurrentLinkedQueue
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/** The real Swift bridge, except for a day or a delete that is told to fail or to wait. It counts what it's asked to write. */
private class FailingLog(
    private val real: MacroAppBridge,
) : MacroAppBridge by real {
    val failsADay = AtomicBoolean(false)

    /** Every day, until it's told otherwise: one is read again by itself after each write, and after its analysis. */
    val failsDays = AtomicBoolean(false)
    val failsADelete = AtomicBoolean(false)

    /** The next deletes each wait for one of these before they're made. */
    val deleteHolds = ConcurrentLinkedQueue<CompletableDeferred<Unit>>()

    val logs = AtomicInteger()
    val deletes = AtomicInteger()

    /** Whether something was written that hasn't been analysed yet: another day is still to come of it. */
    @Volatile
    var unsettled = false
        private set

    override suspend fun settle(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAppStatus> = real.settle(nowMillis, zoneId).also { unsettled = false }

    override suspend fun logAgain(
        request: MacroAgainRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> {
        logs.incrementAndGet()
        unsettled = true
        return real.logAgain(request, nowMillis, zoneId)
    }

    override suspend fun logDay(
        request: MacroLogRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLogDay> {
        if (failsADay.getAndSet(false) || failsDays.get()) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.logDay(request, nowMillis, zoneId)
    }

    override suspend fun deleteFoods(
        request: MacroFoodsRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> {
        deletes.incrementAndGet()
        deleteHolds.poll()?.await()
        if (failsADelete.getAndSet(false)) return BridgeResult.Failed(BridgeProblem.Storage)
        unsettled = true
        return real.deleteFoods(request, nowMillis, zoneId)
    }
}

/** The Log tab's page on a device, over the real Swift core with the sample person's log, on Wednesday 16 December 2026. */
class LogPageTest {
    private lateinit var bridge: FailingLog

    @get:Rule(order = 0)
    val app = ModelRule { real -> FailingLog(real).also { bridge = it } }

    @get:Rule(order = 1)
    val rule = createAndroidComposeRule<ComponentActivity>()

    /** The app on its Log tab. [arguments] are a debug launch's, for the log and for the page. */
    private fun open(
        vararg arguments: String,
        fontScale: Float = 1f,
        width: Int? = null,
        height: Int? = null,
    ) {
        app.seed("-seedSampleData", "-seedPlan", *arguments)
        val parsed = LaunchArguments.parse(listOf("-tab", "log") + arguments, debug = true)
        show(fontScale, width, height) { RootScreen(app.model, parsed, clock = { app.now }) }
        waitFor("log.left")
    }

    /** The page alone, and what it's drawn from. */
    private fun openAlone(
        vararg arguments: String,
        day: String? = null,
        fontScale: Float = 1f,
        width: Int? = null,
        waitFor: String = "log.left",
        onAdd: (Long) -> Unit = {},
    ): MacroLogViewModel {
        app.seed("-seedSampleData", "-seedPlan", *arguments)
        val log = MacroLogViewModel(app.model, SavedStateHandle())
        if (day != null) rule.runOnUiThread { log.show(day) }
        show(fontScale, width) { LogPage(log, amounts, onAdd) }
        waitFor(waitFor)
        return log
    }

    private val amounts by lazy { MacroAmountViewModel(app.model, SavedStateHandle()) }

    private fun show(
        fontScale: Float,
        width: Int? = null,
        height: Int? = null,
        content: @Composable () -> Unit,
    ) = rule.setContent {
        CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, fontScale)) {
            val wide = if (width == null) Modifier else Modifier.width(width.dp).fillMaxHeight()
            MacroTheme { Box(if (height == null) wide else wide.height(height.dp)) { content() } }
        }
    }

    // MARK: What's there

    private fun nodes(tag: String): List<SemanticsNode> = rule.onAllNodesWithTag(tag).fetchSemanticsNodes()

    private fun waitFor(tag: String) = waitUntil("$tag is there") { nodes(tag).isNotEmpty() }

    private fun waitUntil(
        what: String = "It's as it should be",
        condition: () -> Boolean,
    ) = rule.waitUntil(what, READY_MILLIS, condition)

    private fun SemanticsNode.said(): String =
        config.getOrNull(SemanticsProperties.Text)?.joinToString { it.text }
            ?: config.getOrNull(SemanticsProperties.ContentDescription).orEmpty().joinToString()

    private fun said(tag: String) = nodes(tag).map { it.said() }

    private fun waitForDay(day: String) = waitUntil { said("log.date") == listOf(day) }

    /** The day as Swift has it now. */
    private fun day(day: String? = null): MacroLogDay =
        runBlocking {
            (app.model.logDay(MacroLogRequest(day, app.model.logVisit)) as BridgeResult.Ok).value
        }

    private fun MacroLogDay.foods(): List<MacroFoodRow> = items.flatMap { it.meal?.foods.orEmpty() }

    private fun MacroFoodRow.row() = hasTestTag("log.entry") and hasText("$fullName, $caption", substring = true)

    private fun scrollTo(food: MacroFoodRow): SemanticsNodeInteraction {
        rule.onNode(hasScrollToNodeAction() and hasTestTag("log.list")).performScrollToNode(food.row())
        return rule.onAllNodes(food.row())[0]
    }

    private fun scrollTo(tag: String): SemanticsNodeInteraction {
        rule.onNodeWithTag("log.list").performScrollToNode(hasTestTag(tag))
        return rule.onAllNodesWithTag(tag)[0]
    }

    /** One of a row's actions, as TalkBack's menu of them has it. */
    @OptIn(ExperimentalTestApi::class)
    private fun SemanticsNodeInteraction.act(label: String) = performCustomAccessibilityActionWithLabel(label)

    private fun waitForWords(words: String) =
        waitUntil("\"$words\" is there") {
            rule.onAllNodes(hasText(words, substring = true)).fetchSemanticsNodes().isNotEmpty()
        }

    /** A tap that's meant, on what may have just come: one straight after it could be a double tap's second. */
    private fun press(tag: String) {
        rule.letADoubleTapPass()
        rule.onNodeWithTag(tag).performClick()
    }

    // MARK: The day

    @Test
    fun theSampleDayShowsItsMeals() {
        open("-daysAgo", "2")
        waitForDay(MONDAY)
        val monday = day(MONDAY_ISO)
        val meals = monday.items.mapNotNull { it.meal }
        assertTrue("A day with meals in it", meals.size >= 3)
        for (meal in meals) {
            val header = hasTestTag("log.meal") and hasText("${meal.title}, ", substring = true)
            rule.onNodeWithTag("log.list").performScrollToNode(header)
            val said = rule.onNode(header).fetchSemanticsNode().said()
            assertFalse("Its time can break over two lines: $said", Regex("\\d [AP]M").containsMatchIn(said))
            rule
                .onNode(
                    hasTestTag("log.meal") and
                        hasText(", ${meal.kcal} kcal, ${meal.protein} g protein", substring = true),
                ).assertIsDisplayed()
            for (food in meal.foods) {
                val row = scrollTo(food)
                // One stop for a reader, which opens its amount.
                row.assertHasClickAction()
                assertEquals(emptyList<SemanticsNode>(), row.fetchSemanticsNode().children)
                assertTrue(
                    row.fetchSemanticsNode().said(),
                    row.fetchSemanticsNode().said().endsWith(" ${food.kcal} calories"),
                )
            }
        }
    }

    private fun SemanticsNode.tag() = config.getOrNull(SemanticsProperties.TestTag).orEmpty()

    private fun SemanticsNode.all(): List<SemanticsNode> = listOf(this) + children.flatMap { it.all() }

    /** Today opens at the hour it is, whatever is over it, and is left where it was scrolled to by what's logged since. */
    @Test
    fun aDayOpensWhereItSaysAndStaysWhereItsScrolledTo() {
        open("-seedToday", "-seedUpcoming")
        val today = day()
        val opening = today.items.first { it.id == today.opening }
        assertEquals("The sample's today opens at the hour it is", MacroDayItems.NOW, opening.kind)
        rule.onNodeWithTag("log.now").assertIsDisplayed()

        val first = scrollTo(today.foods().first())
        val before = first.fetchSemanticsNode().boundsInRoot
        first.act("Again")
        waitForWords("Logged ")
        waitUntil { day().foods().size == today.foods().size + 1 }
        rule.waitForIdle()
        assertEquals(before, first.fetchSemanticsNode().boundsInRoot)

        // Asked for again, it's at the hour again.
        rule.onAllNodesWithTag("log.day")[YESTERDAY].performClick()
        waitForDay("Tue, Dec 15")
        press("log.backToToday")
        waitForDay(TODAY)
        waitUntil { nodes("log.now").isNotEmpty() }
        rule.onNodeWithTag("log.now").assertIsDisplayed()
    }

    @Test
    fun theStripChoosesADayAndSaysWhichItIs() {
        open("-sampleEmptyYesterday")
        assertEquals(7, nodes("log.day").size)
        val said = said("log.day")
        assertEquals("Wednesday, December 16", said[THIS_DAY].removeSuffix(", Logged"))
        assertEquals("Nothing was logged then", "Tuesday, December 15", said[YESTERDAY])
        assertEquals("Monday, December 14, Logged", said[YESTERDAY - 1])
        rule.onAllNodesWithTag("log.day")[THIS_DAY].assertIsSelected()
        assertEquals("Today is there to go back to only from another day", 0, nodes("log.backToToday").size)

        rule.onAllNodesWithTag("log.day")[YESTERDAY - 1].performClick()
        waitForDay(MONDAY)
        rule.onAllNodesWithTag("log.day")[YESTERDAY - 1].assertIsSelected()
        assertEquals(1, nodes("log.day").count { it.config[SemanticsProperties.Selected] })
        press("log.backToToday")
        waitForDay(TODAY)
        rule.onAllNodesWithTag("log.day")[THIS_DAY].assertIsSelected()
    }

    /** A day ahead can be planned, so the calendar has those too. While it's open the app can be left for longer than a visit lasts. */
    @Test
    fun anyDayCanBeChosenFromTheCalendar() {
        open("-daysAgo", "2")
        waitForDay(MONDAY)
        press("log.title")
        waitFor("log.datePicker")
        rule.activityRule.scenario.moveToState(Lifecycle.State.CREATED)
        app.now += 11 * 60_000L
        rule.activityRule.scenario.moveToState(Lifecycle.State.RESUMED)
        press("dayChooser.cancel")
        waitUntil { nodes("log.datePicker").isEmpty() }
        waitForDay(MONDAY)

        press("log.title")
        waitFor("log.datePicker")
        rule.letADoubleTapPass()
        rule
            .onNode(
                hasText("December 24, 2026", substring = true) or
                    hasContentDescription("December 24, 2026", substring = true),
            ).performClick()
        waitForDay("Thu, Dec 24")
        waitUntil { nodes("log.datePicker").isEmpty() }
    }

    @Test
    fun aDayThatCantBeReadIsSaidUntilItCan() {
        open()
        bridge.failsADay.set(true)
        rule.onAllNodesWithTag("log.day")[YESTERDAY - 1].performClick()
        waitForWords("Couldn't load this day.")
        val problem = rule.onNode(hasText("Couldn't load this day.")).fetchSemanticsNode()
        assertEquals(
            "It's said as it comes",
            LiveRegionMode.Polite,
            problem.config.getOrNull(SemanticsProperties.LiveRegion),
        )
        waitForDay(MONDAY)
        assertEquals("The day before isn't there under another's name", 0, nodes("log.left").size)
        press("log.retry")
        waitFor("log.left")
        rule.onAllNodes(hasText("Couldn't load this day.")).assertCountEquals(0)
    }

    /** A food logged elsewhere, or the analysis of the last one, moves the rows with a finger on them. */
    @Test
    fun aScrollGoesOnThroughANewDay() {
        val log = openAlone(day = MONDAY_ISO)
        val food = day(MONDAY_ISO).foods().first()
        val list = rule.onNodeWithTag("log.list")

        fun scrolled() =
            list
                .fetchSemanticsNode()
                .config[SemanticsProperties.VerticalScrollAxisRange]
                .value()
        list.performTouchInput {
            down(bottomCenter - Offset(0f, 20f))
            repeat(4) { moveBy(Offset(0f, -viewConfiguration.touchSlop), 20) }
        }
        val before = scrolled()
        assertTrue("$before", before > 0f)
        rule.runOnUiThread { log.again(food) }
        waitUntil { bridge.logs.get() == 1 }
        waitForTheDays(log)
        rule.waitForIdle()
        list.performTouchInput {
            repeat(10) { moveBy(Offset(0f, -20f), 20) }
            up()
        }
        rule.waitForIdle()
        assertTrue("From $before to ${scrolled()}", scrolled() > before + 100f)

        // And one begun as the rows have just moved.
        val _ = scrollTo(food)
        rule.runOnUiThread { log.again(food) }
        waitUntil { bridge.logs.get() == 2 }
        waitForTheDays(log)
        val top = scrolled()
        list.performTouchInput { swipeUp() }
        rule.waitForIdle()
        assertTrue("From $top to ${scrolled()}", scrolled() > top)
    }

    // MARK: What a row does

    @Test
    fun aDeleteIsUndoneFromTheSnackbar() {
        open("-daysAgo", "2")
        val food = day(MONDAY_ISO).foods().first()
        val row = scrollTo(food)
        val before = row.fetchSemanticsNode().boundsInRoot
        row.performTouchInput { swipeLeft() }
        waitForWords("Deleted ${food.fullName}")
        waitUntil { rule.onAllNodes(food.row()).fetchSemanticsNodes().isEmpty() }
        press("toast.undo")
        waitUntil { rule.onAllNodes(food.row()).fetchSemanticsNodes().isNotEmpty() }
        rule.waitForIdle()
        assertEquals(
            "It's back where it was, and not still swiped away",
            before,
            scrollTo(food).fetchSemanticsNode().boundsInRoot,
        )
    }

    /** The next food can be hours further down. A screen reader's focus goes on to it, and the list with that. A finger has no use for it. */
    @Test
    fun aSwipesDeleteLeavesTheListWhereItIs() {
        open("-daysAgo", "2")
        val meals = day(MONDAY_ISO).items.mapNotNull { it.meal }
        val (meal, _) =
            meals.zipWithNext().first { (meal, next) ->
                scrollTo(meal.foods.last())
                meal.foods.size > 1 && rule.onAllNodes(next.foods.first().row()).fetchSemanticsNodes().isEmpty()
            }
        val food = meal.foods.last()
        val list = rule.onNodeWithTag("log.list")

        fun down() = list.fetchSemanticsNode().config[SemanticsProperties.VerticalScrollAxisRange].value()
        val before = down()
        scrollTo(food).performTouchInput { swipeLeft() }
        waitForWords("Deleted ${food.fullName}")
        waitUntil { rule.onAllNodes(food.row()).fetchSemanticsNodes().isEmpty() }
        rule.waitForIdle()
        assertEquals(before, down(), 0f)
    }

    @Test
    fun aSecondDeleteReplacesTheFirst() {
        open("-daysAgo", "2")
        val (first, second) = day(MONDAY_ISO).foods().distinctBy { it.fullName }
        scrollTo(first).performTouchInput { swipeLeft() }
        waitForWords("Deleted ${first.fullName}")
        // Straight away: the page only holds back taps as its rows move up.
        scrollTo(second).performTouchInput { swipeLeft() }
        waitForWords("Deleted ${second.fullName}")
        rule.onAllNodes(hasText("Deleted ${first.fullName}")).assertCountEquals(0)
        press("toast.undo")
        waitUntil { day(MONDAY_ISO).foods().any { it.id == second.id } }
        assertFalse("Only the newest is taken back", day(MONDAY_ISO).foods().any { it.id == first.id })
    }

    @Test
    fun aRowIsBackWhenItsDeleteFails() {
        open("-daysAgo", "2")
        val food = day(MONDAY_ISO).foods().first()
        val before = scrollTo(food).fetchSemanticsNode().boundsInRoot
        bridge.failsADelete.set(true)
        scrollTo(food).performTouchInput { swipeLeft() }
        waitForWords("Couldn't delete ${food.fullName}")
        waitUntil { scrollTo(food).fetchSemanticsNode().boundsInRoot.left == before.left }
        press("root.tryAgain")
        waitUntil { rule.onAllNodes(food.row()).fetchSemanticsNodes().isEmpty() }
    }

    /** The day couldn't be read without the food, so its row was never taken off the page, and then the food was back in it. */
    @Test
    fun aRowIsBackWhenItsDeleteIsUndoneUnread() {
        open("-daysAgo", "2")
        val food = day(MONDAY_ISO).foods().first()
        val before = scrollTo(food).fetchSemanticsNode().boundsInRoot
        bridge.failsDays.set(true)
        scrollTo(food).performTouchInput { swipeLeft() }
        waitForWords("Couldn't load this day.")
        waitForWords("Deleted ${food.fullName}")
        bridge.failsDays.set(false)
        press("toast.undo")
        waitUntil { nodes("log.retry").isEmpty() }
        waitUntil { scrollTo(food).fetchSemanticsNode().boundsInRoot.left == before.left }
    }

    /** A thumb drifts sideways as it scrolls, or changes its mind. */
    @Test
    fun aSwipeLetGoHalfwayDoesNothing() {
        open("-daysAgo", "2")
        val food = day(MONDAY_ISO).foods().first()
        val before = scrollTo(food).fetchSemanticsNode().boundsInRoot
        scrollTo(food).performTouchInput {
            swipe(center, center - Offset(width * 0.3f, 0f), durationMillis = 2_000)
        }
        rule.waitForIdle()
        assertEquals(before, scrollTo(food).fetchSemanticsNode().boundsInRoot)
        assertTrue(day(MONDAY_ISO).foods().any { it.id == food.id })
    }

    @Test
    fun againAddsACopyToday() {
        open("-seedToday")
        val before = day().foods()
        val food = before.first()
        val row = scrollTo(food)
        val place = row.fetchSemanticsNode().boundsInRoot.left
        row.performTouchInput { swipeRight() }
        waitForWords("Logged ")
        val copies = day().foods() - before.toSet()
        assertEquals(listOf(food.fullName), copies.map { it.fullName })
        assertEquals("It's logged now", app.now, copies.single().timeMillis)
        waitUntil { scrollTo(food).fetchSemanticsNode().boundsInRoot.left == place }
    }

    /** Every day that's to come of what was written has come, and [log]'s page only waits for a frame to draw it in. */
    private fun waitForTheDays(log: MacroLogViewModel) {
        val main = InstrumentationRegistry.getInstrumentation()
        repeat(2) { main.waitForIdleSync() }
        waitUntil {
            val status = (app.model.state.value as MacroAppState.Ready).status
            val screen = log.state.value.screen
            !bridge.unsettled && screen?.revision == status.revision && screen.analysis == status.analysis
        }
    }

    /** Where [food]'s row is, which comes before those of its copies. */
    private fun placeOf(food: MacroFoodRow) =
        rule
            .onAllNodes(food.row())[0]
            .fetchSemanticsNode()
            .positionInRoot.x

    /** Runs the page frame by frame, each with every day there is by then, until [food]'s row is back at [place]. */
    private fun slideBack(
        food: MacroFoodRow,
        place: Float,
        log: MacroLogViewModel,
    ) {
        var frames = 0
        do {
            rule.mainClock.advanceTimeByFrame()
            waitForTheDays(log)
            frames += 1
        } while (placeOf(food) != place && frames < MOST_FRAMES)
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
    }

    /** Two new days come while the row slides back: one of the write, and one of its analysis. */
    @Test
    fun oneSwipeLogsOneCopy() {
        val log = openAlone("-seedToday")
        val before = day().foods()
        val food = before.first()
        val row = scrollTo(food)
        val place = placeOf(food)
        rule.mainClock.autoAdvance = false
        row.performTouchInput { swipeRight() }
        slideBack(food, place, log)
        assertEquals("Asked for once", 1, bridge.logs.get())
        assertEquals(listOf(food.fullName), (day().foods() - before.toSet()).map { it.fullName })
        assertEquals("Back in its place", place, placeOf(food))
    }

    /** The first row's new day has the second in it still, whose delete is on its way: it stays aside, and isn't deleted again. */
    @Test
    fun aRowBeingDeletedStaysAsideAsAnotherGoes() {
        val log = openAlone(day = MONDAY_ISO)
        val (first, second) = day(MONDAY_ISO).foods().distinctBy { it.fullName }
        val place = scrollTo(second).fetchSemanticsNode().positionInRoot.x
        val holds = List(2) { CompletableDeferred<Unit>() }
        bridge.deleteHolds += holds
        scrollTo(first).performTouchInput { swipeLeft() }
        scrollTo(second).performTouchInput { swipeLeft() }
        waitUntil { bridge.deletes.get() == 2 }
        holds[0].complete(Unit)
        waitUntil { rule.onAllNodes(first.row()).fetchSemanticsNodes().isEmpty() }
        rule.waitForIdle()
        assertTrue("${placeOf(second)} from $place", placeOf(second) < place - 100)
        holds[1].complete(Unit)
        waitUntil { rule.onAllNodes(second.row()).fetchSemanticsNodes().isEmpty() }
        waitForTheDays(log)
        assertEquals("Each asked for once", 2, bridge.deletes.get())
    }

    /** The card is under another id once its first food has gone, and is the same card to the finger on its second. */
    @Test
    fun aSwipeGoesOnAsTheFoodOverItGoes() {
        val log = openAlone(day = MONDAY_ISO)
        val meal = day(MONDAY_ISO).items.firstNotNullOf { item -> item.meal?.takeIf { it.foods.size > 1 } }
        val (first, second) = meal.foods
        val row = scrollTo(second)
        val place = placeOf(second)
        row.performTouchInput {
            down(Offset(width * 0.15f, centerY))
            moveBy(Offset(viewConfiguration.touchSlop, 0f), 0)
            repeat(10) { moveBy(Offset(width * 0.05f, 0f), 10) }
        }
        rule.runOnUiThread { log.delete(first) }
        waitUntil { rule.onAllNodes(first.row()).fetchSemanticsNodes().isEmpty() }
        waitForTheDays(log)
        rule.waitForIdle()
        assertTrue("${placeOf(second)} from $place", placeOf(second) > place + 100)
        rule.onNodeWithTag("log.list").performTouchInput { up() }
        waitUntil { bridge.logs.get() == 1 }
        waitUntil { placeOf(second) == place }
        assertEquals(1, bridge.deletes.get())
    }

    /** Another food is logged as the row slides back, and the day it makes is no reason to delete this one after all. */
    @Test
    fun aFailedDeleteIsntSentAgainByANewDay() {
        val log = openAlone(day = MONDAY_ISO)
        val (food, other) = day(MONDAY_ISO).foods().distinctBy { it.fullName }
        val row = scrollTo(food)
        val place = placeOf(food)
        bridge.failsADelete.set(true)
        rule.mainClock.autoAdvance = false
        row.performTouchInput { swipeLeft() }
        waitUntil {
            rule.mainClock.advanceTimeByFrame()
            app.model.problem.value != null
        }
        rule.runOnUiThread { log.again(other) }
        waitUntil { bridge.logs.get() == 1 }
        slideBack(food, place, log)
        assertEquals(1, bridge.deletes.get())
        assertEquals(place, placeOf(food))
        assertTrue(day(MONDAY_ISO).foods().any { it.id == food.id })
    }

    /** A flick: a thumb that leaves the glass quickly, a seventh of the way over. */
    @Test
    fun aShortFlickDoesNothing() {
        open("-daysAgo", "2")
        val food = day(MONDAY_ISO).foods().first()
        val place = scrollTo(food).fetchSemanticsNode().positionInRoot.x
        for (way in listOf(-1, 1)) {
            rule.letADoubleTapPass()
            scrollTo(food).performTouchInput { swipe(center, center + Offset(way * width * 0.15f, 0f), 60) }
            rule.waitForIdle()
            assertEquals(0, bridge.deletes.get() + bridge.logs.get())
            assertEquals(place, placeOf(food))
        }
    }

    /** Left open on today, it's still a calendar of that day when its screen is made again past midnight, and nothing was picked. */
    @Test
    fun theCalendarStaysOpenPastMidnight() {
        app.seed("-seedSampleData", "-seedPlan")
        val log = MacroLogViewModel(app.model, SavedStateHandle())
        val content: @Composable () -> Unit = { MacroTheme { LogPage(log, amounts, onAdd = {}) } }
        rule.activityRule.scenario.onActivity { it.setContent(content = content) }
        waitForDay(TODAY)
        press("log.title")
        waitFor("log.datePicker")
        app.now += 13 * 60 * 60_000L
        rule.runOnUiThread { app.model.refresh() }
        waitForDay("Thu, Dec 17")
        // A sheet is a window of its own and saves for itself, which only a real recreate goes through.
        rule.activityRule.scenario.recreate()
        rule.activityRule.scenario.onActivity { it.setContent(content = content) }
        rule.waitForIdle()
        rule.onNodeWithTag("log.datePicker").assertIsDisplayed()
        waitForDay("Thu, Dec 17")
        assertNull(log.state.value.day)
        // The day it opened on is one to pick like any other.
        rule.letADoubleTapPass()
        rule
            .onNode(
                hasText("December 16, 2026", substring = true) or
                    hasContentDescription("December 16, 2026", substring = true),
            ).performClick()
        waitForDay("Wed, Dec 16")
        assertEquals("2026-12-16", log.state.value.day)
    }

    /** A row has no buttons for a reader, or for a switch: what a swipe does is in its actions, and a meal's is in its menu. */
    @Test
    fun talkBackCanDeleteAndRepeat() {
        open("-daysAgo", "2")
        val monday = day(MONDAY_ISO)
        val food = monday.foods().first()
        val actions = scrollTo(food).fetchSemanticsNode().config[SemanticsActions.CustomActions]
        assertEquals(listOf("Select", "Delete", "Again"), actions.map { it.label })
        scrollTo(food).act("Again")
        waitUntil { day(MONDAY_ISO).foods().size == monday.foods().size + 1 }
        waitForWords("Logged ")
        scrollTo(food).act("Delete")
        waitForWords("Deleted ${food.fullName}")
        waitUntil { day(MONDAY_ISO).foods().none { it.id == food.id } }

        val meal = day(MONDAY_ISO).items.firstNotNullOf { it.meal }
        rule.onNodeWithTag("log.list").performScrollToNode(hasContentDescription("${meal.title} options"))
        rule.letADoubleTapPass()
        rule.onAllNodes(hasContentDescription("${meal.title} options"))[0].performClick()
        press("log.hourMenu.repeat")
        waitUntil { day().foods().size >= meal.foods.size }
        assertEquals(
            "It's repeated now, and not on Monday",
            meal.foods.map {
                it.fullName
            },
            day().foods().takeLast(meal.foods.size).map { it.fullName },
        )

        rule.letADoubleTapPass()
        rule.onAllNodes(hasContentDescription("${meal.title} options"))[0].performClick()
        press("log.hourMenu.remove")
        waitUntil { day(MONDAY_ISO).foods().none { row -> row.id in meal.foods.map { it.id } } }
    }

    /** The menu's items are live while it closes, and there's no page's hold in it to take a second tap. */
    @Test
    fun aDoubleTapInAMealsMenuIsOne() {
        val _ = openAlone("-seedToday")
        val meal = day().items.firstNotNullOf { it.meal }
        val foods = day().foods().size
        for ((item, asked) in listOf("log.hourMenu.repeat" to bridge.logs, "log.hourMenu.remove" to bridge.deletes)) {
            val menu = hasContentDescription("${meal.title} options")
            rule.onNodeWithTag("log.list").performScrollToNode(menu)
            rule.letADoubleTapPass()
            rule.onAllNodes(menu)[0].performClick()
            waitFor(item)
            rule.letADoubleTapPass()
            rule.mainClock.autoAdvance = false
            val button = rule.onNodeWithTag(item)
            // The meal's card goes when the delete is in, and its menu with it: a quick answer would leave nothing for the second tap.
            val hold = CompletableDeferred<Unit>()
            if (asked === bridge.deletes) bridge.deleteHolds.add(hold)
            button.performClick()
            rule.mainClock.advanceTimeByFrame()
            button.performClick()
            rule.mainClock.autoAdvance = true
            hold.complete(Unit)
            waitUntil { nodes(item).isEmpty() && asked.get() > 0 }
            rule.waitForIdle()
            assertEquals(item, 1, asked.get())
        }
        waitUntil { day().foods().size == foods }
    }

    // MARK: What's waiting

    @Test
    fun catchUpLogsAllAndUndoTakesThemBack() {
        open("-sampleEmptyYesterday", "-daysAgo", "1")
        waitForDay("Tue, Dec 15")
        val all = requireNotNull(day(TUESDAY_ISO).catchUpAll) { "Nothing to catch up" }
        rule.onNodeWithTag("catchUp.logAll").assertIsDisplayed()
        press("catchUp.logAll")
        waitForWords("Logged ${all.meals} meals")
        waitUntil { nodes("catchUp.logAll").isEmpty() }
        assertEquals(emptyList<MacroDayItem>(), day(TUESDAY_ISO).items.filter { it.usual.isNotEmpty() })
        press("toast.undo")
        waitFor("catchUp.logAll")
        assertEquals(emptyList<MacroFoodRow>(), day(TUESDAY_ISO).foods())
    }

    /** The meal stands where its card was, with its menu under the finger, and a double tap's second tap isn't for that. */
    @Test
    fun aDoubleTapLogsOneUsualMeal() {
        open("-sampleEmptyYesterday", "-daysAgo", "1")
        val usual = day(TUESDAY_ISO).items.flatMap { it.usual }
        val place = scrollTo("catchUp.log").fetchSemanticsNode().boundsInRoot.center
        rule.mainClock.autoAdvance = false
        rule.onRoot().performTouchInput { click(place) }
        firstFrameWith("log.meal")
        rule.onRoot().performTouchInput { click(place) }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertEquals("Its menu isn't open", 0, nodes("log.hourMenu.remove").size)
        assertEquals(usual.size - 1, day(TUESDAY_ISO).items.flatMap { it.usual }.size)

        // Meant, it opens.
        rule.letADoubleTapPass()
        rule.onRoot().performTouchInput { click(place) }
        waitFor("log.hourMenu.remove")
    }

    /** Runs the page a frame at a time until [tag] is there. */
    private fun firstFrameWith(tag: String) =
        waitUntil {
            rule.mainClock.advanceTimeByFrame()
            nodes(tag).isNotEmpty()
        }

    /** Has the Now row's first chip on screen, and gives its tag: a food's or a meal's. */
    private fun scrollToChip(): String {
        val chips = day().items.single { it.kind == MacroDayItems.NOW }.chips
        val tag = if (chips.first().kind == MacroNowChips.FOOD) "log.again" else "log.againMeal"
        scrollTo(tag)
        return tag
    }

    @Test
    fun aChipLogsWhatItSays() {
        open("-seedToday")
        val before = day()
        val chip =
            before.items
                .single { it.kind == MacroDayItems.NOW }
                .chips
                .first()
        val tag = if (chip.kind == "food") "log.again" else "log.againMeal"
        val button = scrollTo(tag)
        assertTrue(button.fetchSemanticsNode().said(), button.fetchSemanticsNode().said().startsWith("Log "))
        rule.letADoubleTapPass()
        button.performClick()
        waitForWords("Logged ")
        waitUntil { day().foods().size == before.foods().size + chip.foods }
        assertEquals(
            "The chips hold still",
            before.items
                .single { it.kind == MacroDayItems.NOW }
                .chips
                .map { it.id },
            day()
                .items
                .single {
                    it.kind ==
                        MacroDayItems.NOW
                }.chips
                .map { it.id },
        )
    }

    // MARK: Ways into the logger

    @Test
    fun theHoursAreFoldedAndEachSaysItsTime() {
        val asked = mutableListOf<Long>()
        val _ = openAlone("-sampleEmptyYesterday", day = MONDAY_ISO) { asked += it }
        val hours = day(MONDAY_ISO).items.mapNotNull { it.hours }.first { it.more }
        rule.onNodeWithTag("log.list").performScrollToNode(hasContentDescription("More hours"))
        rule.onAllNodesWithTag("log.moreHours")[0].performClick()
        waitUntil { nodes("log.earlier").isNotEmpty() || nodes("log.later").isNotEmpty() }
        val shown = rule.onAllNodes(hasContentDescription("Log at ", substring = true)).fetchSemanticsNodes()
        assertTrue("${shown.size} of ${hours.shown.size}", shown.size >= hours.shown.size)
        rule.onAllNodes(hasContentDescription("Log at ", substring = true))[0].performClick()
        assertEquals(1, asked.size)
        assertTrue(
            asked.single() in
                day(MONDAY_ISO).items.flatMap { it.hours?.run { offered + earlier + shown + later }.orEmpty() },
        )
    }

    /** Three of the widest, and More beside them. */
    @Test
    fun anHourIsOnOneLineOnTheNarrowestPhone() = theHoursAreOnOneLine(1f)

    /** Sizes that people choose, and the last one before every hour is shown. */
    @Test
    fun soItIsAtTheFontsBetween() = theHoursAreOnOneLine(1.15f, 1.3f, 1.49f)

    @Test
    fun soItIsAtTwiceTheFont() = theHoursAreOnOneLine(2f)

    private fun theHoursAreOnOneLine(vararg fontScales: Float) {
        var fontScale by mutableStateOf(fontScales.first())
        val noon = LocalDate.of(2026, 12, 15).atTime(12, 0).atZone(ZoneId.systemDefault())
        val late = listOf(noon.minusHours(2), noon, noon.plusHours(10)).map { it.toInstant().toEpochMilli() }
        val hours = MacroHours(offered = late, more = true, earlier = emptyList(), shown = late, later = emptyList())
        var said = emptyList<String>()
        show(fontScale = 1f, width = 320) {
            val format = logFormat()
            said = late.map(format::hour)
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, fontScale)) {
                Box(Modifier.padding(horizontal = 16.dp)) {
                    HourSlots(hours, MacroSelection(), format, rememberRowsFocus(), onAdd = {})
                }
            }
        }
        for (scale in fontScales) {
            fontScale = scale
            rule.waitForIdle()
            for (words in said) {
                val drawn = mutableListOf<TextLayoutResult>()
                val hour = rule.onNode(hasText(words), useUnmergedTree = true)
                hour.performSemanticsAction(SemanticsActions.GetTextLayoutResult) { val _ = it(drawn) }
                assertEquals("Lines of $words at $scale", 1, drawn.single().lineCount)
            }
            rule.assertNothingIsCut(atLeast = 3)
        }
    }

    @Test
    fun aUsualMealsCardOpensTheLoggerAtItsTime() {
        val asked = mutableListOf<Long>()
        val _ = openAlone("-sampleEmptyYesterday", day = TUESDAY_ISO) { asked += it }
        val usual = day(TUESDAY_ISO).items.flatMap { it.usual }.first()
        val card = scrollTo("catchUp.time")
        assertTrue(
            card.fetchSemanticsNode().said(),
            card.fetchSemanticsNode().said().startsWith("Log something else at "),
        )
        card.performClick()
        assertEquals(listOf(usual.timeMillis), asked)
        assertEquals("Nothing is logged by it", emptyList<MacroFoodRow>(), day(TUESDAY_ISO).foods())
    }

    /** Something else is what it says, so it takes nothing that's picked out there: the + of an hour does. */
    @Test
    fun aUsualMealsCardOpensTheLoggerWithFoodsPickedOutToo() {
        val asked = mutableListOf<Long>()
        val log = openAlone("-sampleEmptyYesterday", day = TUESDAY_ISO) { asked += it }
        val usual = day(TUESDAY_ISO).items.flatMap { it.usual }.first()
        val before = day(MONDAY_ISO).foods()
        val food = before.first().id
        rule.runOnUiThread { log.pick(food, MacroPlaceIntents.MOVE) }
        waitUntil { log.state.value.selection.ids == setOf(food) }
        val card = scrollTo("catchUp.time")
        rule.letADoubleTapPass()
        card.performClick()
        rule.waitForIdle()
        assertEquals(listOf(usual.timeMillis), asked)
        assertEquals("Still to be placed", setOf(food), log.state.value.selection.ids)
        assertEquals(before, day(MONDAY_ISO).foods())
    }

    @Test
    fun theHourItIsLogsAtIt() {
        val asked = mutableListOf<Long>()
        val _ = openAlone("-seedToday") { asked += it }
        val now = day().items.single { it.kind == MacroDayItems.NOW }
        rule
            .onNode(
                hasContentDescription("Log at ", substring = true) and hasAnyAncestor(hasTestTag("log.list")) and
                    nowsTag(),
            ).performClick()
        assertEquals(listOf(now.timeMillis), asked)
    }

    /** The Now row's + is named by its hour, as every hour's is. */
    private fun nowsTag() = hasTestTag("log.add.${Instant.ofEpochMilli(app.now).atZone(ZoneId.systemDefault()).hour}")

    // MARK: From Today

    @Test
    fun aDayOfThisWeekOpensInLog() {
        app.seed("-seedSampleData", "-seedPlan")
        show(1f) { RootScreen(app.model, LaunchArguments.NONE, clock = { app.now }) }
        waitFor("today.thisWeek")
        rule.reachOnToday("today.thisWeek.day.0")
        assertTrue(said("today.thisWeek.day.0").single().endsWith(". Opens the day on Log"))
        rule.onNodeWithTag("today.thisWeek.day.0").performClick()
        waitForDay(MONDAY)
        rule.onNodeWithTag("tab.log").assertIsSelected()
        rule.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }
        waitFor("today.screen")
        // Today itself is a day of it too, and the tab was left on today.
        rule.letADoubleTapPass()
        rule.onNodeWithTag("today.thisWeek.day.2").performClick()
        waitForDay(TODAY)
    }

    /** The Log tab stands where the week was, at once: a double tap's second tap is on whatever it has there. */
    @Test
    fun aDoubleTapOnADayOfTheWeekLogsNothing() {
        open("-seedToday")
        val foods = day().foods().size
        val chip = scrollToChip()
        rule.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }
        waitFor("today.thisWeek")
        rule.onNodeWithTag("today.screen").performTouchInput { swipeUp(startY = centerY) }
        rule.waitForIdle()

        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("today.thisWeek.day.2").performClick()
        // The tab has today from before, so the chips are there in its first frame.
        firstFrameWith(chip)
        rule.onAllNodesWithTag(chip)[0].performClick()
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        rule.onNodeWithTag("tab.log").assertIsSelected()
        assertEquals(foods, day().foods().size)

        // Meant, it's taken.
        rule.letADoubleTapPass()
        rule.onAllNodesWithTag(chip)[0].performClick()
        waitForWords("Logged ")
    }

    // MARK: Large text

    /** Everything on it is laid out whole, and the week goes with the day rather than leave it no room. */
    @Test
    fun atTwiceTheFontNothingIsCut() {
        open("-sampleEmptyYesterday", "-daysAgo", "1", fontScale = 2f, width = 320)
        waitForDay("Tue, Dec 15")
        rule.onNodeWithTag("log.date").assertIsDisplayed()
        val overTheDay = hasTestTag("log.left") and hasAnyAncestor(hasTestTag("log.list"))
        rule.onNodeWithTag("log.list").performScrollToNode(hasTestTag("log.left"))
        rule.onNode(overTheDay).assertIsDisplayed()
        rule.assertNothingIsCut(atLeast = 3)

        press("log.title")
        waitFor("log.datePicker")
        rule.onNodeWithTag("dayChooser.cancel").assertIsDisplayed()
    }

    /** Meals and their foods on one day, and on today what the Now row offers too. */
    @Test
    fun atTwiceTheFontADayOfFoodIsWhole() {
        open("-seedToday", "-daysAgo", "2", fontScale = 2f, width = 320)
        waitForDay(MONDAY)
        assertTheDayIsWhole(day(MONDAY_ISO))
        press("log.backToToday")
        waitForDay(TODAY)
        val today = day()
        assertTrue(
            "Chips to look at",
            today.items
                .single { it.kind == MacroDayItems.NOW }
                .chips
                .isNotEmpty(),
        )
        assertTheDayIsWhole(today)
    }

    /**
     * As a finger does it, on a row that's much wider than the phone: swiped until its last chip is there, which is then tapped. The list is
     * scrolled to the row first, or the swipes would be for wherever it was last (NothingIsCut.kt).
     */
    @Test
    fun atTwiceTheFontTheLastChipIsLoggedByASwipeAndATap() {
        // Today opens at the hour it is, and the week isn't over the list here but in it, out of sight.
        val _ = openAlone("-seedToday", fontScale = 2f, width = 320, waitFor = "log.now")
        val before = day()
        val chips = before.items.single { it.kind == MacroDayItems.NOW }.chips
        val _ = scrollToChip()
        val isChip = hasTestTag("log.again") or hasTestTag("log.againMeal")
        val row =
            rule.onNode(
                hasScrollAction() and hasAnyDescendant(isChip) and hasTestTag("log.list").not(),
                useUnmergedTree = true,
            )
        val list = rule.onNodeWithTag("log.list").fetchSemanticsNode().boundsInRoot
        val there = row.fetchSemanticsNode()
        assertTrue("The row isn't on the page", there.layoutInfo.isPlaced)
        assertTrue("${there.boundsInRoot} of $list", there.boundsInRoot.height >= there.size.height - 1f)

        val last = { rule.onAllNodes(isChip)[chips.lastIndex].fetchSemanticsNode() }
        assertTrue("The row fits", last().positionInRoot.x > there.boundsInRoot.right)
        var swipes = 0
        while (last().run { positionInRoot.x + size.width } > there.boundsInRoot.right && swipes++ < 2 * chips.size) {
            rule.letADoubleTapPass()
            row.performTouchInput {
                swipe(
                    centerRight - Offset(8f, 0f),
                    centerLeft + Offset(8f, 0f),
                    durationMillis = 400,
                )
            }
            rule.waitForIdle()
        }
        val chip = last()
        assertTrue("${chip.said()} at ${chip.boundsInRoot}", chip.boundsInRoot.width >= chip.size.width - 1f)
        rule.letADoubleTapPass()
        rule.onAllNodes(isChip)[chips.lastIndex].performClick()
        waitUntil { day().foods().size > before.foods().size }
        val logged = day().foods() - before.foods().toSet()
        assertEquals(chips.last().foods, logged.size)
        assertTrue("${logged.map { it.fullName }} by ${chip.said()}", chip.said().contains(logged.first().fullName))
    }

    /** The list only has the pieces near the screen, so each is scrolled to: the week first, then what's drawn of [day]. */
    private fun assertTheDayIsWhole(day: MacroLogDay) {
        val drawn = day.items.count { it.kind != MacroDayItems.HOURS }
        val texts = rule.assertNothingIsCutIn("log.list", pieces = 1 + drawn)
        // The strip's letters and dates, a food's name and calories, and what a meal and a chip say.
        val least =
            14 + 2 * day.foods().size + 3 * day.items.count { it.meal != null } + day.items.sumOf { it.chips.size }
        assertTrue("$texts texts of $least", texts >= least)
    }

    /** iOS's strip has no limit to its text. Here it's the week's width: seven dates of two figures on the narrowest phone. */
    @Test
    fun theWeekGrowsWithTheFont() {
        // Today opens at the hour it is, under the open ones before it, and the week goes with the list here.
        val _ = openAlone(fontScale = 2f, width = 320, waitFor = "log.now")
        rule.onNodeWithTag("log.list").performScrollToNode(hasTestTag("log.left"))
        val date = hasText("16") and hasAnyAncestor(hasTestTag("log.day"))
        val results = mutableListOf<TextLayoutResult>()
        val _ =
            rule
                .onNode(date, useUnmergedTree = true)
                .fetchSemanticsNode()
                .config[SemanticsActions.GetTextLayoutResult]
                .action!!(results)
        val input = results.single().layoutInput
        val size = with(input.density) { input.style.fontSize.toDp() }
        assertTrue("$size", size >= 24.dp)
    }

    /** The strip goes with the list here, and has just been tapped: hours before the first meal would open the day past it. */
    @Test
    fun atTwiceTheFontAPastDayOpensUnderItsWeek() {
        val _ = openAlone(day = MONDAY_ISO, fontScale = 2f)
        val monday = day(MONDAY_ISO)
        assertTrue("There's something before where it opens", monday.items.first().id != monday.opening)
        rule.onNodeWithTag("log.left").assertIsDisplayed()
        rule.onAllNodesWithTag("log.day")[YESTERDAY - 1].assertIsDisplayed()
    }

    @Test
    fun atTheUsualFontTheWeekStandsOverTheDay() {
        open("-daysAgo", "2")
        rule.onAllNodes(hasTestTag("log.left") and hasAnyAncestor(hasTestTag("log.list"))).assertCountEquals(0)
        rule.onNodeWithTag("log.list").performTouchInput { swipeUp() }
        rule.onNodeWithTag("log.left").assertIsDisplayed()
        rule.onAllNodesWithTag("log.day")[0].assertIsDisplayed()
    }

    /** A phone on its side: over the day, the week would leave the day next to no room. */
    @Test
    fun onAShortScreenTheWeekGoesWithTheDay() {
        open("-daysAgo", "2", height = 400)
        rule.onNode(hasTestTag("log.left") and hasAnyAncestor(hasTestTag("log.list"))).assertIsDisplayed()
        scrollTo(day(MONDAY_ISO).foods().last()).assertIsDisplayed()
        assertEquals("It has gone up with the day", 0, nodes("log.left").size)
    }

    private companion object {
        const val TODAY = "Wed, Dec 16"
        const val MONDAY = "Mon, Dec 14"
        const val MONDAY_ISO = "2026-12-14"
        const val TUESDAY_ISO = "2026-12-15"

        /** Where the strip has yesterday and today: five days back come first. */
        const val YESTERDAY = 4

        /** Two seconds of them: a row slides back in a third of one. */
        const val MOST_FRAMES = 120
        const val THIS_DAY = 5
    }
}
