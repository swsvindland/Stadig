package dev.svindland.stadig.macro

import android.content.res.Configuration
import android.os.LocaleList
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.TouchInjectionScope
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.isHeading
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.macro.plan.CheckInsContent
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroCheckInRow
import dev.svindland.stadig.macro.shared.MacroCheckInsScreen
import dev.svindland.stadig.macro.shared.MacroPageState
import dev.svindland.stadig.macro.shared.MacroPlanResult
import dev.svindland.stadig.macro.shared.MacroWeekAnswer
import dev.svindland.stadig.macro.shared.checkIns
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
import java.util.Locale
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicBoolean

/** The real Swift bridge, noting each answer to the week, one of which can be told to fail, or to wait. */
private class Answers(
    private val real: MacroAppBridge,
) : MacroAppBridge by real {
    val sent = CopyOnWriteArrayList<MacroWeekAnswer>()
    val failsOne = AtomicBoolean(false)

    /** What an answer comes to waits for it. */
    @Volatile
    var hold: CompletableDeferred<Unit>? = null

    override suspend fun answerWeek(
        request: MacroWeekAnswer,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanResult> {
        sent += request
        hold?.await()
        if (failsOne.getAndSet(false)) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.answerWeek(request, nowMillis, zoneId)
    }
}

/** The weekly check-ins over Plan, with the real Swift core and the sample person three weeks into a cut, whose last one asks how it felt. */
class CheckInsPageTest {
    private lateinit var bridge: Answers

    @get:Rule(order = 0)
    val app = ModelRule { real -> Answers(real).also { bridge = it } }

    @get:Rule(order = 1)
    val reader = ReaderRule()

    @get:Rule(order = 2)
    val rule = createAndroidComposeRule<ComponentActivity>()

    private val screen by lazy { StateRestorationTester(rule) }

    /** The app on its Plan tab. */
    private fun openPlan() {
        app.seed("-seedSampleData", "-seedManagedCut")
        val arguments = LaunchArguments.parse(listOf("-tab", "plan"), debug = true)
        show { RootScreen(app.model, arguments, clock = { app.now }) }
        waitFor("plan.checkIn")
        rule.letADoubleTapPass()
    }

    /** On to the check-ins, from the row at the foot of Plan. */
    private fun open() {
        openPlan()
        rowToTheCheckIns().performClick()
        waitFor("checkIns.history")
        rule.waitUntil { !exists("plan.screen") }
        rule.letADoubleTapPass()
    }

    /** The composer is over Plan's foot, so the row is brought to where its tap reaches it. */
    private fun rowToTheCheckIns() =
        rule.onNodeWithTag("plan.checkIn").also {
            // What's under it goes to the foot, and so it goes further up.
            rule.onNodeWithTag("plan.maintenance").performScrollTo()
        }

    private fun show(
        fontScale: Float = 1f,
        width: Int? = null,
        content: @Composable () -> Unit,
    ) = screen.setContent {
        val base = LocalConfiguration.current
        val phones = remember(base) { Configuration(base).apply { setLocales(LocaleList(Locale.US)) } }
        CompositionLocalProvider(
            LocalConfiguration provides phones,
            LocalDensity provides Density(LocalDensity.current.density, fontScale),
        ) {
            MacroTheme {
                Box(if (width == null) Modifier else Modifier.width(width.dp).fillMaxHeight()) { content() }
            }
        }
    }

    /** What Swift has of the check-ins now. */
    private fun read(): MacroCheckInsScreen = (runBlocking { app.model.checkIns() } as BridgeResult.Ok).value

    /** What the sample person has of them, for a page by itself. */
    private fun sent(): MacroCheckInsScreen {
        app.seed("-seedSampleData", "-seedManagedCut")
        return read()
    }

    @Composable
    private fun Page(
        page: MacroCheckInsScreen,
        problem: BridgeProblem? = null,
        onRetry: () -> Unit = {},
    ) = CheckInsContent(
        MacroPageState(page, problem),
        given = emptyMap(),
        onBack = {},
        onRetry = onRetry,
        onAnswer = { _, _, _ -> },
    )

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(tag: String) = rule.waitUntil(timeoutMillis = READY_MILLIS) { exists(tag) }

    private fun chip(tag: String) = rule.onNodeWithTag("checkIn.$tag")

    private fun tap(tag: String) = chip(tag).performScrollTo().performClick()

    private fun words(node: SemanticsNode) =
        node.config
            .getOrNull(SemanticsProperties.Text)
            .orEmpty()
            .joinToString { it.text }

    private fun heard(tag: String) = words(rule.onNodeWithTag(tag).fetchSemanticsNode())

    private fun bounds(tag: String) = rule.onNodeWithTag(tag).fetchSemanticsNode().boundsInRoot

    /** The answer the store has, once it's [expected]. */
    private fun waitForAnswer(
        question: String,
        expected: String?,
    ) = rule.waitUntil(timeoutMillis = READY_MILLIS) {
        checkNotNull(read().rows[0].questions).questions.single { it.id == question }.chosen == expected
    }

    private fun TouchInjectionScope.doubleTap() {
        click()
        advanceEventTime(80)
        click()
    }

    private fun systemBack() = rule.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }

    // MARK: Over Plan

    @Test
    fun theCheckInsAreOverPlan() {
        open()
        val page = read()
        assertEquals("Plan", heard("checkIns.place"))
        val headings = rule.onAllNodes(isHeading()).fetchSemanticsNodes().map(::words)
        assertEquals("Check-ins", headings[0])
        assertTrue("${headings[1]}", headings[1].startsWith("Maintenance, "))
        assertEquals("Weekly check-ins", headings[2])
        val newest = page.rows[0]
        assertEquals(
            "Wed, Dec 16, ${"%,d".format(Locale.US, newest.kcal)} kcal, ${newest.reason}",
            heard("checkIns.week.0"),
        )
        assertEquals("Each week has its row", page.rows.size, page.rows.indices.count { exists("checkIns.week.$it") })
        assertFalse("It has the screen to itself", exists("tab.plan") || exists("tab.composer"))
        for (question in listOf("hunger", "tiredness", "keepGoing")) {
            val within = hasAnyAncestor(hasTestTag("checkIns.history"))
            val chips =
                SemanticsMatcher("on $question") { node ->
                    node.config.getOrNull(SemanticsProperties.TestTag)?.startsWith("checkIn.$question.") == true
                }
            assertTrue(question, rule.onAllNodes(within and chips).fetchSemanticsNodes().size >= 3)
        }
    }

    @Test
    fun backGoesToPlanAsItWas() {
        open()
        rule.onNodeWithTag("checkIns.back").performClick()
        waitFor("tab.plan")
        rule.waitUntil { !exists("checkIns.screen") }
        rule.onNodeWithTag("tab.plan").assertIsSelected()
        rule.letADoubleTapPass()
        rowToTheCheckIns().performClick()
        waitFor("checkIns.screen")
        systemBack()
        rule.waitUntil { !exists("checkIns.screen") }
        rule.onNodeWithTag("tab.plan").assertIsSelected()
    }

    @Test
    fun aReaderComesBackToTheRow() {
        openPlan()
        reader.turn(on = true)
        val row = rowToTheCheckIns()
        reader.goTo(row)
        row.performClick()
        waitFor("checkIns.history")
        rule.waitUntil { !exists("plan.screen") }
        val back = rule.onNodeWithTag("checkIns.back")
        reader.goTo(back)
        back.performClick()
        waitFor("plan.checkIn")
        rule.waitUntil("It's on the row", 5_000) { reader.isOn(rule.onNodeWithTag("plan.checkIn")) }
    }

    /** However far down they've read, as in iOS's bar. */
    @Test
    fun backStaysInReach() {
        open()
        val back = bounds("checkIns.back")
        val list = rule.onNodeWithTag("checkIns.list")
        list.performTouchInput { swipeUp() }
        rule.waitForIdle()
        val down = list.fetchSemanticsNode().config[SemanticsProperties.VerticalScrollAxisRange]
        assertTrue("It scrolls", down.value() > 0f)
        assertEquals(back, bounds("checkIns.back"))
    }

    /** One page opens, and the second tap answers nothing on it; and one is left, not Plan after it. */
    @Test
    fun aDoubleTapOpensAndLeavesOnePage() {
        openPlan()
        rowToTheCheckIns().performTouchInput { doubleTap() }
        waitFor("checkIns.history")
        rule.waitForIdle()
        assertEquals(emptyList<MacroWeekAnswer>(), bridge.sent)
        rule.letADoubleTapPass()
        rule.onNodeWithTag("checkIns.back").performTouchInput { doubleTap() }
        rule.waitUntil { !exists("checkIns.screen") }
        rule.onNodeWithTag("tab.plan").assertIsSelected()
        assertTrue(exists("plan.screen"))
    }

    @Test
    fun aRecreateKeepsThePage() {
        open()
        screen.emulateSavedInstanceStateRestore()
        waitFor("checkIns.history")
        assertFalse(exists("plan.screen"))
        systemBack()
        waitFor("plan.screen")
    }

    /** What was tapped is there still, though the page has read nothing of it yet. */
    @Test
    fun aRecreateKeepsAnAnswerOnItsWay() {
        open()
        val hold = CompletableDeferred<Unit>().also { bridge.hold = it }
        tap("hunger.aLot")
        screen.emulateSavedInstanceStateRestore()
        waitFor("checkIns.history")
        chip("hunger.aLot").assertIsSelected()
        hold.complete(Unit)
        waitForAnswer("hunger", "aLot")
        rule.waitForIdle()
        chip("hunger.aLot").assertIsSelected()
        assertEquals(listOf("aLot"), bridge.sent.map { it.choice })
    }

    // MARK: The questions

    @Test
    fun changeAnAnswerOnTheCheckInsPage() {
        open()
        val hold = CompletableDeferred<Unit>().also { bridge.hold = it }
        chip("hunger.aLot").assertIsNotSelected()
        tap("hunger.aLot")
        // At once: nothing has come back yet.
        chip("hunger.aLot").assertIsSelected()
        hold.complete(Unit)
        waitForAnswer("hunger", "aLot")
        chip("hunger.aLot").assertIsSelected()

        tap("hunger.some")
        waitForAnswer("hunger", "some")
        chip("hunger.some").assertIsSelected()
        chip("hunger.aLot").assertIsNotSelected()

        rule.letADoubleTapPass()
        tap("hunger.some")
        waitForAnswer("hunger", null)
        chip("hunger.some").assertIsNotSelected()
        assertEquals(listOf("aLot", "some", null), bridge.sent.map { it.choice })
    }

    /** The third puts the check-in away on Today, and here it can still be changed. */
    @Test
    fun allThreeStayToBeChanged() {
        open()
        tap("hunger.some")
        tap("tiredness.fine")
        tap("keepGoing.yes")
        waitForAnswer("keepGoing", "yes")
        rule.waitForIdle()
        tap("keepGoing.notSure")
        waitForAnswer("keepGoing", "notSure")
        chip("keepGoing.notSure").assertIsSelected()
        chip("hunger.some").assertIsSelected()
    }

    @Test
    fun aDoubleTapAnswersOnce() {
        open()
        chip("tiredness.fresh").performScrollTo().performTouchInput { doubleTap() }
        waitForAnswer("tiredness", "fresh")
        rule.waitForIdle()
        chip("tiredness.fresh").assertIsSelected()
        assertEquals(listOf("fresh"), bridge.sent.map { it.choice })
    }

    /** Another answer isn't the second half of anything, however soon it comes. */
    @Test
    fun aQuickChangeOfMindIsTaken() {
        open()
        // The narrowest phone has them one over the other, and it's the lower one that can be below the page's foot.
        chip("tiredness.fine").performScrollTo()
        val (from, to) =
            listOf("tiredness.fresh", "tiredness.fine").map {
                val node = chip(it).fetchSemanticsNode()
                assertEquals("$it is all in sight", node.size.height.toFloat(), node.boundsInRoot.height, 1f)
                node.boundsInRoot.center
            }
        rule.onNodeWithTag("checkIns.screen").performTouchInput {
            val origin = bounds("checkIns.screen").topLeft
            click(from - origin)
            advanceEventTime(80)
            click(to - origin)
        }
        // Both are sent before the store is asked, so that a failure says whether a tap was lost or its answer.
        rule.waitUntil(timeoutMillis = READY_MILLIS) { bridge.sent.map { it.choice } == listOf("fresh", "fine") }
        waitForAnswer("tiredness", "fine")
        assertEquals(listOf("fresh", "fine"), bridge.sent.map { it.choice })
        chip("tiredness.fine").assertIsSelected()
    }

    @Test
    fun aFailedAnswerGoesBack() {
        open()
        val hold = CompletableDeferred<Unit>().also { bridge.hold = it }
        bridge.failsOne.set(true)
        tap("keepGoing.no")
        chip("keepGoing.no").assertIsSelected()
        hold.complete(Unit)
        waitFor("root.problem")
        chip("keepGoing.no").assertIsNotSelected()
        assertNull(checkNotNull(read().rows[0].questions).questions.last().chosen)

        // The bar has just come up, and doesn't take the second half of a double tap on what it's over.
        rule.letADoubleTapPass()
        rule.onNodeWithTag("root.tryAgain").performClick()
        waitForAnswer("keepGoing", "no")
        rule.waitForIdle()
        chip("keepGoing.no").assertIsSelected()
    }

    /** Each chip says what it answers, so what's asked isn't read before them. */
    @Test
    fun aChipSaysItsQuestion() {
        val page = sent()
        show { Page(page) }
        val chip = chip("hunger.aLot").assertHeightIsAtLeast(48.dp).fetchSemanticsNode()
        assertEquals(listOf("How hungry: A lot"), chip.config[SemanticsProperties.ContentDescription])
        val asked = rule.onNodeWithText("How hungry were you?", useUnmergedTree = true).fetchSemanticsNode()
        assertTrue(SemanticsProperties.HideFromAccessibility in asked.config)
    }

    /** All three the same way: beside their answers, over them, and over answers that are one over another. */
    @Test
    fun atTwiceTheFontTheChipsStack() {
        val page = sent()
        var fontScale by mutableStateOf(1f)
        // A tablet's to begin with, whatever the screen is that this runs on.
        var width by mutableStateOf(640f)
        show {
            val window = LocalWindowInfo.current.containerSize.width
            CompositionLocalProvider(LocalDensity provides Density(window / width, fontScale)) { Page(page) }
        }

        fun question(text: String) = rule.onNodeWithText(text, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot

        fun chips(vararg tags: String) = tags.map { bounds("checkIn.$it") }
        val hungry = "How hungry were you?"
        val goOn = "Can you keep going?"

        // On a line with what's asked, and all from the same place.
        val (notReally, some) = chips("hunger.notReally", "hunger.some")
        assertTrue(
            question(hungry).right < notReally.left && question(hungry).center.y in notReally.top..notReally.bottom,
        )
        assertTrue(notReally.right < some.left && notReally.top == some.top)
        assertEquals(notReally.left, chips("keepGoing.yes").single().left, 0.5f)

        // Most phones'.
        width = 411f
        rule.waitForIdle()
        val (first, second) = chips("hunger.notReally", "hunger.some")
        assertTrue("Over them", question(hungry).bottom <= first.top + 0.5f)
        assertEquals(first.top, second.top, 0.5f)
        assertEquals(question(hungry).left, first.left, 0.5f)
        assertTrue(
            "One question has no more room than another",
            question(goOn).bottom <= chips("keepGoing.yes").single().top + 0.5f,
        )

        fontScale = 2f
        rule.waitForIdle()
        val (over, under) = chips("hunger.notReally", "hunger.some")
        assertEquals(over.bottom, under.top, 0.5f)
        assertEquals(over.left, under.left, 0.5f)
        val (yes, notSure) = chips("keepGoing.yes", "keepGoing.notSure")
        assertEquals("These would fit a line", yes.bottom, notSure.top, 0.5f)
    }

    // MARK: The list

    /** A week with the person's own numbers. */
    private fun own(day: String) =
        MacroCheckInRow(
            id = "old",
            day = day,
            own = true,
            kcal = 2100,
            reason = "Set by you.",
            said = "Hunger: A lot · Keep going: Yes",
            questions = null,
        )

    @Test
    fun aWeekSaysWhoseItIsAndHowItFelt() {
        val page = sent()
        val rows = page.rows.take(1) + List(7) { own("2026-12-07").copy(id = "$it") }
        show { Page(page.copy(rows = rows, more = true)) }
        assertEquals(
            "Mon, Dec 7, Yours, 2,100 kcal, Set by you., Hunger: A lot · Keep going: Yes",
            heard("checkIns.week.1"),
        )
        rule.onNodeWithText("The last 8").performScrollTo()
    }

    /** The day and whose numbers they are just fit a line at the largest text on the narrowest phone, in the phone's own font. */
    @Test
    fun whoseItIsGoesUnderADayThatFillsTheLine() {
        val page = sent().copy(rows = listOf(own("2026-12-23")))
        var fontScale by mutableStateOf(1f)
        show {
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, fontScale)) {
                Box(Modifier.width(280.dp).fillMaxHeight()) { Page(page) }
            }
        }

        /** Where the day is and whose it is, with both in sight. */
        fun line(): List<Rect> {
            rule.onNodeWithText("Yours", useUnmergedTree = true).performScrollTo()
            return listOf("Wed, Dec 23", "Yours").map {
                val node = rule.onNodeWithText(it, useUnmergedTree = true).fetchSemanticsNode()
                assertEquals("$it is all in sight", node.size.height.toFloat(), node.boundsInRoot.height, 1f)
                node.boundsInRoot
            }
        }
        val (day, whose) = line()
        assertTrue("Beside it", whose.left > day.right && whose.center.y in day.top..day.bottom)

        fontScale = 2f
        rule.waitForIdle()
        val (over, under) = line()
        assertTrue("Under it", under.top >= over.bottom)
        assertTrue("In one piece", under.width > under.height)
    }

    /** A page that has none is maintenance alone, with no card that has nothing in it. */
    @Test
    fun noneYetIsNoList() {
        val page = sent()
        show { Page(page.copy(rows = emptyList())) }
        assertTrue(exists("plan.maintenance") && !exists("checkIns.history"))
    }

    @Test
    fun aFailureKeepsThePageAndOffersToTryAgain() {
        val page = sent()
        var tries = 0
        show { Page(page, BridgeProblem.Unexpected, onRetry = { tries += 1 }) }
        rule.onNodeWithText("Couldn't load your check-ins.").assertExists()
        assertTrue(exists("checkIns.history"))
        rule.onNodeWithTag("checkIns.retry").performClick()
        rule.runOnIdle { assertEquals(1, tries) }
    }

    @Test
    fun atTwiceTheFontNothingIsCut() {
        val page = sent().let { it.copy(rows = it.rows + own("2026-12-23")) }
        show(fontScale = 2f, width = 320) { Page(page) }
        rule.assertNothingIsCut(atLeast = 17)
    }
}
