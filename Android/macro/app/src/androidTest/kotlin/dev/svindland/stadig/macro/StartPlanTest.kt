package dev.svindland.stadig.macro

import android.content.res.Configuration
import android.os.LocaleList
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
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasScrollAction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.test.espresso.Espresso
import dev.svindland.stadig.macro.plan.PlanContent
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroAppState
import dev.svindland.stadig.macro.shared.MacroOffers
import dev.svindland.stadig.macro.shared.MacroPlanResult
import dev.svindland.stadig.macro.shared.MacroPlanScreen
import dev.svindland.stadig.macro.shared.MacroPlanStart
import dev.svindland.stadig.macro.shared.MacroPlanState
import dev.svindland.stadig.macro.shared.MacroReplanRequest
import dev.svindland.stadig.macro.shared.MacroReplanScreen
import dev.svindland.stadig.macro.shared.plan
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.Locale
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

/** The real Swift bridge, noting what's asked, except for a start that's told to fail, or whose answer waits. */
private class Starts(
    private val real: MacroAppBridge,
) : MacroAppBridge by real {
    val sent = CopyOnWriteArrayList<MacroPlanStart>()

    /** The plan Replan had each time it asked, and the one it was given. */
    val replans = CopyOnWriteArrayList<Pair<String?, String?>>()
    val failsOne = AtomicBoolean(false)

    /** A start's answer waits for it, with the plan in force by then. */
    @Volatile
    var hold: CompletableDeferred<Unit>? = null

    override suspend fun startPlan(
        request: MacroPlanStart,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanResult> {
        sent += request
        if (failsOne.getAndSet(false)) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.startPlan(request, nowMillis, zoneId).also { hold?.await() }
    }

    override suspend fun replan(
        request: MacroReplanRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReplanScreen> =
        real.replan(request, nowMillis, zoneId).also {
            replans += request.held to (it as? BridgeResult.Ok)?.value?.offer?.id
        }
}

/** Starting a plan from Plan, over the real Swift core with the sample person, whose assessment is over. */
class StartPlanTest {
    private lateinit var bridge: Starts

    @get:Rule(order = 0)
    val app = ModelRule { real -> Starts(real).also { bridge = it } }

    @get:Rule(order = 1)
    val phone = PhoneRule()

    @get:Rule(order = 2)
    val rule = createComposeRule()

    private val screen by lazy { StateRestorationTester(rule) }

    /** The app on its Plan tab, over the sample person with [seed] besides, once [shows] is there. */
    private fun open(
        vararg seed: String,
        shows: String = "plan.start",
    ) {
        app.seed("-seedSampleData", *seed)
        val arguments = LaunchArguments.parse(listOf("-tab", "plan"), debug = true)
        show { RootScreen(app.model, arguments, clock = { app.now }) }
        waitFor(shows)
        rule.letADoubleTapPass()
    }

    /** On to the phases over what's on offer. */
    private fun choosePhase() {
        onThePage("plan.choosePhase").performClick()
        waitFor("phaseChooser.maintenance")
        rule.letADoubleTapPass()
    }

    /** Over a plan in its fourth week, on to Replan. */
    private fun replan() {
        rule.onNodeWithTag("plan.menu").performScrollTo().performClick()
        rule.onNodeWithTag("plan.replan").performClick()
        waitFor("replan.goals")
        rule.letADoubleTapPass()
    }

    private fun tap(tag: String) = rule.onNodeWithTag(tag).performScrollTo().performClick()

    private fun doubleTap(tag: String) =
        rule.onNodeWithTag(tag).performTouchInput {
            click()
            advanceEventTime(60)
            click()
        }

    private fun waitUntilGone(vararg tags: String) =
        rule.waitUntil(timeoutMillis = READY_MILLIS) { tags.none(::exists) }

    /** What Swift sends for the sample person. */
    private fun sent(vararg seed: String): MacroPlanScreen {
        app.seed("-seedSampleData", *seed)
        return (runBlocking { app.model.plan() } as BridgeResult.Ok).value
    }

    private fun show(
        fontScale: Float? = null,
        width: Int? = null,
        content: @Composable () -> Unit,
    ) = screen.setContent {
        val base = LocalConfiguration.current
        val phones = remember(base) { Configuration(base).apply { setLocales(LocaleList(Locale.US)) } }
        CompositionLocalProvider(
            LocalConfiguration provides phones,
            LocalDensity provides Density(LocalDensity.current.density, fontScale ?: LocalDensity.current.fontScale),
        ) {
            MacroTheme {
                Box(if (width == null) Modifier else Modifier.width(width.dp).fillMaxHeight()) { content() }
            }
        }
    }

    private fun revision() = (app.model.state.value as MacroAppState.Ready).status.revision

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(tag: String) = rule.waitUntil(timeoutMillis = READY_MILLIS) { exists(tag) }

    private fun isSaid(words: String) = rule.onAllNodesWithText(words).fetchSemanticsNodes().isNotEmpty()

    private fun bounds(tag: String): Rect = rule.onNodeWithTag(tag).fetchSemanticsNode().boundsInRoot

    /** The button on the page, scrolled into sight, and in the app clear of the tab's composer, which the page goes under. */
    private fun onThePage(tag: String): SemanticsNodeInteraction {
        val button = rule.onNodeWithTag(tag).performScrollTo()
        val composer = rule.onAllNodesWithTag("tab.composer").fetchSemanticsNodes().firstOrNull() ?: return button
        val under = bounds(tag).bottom - composer.boundsInRoot.top
        if (under > 0) {
            rule
                .onNodeWithTag(
                    "plan.screen",
                ).performSemanticsAction(SemanticsActions.ScrollBy) { val _ = it(0f, under) }
            rule.waitForIdle()
        }
        return button
    }

    private fun start() = onThePage("plan.start")

    // MARK: In the app

    @Test
    fun startingShowsThePlan() {
        open()
        start().assertTextEquals("Start cut")
        rule.onNodeWithTag("plan.start").performTouchInput {
            click()
            advanceEventTime(60)
            click()
        }
        waitFor("plan.currentPhase")
        rule.waitUntil { !exists("plan.offer") }
        rule.onNodeWithTag("plan.currentPhase").assertTextEquals("Cut")
        rule.onNodeWithTag("plan.week").assertTextEquals("week 1 of 15")
        assertEquals("A double tap is a start", 1, bridge.sent.size)
        assertTrue("The page says it", !exists("toast") && !exists("root.problem"))
    }

    /** Dimmed in its place, and what's tapped there meanwhile starts nothing. */
    @Test
    fun startHoldsItsPlaceWhileItRuns() {
        open()
        val hold = CompletableDeferred<Unit>().also { bridge.hold = it }
        start().assertIsEnabled()
        val before = bounds("plan.start")
        rule.onNodeWithTag("plan.start").performClick()
        rule.waitUntil(timeoutMillis = READY_MILLIS) { bridge.sent.size == 1 }
        rule.onNodeWithTag("plan.start").assertIsNotEnabled()
        assertEquals(before, bounds("plan.start"))
        rule.letADoubleTapPass()
        rule.onNodeWithTag("plan.start").performTouchInput { click() }
        rule.waitForIdle()
        assertEquals(1, bridge.sent.size)
        hold.complete(Unit)
        waitFor("plan.currentPhase")
    }

    @Test
    fun startingTakesThePlaceOfTheirOwnTargets() {
        open("-seedOwnTargets")
        rule.onNodeWithTag("plan.kcal").performScrollTo().assertTextEquals("2,100 kcal a day")
        assertTrue(isSaid(GIVES_WAY))
        start().performClick()
        waitFor("plan.currentPhase")
        rule.waitUntil { !exists("plan.offer") }
        rule.onNodeWithTag("plan.kcal").assertTextEquals("2,250 kcal a day")
        assertTrue(!exists("plan.ownTargets") && !isSaid(GIVES_WAY))
    }

    /** The page was read yesterday. Its offer isn't there any more, and today's is, to be looked at and started. */
    @Test
    fun yesterdaysOfferIsSaidToHaveChanged() {
        open()
        app.now += TimeUnit.DAYS.toMillis(1)
        start().performClick()
        rule.waitUntil(timeoutMillis = READY_MILLIS) { isSaid(CHANGED) }
        assertTrue("There's nothing to try again", !exists("root.tryAgain") && !exists("plan.currentPhase"))

        rule.waitUntil(timeoutMillis = READY_MILLIS) {
            rule.onAllNodesWithTag("plan.start").fetchSemanticsNodes().isNotEmpty() && isEnabled("plan.start")
        }
        rule.letADoubleTapPass()
        start().performClick()
        waitFor("plan.currentPhase")
        rule.waitUntil { !isSaid(CHANGED) }
        assertEquals(
            2,
            bridge.sent
                .map { it.offer }
                .distinct()
                .size,
        )
        assertEquals(
            2,
            bridge.sent
                .map { it.action }
                .distinct()
                .size,
        )
    }

    private fun isEnabled(tag: String) = runCatching { rule.onNodeWithTag(tag).assertIsEnabled() }.isSuccess

    @Test
    fun aStartThatFailsIsSaidAndTriedAgain() {
        open()
        bridge.failsOne.set(true)
        start().performClick()
        waitFor("root.problem")
        rule.onNodeWithText("Couldn't finish starting the plan").assertExists()
        rule.waitUntil { isEnabled("plan.start") }
        assertTrue(!exists("plan.currentPhase"))

        rule.letADoubleTapPass()
        rule.onNodeWithTag("root.tryAgain").performClick()
        waitFor("plan.currentPhase")
        rule.waitUntil { !exists("root.problem") }
        assertEquals(2, bridge.sent.size)
        assertEquals("The same start", 1, bridge.sent.distinct().size)
    }

    /** Tried again from Today a day later, the offer is gone, and no plan is there to stand as it does today. */
    @Test
    fun aRefusalSaysThePlanIsHereOnlyWhereItIs() {
        open()
        bridge.failsOne.set(true)
        start().performClick()
        waitFor("root.tryAgain")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("tab.today").performClick()
        waitFor("today.screen")
        app.now += TimeUnit.DAYS.toMillis(1)
        rule.letADoubleTapPass()
        rule.onNodeWithTag("root.tryAgain").performClick()
        rule.waitUntil(timeoutMillis = READY_MILLIS) { isSaid(CHANGED_ELSEWHERE) }
        assertTrue(!isSaid(CHANGED) && !exists("root.tryAgain"))

        rule.letADoubleTapPass()
        rule.onNodeWithTag("tab.plan").performClick()
        waitFor("plan.start")
        rule.waitUntil { isSaid(CHANGED) }
        assertTrue(!isSaid(CHANGED_ELSEWHERE))
    }

    // MARK: Another phase

    @Test
    fun choosingMaintenanceMakesItThePlan() {
        open()
        choosePhase()
        for (words in listOf("Choose a phase", OVER_WHATS_RECOMMENDED, "Hold weight; train and recover well.")) {
            assertTrue(words, isSaid(words))
        }
        rule.onNodeWithTag("phaseChooser.cut").assertTextEquals("Cut", "Recommended", CUT)
        rule.onNodeWithTag("phaseChooser.maintenance").performScrollTo()
        doubleTap("phaseChooser.maintenance")
        waitFor("plan.currentPhase")
        waitUntilGone("phaseChooser.sheet", "plan.offer")
        rule.onNodeWithTag("plan.currentPhase").assertTextEquals("Maintenance")
        assertEquals("A double tap is a start", listOf("maintenance"), bridge.sent.map { it.choice })
        assertTrue("The page says it", !exists("toast") && !exists("root.problem"))
    }

    /** The sheet comes up over the finger that asked for it, and a phase's row or the page behind would take the second tap. */
    @Test
    fun aDoubleTapOpensThePhasesAndStartsNothing() {
        open()
        val _ = onThePage("plan.choosePhase")
        doubleTap("plan.choosePhase")
        waitFor("phaseChooser.maintenance")
        rule.letADoubleTapPass()
        rule.waitForIdle()
        assertTrue(exists("phaseChooser.maintenance") && !exists("phaseChooser.miniCut.start"))
        val isCalled = { title: String -> SemanticsMatcher.expectValue(SemanticsProperties.PaneTitle, title) }
        rule.onNodeWithTag("phaseChooser.sheet").assert(isCalled("Choose a phase"))
        doubleTap("phaseChooser.miniCut")
        waitFor("phaseChooser.miniCut.start")
        rule.letADoubleTapPass()
        rule.waitForIdle()
        assertTrue(exists("phaseChooser.miniCut.start"))
        rule.onNodeWithTag("phaseChooser.sheet").assert(isCalled("Mini-cut"))
        assertEquals(emptyList<MacroPlanStart>(), bridge.sent)
    }

    @Test
    fun aMiniCutUntilTheTrip() {
        open("-seedTrip")
        choosePhase()
        tap("phaseChooser.miniCut")
        waitFor("phaseChooser.miniCut.trip")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("phaseChooser.miniCut.trip").assertIsSelected()
        assertTrue(isSaid("From today to Tue, Jan 5, the day before your trip."))
        tap("phaseChooser.miniCut.weeks.2")
        rule.onNodeWithTag("phaseChooser.miniCut.trip").assertIsNotSelected()
        assertTrue(isSaid("From today to Sun, Dec 27."))
        tap("phaseChooser.miniCut.trip")
        rule.onNodeWithTag("phaseChooser.miniCut.start").performClick()
        waitFor("plan.currentPhase")
        waitUntilGone("phaseChooser.sheet", "plan.offer")
        rule.onNodeWithTag("plan.currentPhase").assertTextEquals("Mini-cut")
        rule.onNodeWithTag("plan.week").assertTextEquals("week 1 of 3")
        assertEquals(listOf("trip"), bridge.sent.map { it.choice })
    }

    /** By its word, and by the phone's Back. Only from the phases do they close the sheet. */
    @Test
    fun backFromTheLengthReturnsToThePhases() {
        open()
        choosePhase()
        for (back in listOf({ tapTheBar("phaseChooser.back") }, { Espresso.pressBack() })) {
            tap("phaseChooser.miniCut")
            waitFor("phaseChooser.miniCut.start")
            rule.letADoubleTapPass()
            tap("phaseChooser.miniCut.weeks.6")
            back()
            waitFor("phaseChooser.maintenance")
            assertTrue(!exists("phaseChooser.miniCut.start"))
            rule.letADoubleTapPass()
        }
        tapTheBar("phaseChooser.cancel")
        waitUntilGone("phaseChooser.sheet")
        assertTrue(exists("plan.start") && bridge.sent.isEmpty())
    }

    private fun tapTheBar(tag: String) {
        rule.onNodeWithTag(tag).performClick()
    }

    @Test
    @TwiceTheText
    fun backFromTheLengthKeepsTheListsPlace() {
        open()
        choosePhase()
        val top = bounds("phaseChooser.miniCut")
        // Not as far as the end, which is nearer for a moment as the sheet grows back.
        rule
            .onNode(hasScrollAction() and hasAnyAncestor(hasTestTag("phaseChooser.sheet")))
            .performSemanticsAction(SemanticsActions.ScrollBy) { scrollBy -> assertTrue(scrollBy(0f, 40f)) }
        rule.waitForIdle()
        val place = bounds("phaseChooser.miniCut")
        assertTrue("$place, from $top", place.top < top.top)
        rule.onNodeWithTag("phaseChooser.miniCut").performClick()
        waitFor("phaseChooser.miniCut.start")
        rule.letADoubleTapPass()
        tapTheBar("phaseChooser.back")
        waitFor("phaseChooser.miniCut")
        rule.waitForIdle()
        assertEquals(place, bounds("phaseChooser.miniCut"))
    }

    /** It's said once, over the phases, and only its own Try again ends it. */
    @Test
    fun aFailureStaysInTheSheet() {
        open()
        choosePhase()
        bridge.failsOne.set(true)
        tap("phaseChooser.maintenance")
        waitFor("phaseChooser.problem")
        rule.onNodeWithTag("phaseChooser.problem").assertTextEquals("Couldn't finish starting the plan")
        assertTrue("The root is behind it", !exists("root.problem"))

        // Let go of with the failure in it, the page has it.
        rule.letADoubleTapPass()
        tapTheBar("phaseChooser.cancel")
        waitUntilGone("phaseChooser.sheet")
        waitFor("root.problem")
        rule.letADoubleTapPass()
        choosePhase()
        rule.waitUntil { exists("phaseChooser.problem") && !exists("root.problem") }
        rule.letADoubleTapPass()
        tap("phaseChooser.tryAgain")
        waitFor("plan.currentPhase")
        waitUntilGone("phaseChooser.sheet", "root.problem")
        assertEquals(2, bridge.sent.size)
        assertEquals("The same start", 1, bridge.sent.distinct().size)
    }

    /** What failed isn't what's chosen any more, so there's nothing on screen that would start it. */
    @Test
    fun anotherLengthLetsGoOfTheOneThatFailed() {
        open()
        choosePhase()
        tap("phaseChooser.miniCut")
        waitFor("phaseChooser.miniCut.start")
        rule.letADoubleTapPass()
        tap("phaseChooser.miniCut.weeks.6")
        bridge.failsOne.set(true)
        rule.onNodeWithTag("phaseChooser.miniCut.start").performClick()
        waitFor("phaseChooser.tryAgain")
        rule.letADoubleTapPass()
        tap("phaseChooser.miniCut.weeks.2")
        rule.waitUntil { !exists("phaseChooser.problem") && !exists("phaseChooser.tryAgain") }

        rule.letADoubleTapPass()
        rule.onNodeWithTag("phaseChooser.miniCut.start").performClick()
        waitFor("plan.currentPhase")
        waitUntilGone("phaseChooser.sheet", "root.problem")
        assertEquals(listOf<String?>("weeks.6", "weeks.2"), bridge.sent.map { it.choice })
    }

    // MARK: Replan

    @Test
    fun replanSavesNothingUntilUsed() {
        open("-seedManagedCut", shows = "plan.currentPhase")
        rule.onNodeWithTag("plan.week").assertTextEquals("week 4 of 15")
        val before = revision()
        replan()
        rule.onNodeWithTag("replan.goals").assertTextEquals("For Bigger and stronger and Leaner, from today.")
        tapTheBar("replan.cancel")
        waitUntilGone("replan.sheet")
        rule.onNodeWithTag("plan.week").assertTextEquals("week 4 of 15")
        assertTrue(bridge.sent.isEmpty())
        assertEquals(before, revision())

        rule.letADoubleTapPass()
        replan()
        assertEquals("It's planned again as it opens", listOf(null, null), bridge.replans.map { it.first })
        doubleTap("replan.use")
        waitUntilGone("replan.sheet")
        assertTrue("It's in", revision() > before)
        rule.waitForIdle()
        rule.onNodeWithTag("plan.week").assertTextEquals("week 4 of 15")
        assertEquals(listOf(bridge.replans.last().second to null), bridge.sent.map { it.offer to it.choice })
        assertTrue(!exists("root.problem"))
    }

    @Test
    fun aPhaseOverReplanClosesBoth() {
        open("-seedManagedCut", shows = "plan.currentPhase")
        replan()
        rule.onNodeWithTag("replan.choose").performClick()
        waitFor("phaseChooser.recomp")
        rule.letADoubleTapPass()
        Espresso.pressBack()
        waitUntilGone("phaseChooser.sheet")
        assertTrue("Back to Replan", exists("replan.goals"))
        rule.letADoubleTapPass()
        rule.onNodeWithTag("replan.choose").performClick()
        waitFor("phaseChooser.recomp")
        rule.letADoubleTapPass()
        tap("phaseChooser.recomp")
        waitUntilGone("phaseChooser.sheet", "replan.sheet")
        rule.waitUntil { exists("plan.currentPhase") && !isSaid("week 4 of 15") }
        rule.onNodeWithTag("plan.currentPhase").assertTextEquals("Recomp")
        assertEquals(listOf(bridge.replans.last().second to "recomp"), bridge.sent.map { it.offer to it.choice })
    }

    @Test
    fun replanSurvivesARecreate() {
        open("-seedManagedCut", shows = "plan.currentPhase")
        replan()
        rule.onNodeWithTag("replan.choose").performClick()
        waitFor("phaseChooser.miniCut")
        rule.letADoubleTapPass()
        tap("phaseChooser.miniCut")
        waitFor("phaseChooser.miniCut.start")
        rule.letADoubleTapPass()
        tap("phaseChooser.miniCut.weeks.6")
        screen.emulateSavedInstanceStateRestore()
        waitFor("phaseChooser.miniCut.start")
        rule.onNodeWithTag("phaseChooser.miniCut.weeks.6").assertIsSelected()
        assertTrue(exists("replan.goals"))
        assertEquals("It's the plan there was", 1, bridge.replans.size)
        rule.letADoubleTapPass()
        rule.onNodeWithTag("phaseChooser.miniCut.start").performClick()
        waitUntilGone("phaseChooser.sheet", "replan.sheet")
        rule.waitUntil { isSaid("week 1 of 6") }
        assertEquals(1, bridge.sent.size)
    }

    /** Yesterday's plan isn't one to use: it's worked out again, and what's then used is what's read. */
    @Test
    fun replanPastMidnightIsTodays() {
        open("-seedManagedCut", shows = "plan.currentPhase")
        replan()
        app.now += TimeUnit.DAYS.toMillis(1)
        rule.runOnUiThread { app.model.refresh() }
        rule.waitUntil(timeoutMillis = READY_MILLIS) { bridge.replans.size == 2 }
        val (yesterdays, todays) = bridge.replans.map { it.second }
        assertEquals("It's asked for by the one it had", yesterdays, bridge.replans[1].first)
        assertTrue(todays != null && todays != yesterdays)
        rule.waitUntil { isEnabled("replan.use") }
        rule.letADoubleTapPass()
        rule.onNodeWithTag("replan.use").performClick()
        waitUntilGone("replan.sheet")
        assertEquals(listOf(todays), bridge.sent.map { it.offer })
        assertTrue(!exists("root.problem"))
    }

    @Test
    fun theirOwnTargetsGiveWayToReplansToo() {
        open("-seedPlan", "-seedOwnTargets", shows = "plan.currentPhase")
        replan()
        assertTrue(isSaid(GIVES_WAY))
        rule.onNodeWithTag("replan.choose").performClick()
        waitFor("phaseChooser.maintenance")
        assertTrue(isSaid(OVER_THEIR_OWN))
    }

    /** The foot stays under what scrolls, whole, with its buttons in the window. */
    @Test
    @TwiceTheText
    fun atTwiceTheFontTheFootIsReachable() {
        open("-seedPlan", "-seedOwnTargets", "-seedTrip", shows = "plan.currentPhase")
        replan()
        // What Material has for it: a reader closes the sheet by it.
        val handle =
            rule
                .onNode(
                    SemanticsMatcher.keyIsDefined(SemanticsActions.Dismiss),
                ).fetchSemanticsNode()
                .boundsInRoot
        assertEquals("Its word is level with the handle", handle.center.y, bounds("replan.cancel").center.y, 1f)
        for (tag in listOf("replan.use", "replan.choose")) rule.onNodeWithTag(tag).assertIsDisplayed()
        tap("replan.why")
        rule.letADoubleTapPass()
        rule.assertNothingIsCut(atLeast = 12, sheet = "replan.sheet")
        for (tag in listOf("replan.use", "replan.choose")) rule.onNodeWithTag(tag).assertIsDisplayed()
        rule.onNodeWithTag("replan.choose").performClick()
        waitFor("phaseChooser.miniCut")
        rule.letADoubleTapPass()
        rule.assertNothingIsCut(atLeast = 15, sheet = "phaseChooser.sheet")
        tap("phaseChooser.miniCut")
        waitFor("phaseChooser.miniCut.start")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("phaseChooser.miniCut.start").assertIsDisplayed()
        rule.assertNothingIsCut(atLeast = 11, sheet = "phaseChooser.sheet")
    }

    /** A debug launch opens on each of them (docs/macro.md has iOS's). */
    @Test
    fun aLaunchOpensTheSheetItNames() {
        app.seed("-seedSampleData")
        val arguments = LaunchArguments.parse(listOf("-tab", "plan", "-sheet", "phase", "-miniCutLength"), debug = true)
        show { RootScreen(app.model, arguments, clock = { app.now }) }
        waitFor("phaseChooser.miniCut.start")
        rule.onNodeWithTag("phaseChooser.miniCut.weeks.4").assertIsSelected()
        rule.letADoubleTapPass()
        tapTheBar("phaseChooser.back")
        waitFor("phaseChooser.maintenance")
        rule.letADoubleTapPass()
        tapTheBar("phaseChooser.cancel")
        waitUntilGone("phaseChooser.sheet")
        screen.emulateSavedInstanceStateRestore()
        waitFor("plan.start")
        assertTrue("Once", !exists("phaseChooser.sheet"))
    }

    // MARK: On the page

    /** Another offer comes to where the tapped one was: the second tap of a double tap mustn't start what nobody has read. */
    @Test
    fun aDoubleTapDoesntStartTheNextOffer() {
        val page = sent()
        val offer = page.recommendation!!
        var now by mutableStateOf(offer)
        val started = mutableListOf<String>()
        show {
            PlanContent(
                MacroPlanState(page.copy(recommendation = now), null),
                sent = null,
                held = emptySet(),
                taps(
                    start = {
                        started += it.id
                        now = offer.copy(id = "another")
                    },
                ),
            )
        }
        start()
        val place = bounds("plan.start")
        start().performClick()
        rule.waitForIdle()
        assertEquals(place, bounds("plan.start"))
        rule.onNodeWithTag("plan.start").performClick()
        assertEquals(listOf(offer.id), started)
        rule.letADoubleTapPass()
        rule.onNodeWithTag("plan.start").performClick()
        assertEquals(listOf(offer.id, "another"), started)
    }

    /** What's said of a failed read goes, and its button with it: Start comes up to where the finger is. */
    @Test
    fun aDoubleTapOnTryAgainDoesntStartThePlan() {
        val page = sent()
        var problem by mutableStateOf<BridgeProblem?>(BridgeProblem.Storage)
        val started = mutableListOf<String>()
        show {
            PlanContent(
                MacroPlanState(page, problem),
                sent = null,
                held = emptySet(),
                taps(
                    retry = { problem = null },
                    start = { started += it.id },
                ),
            )
        }
        // The two are a page apart here, so it's pressed without going to it.
        start()
        rule.onNodeWithTag("plan.retry").performSemanticsAction(SemanticsActions.OnClick)
        rule.waitUntil { !exists("plan.retry") }
        rule.onNodeWithTag("plan.start").performClick()
        assertEquals(emptyList<String>(), started)
        rule.letADoubleTapPass()
        rule.onNodeWithTag("plan.start").performClick()
        assertEquals(listOf(page.recommendation!!.id), started)
    }

    /** The plan after one that's over is on the same card, over what's left of the old one. */
    @Test
    fun whatComesAfterAFinishedPlanStartsToo() {
        val page = sent()
        val next = page.recommendation!!.copy(id = "next", kind = MacroOffers.FINISHED, givesWay = true)
        val started = mutableListOf<String>()
        show {
            PlanContent(
                MacroPlanState(page.copy(canReplan = true, recommendation = null, next = next), null),
                sent = null,
                held = emptySet(),
                taps(start = { started += it.id }),
            )
        }
        start().assertTextEquals("Start cut")
        val sentence = rule.onNodeWithText(GIVES_WAY).fetchSemanticsNode().boundsInRoot
        assertTrue("It's read before the button", sentence.bottom <= bounds("plan.start").top)
        rule.onNodeWithTag("plan.start").performClick()
        assertEquals(listOf("next"), started)
    }

    @Test
    fun anEarlyLookHasNothingToStart() {
        val page = sent()
        val early = page.recommendation!!.copy(kind = MacroOffers.EARLY)
        show {
            PlanContent(
                MacroPlanState(page.copy(recommendation = early), null),
                sent = null,
                held = emptySet(),
                taps(),
            )
        }
        assertTrue(exists("plan.offer") && !exists("plan.start") && !exists("plan.choosePhase"))
    }

    @Test
    fun choosingAndPlanningAgainAreAskedForByThePage() {
        val page = sent()
        val offer = page.recommendation!!
        var hasPlan by mutableStateOf(false)
        val asked = mutableListOf<String>()
        show {
            PlanContent(
                MacroPlanState(page.copy(canReplan = hasPlan, next = offer), null),
                sent = null,
                held = emptySet(),
                taps(
                    choose = asked::add,
                    replan = { asked += "replan" },
                ),
            )
        }
        rule.onNodeWithTag("plan.choosePhase").performScrollTo().assertTextEquals("Choose a different phase")
        assertTrue(bounds("plan.start").bottom <= bounds("plan.choosePhase").top)
        rule.onNodeWithTag("plan.choosePhase").assertHeightIsAtLeast(48.dp).performClick()
        assertEquals(listOf(offer.id), asked)

        assertTrue("There's no plan to plan again", !exists("plan.menu"))
        hasPlan = true
        waitFor("plan.menu")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("plan.menu").performScrollTo().performClick()
        rule.onNodeWithTag("plan.replan").assertTextEquals("Replan…").performClick()
        rule.waitUntil { !exists("plan.replan") }
        assertEquals(listOf(offer.id, "replan"), asked)
    }

    /** Every phase there is, the longest names among them. */
    @Test
    fun atTwiceTheFontTheButtonsAreWhole() {
        val page = sent()
        val offer = page.recommendation!!.copy(givesWay = true)
        var label by mutableStateOf("Cut")
        show(fontScale = 2f, width = 320) {
            val phase = offer.phases[0].copy(label = label)
            PlanContent(
                MacroPlanState(page.copy(canReplan = true, next = offer.copy(phases = listOf(phase))), null),
                sent = null,
                held = emptySet(),
                taps(),
            )
        }
        val aLine = start().fetchSemanticsNode().size.height
        for (name in listOf("Maintenance", "Reverse diet", "Lean bulk")) {
            label = name
            rule.waitForIdle()
            start().assertTextEquals("Start ${name.lowercase()}")
            rule.assertNothingIsCut(atLeast = 8)
        }
        label = "Reverse diet"
        rule.waitForIdle()
        assertTrue("It grows", start().fetchSemanticsNode().size.height > aLine)
        val title = rule.onNodeWithText("Plan").fetchSemanticsNode().boundsInRoot
        assertTrue("The menu stands clear of the title", title.right <= bounds("plan.menu").left)
    }

    private companion object {
        const val GIVES_WAY = "Starting it uses the plan's targets in place of your own."
        const val CHANGED = "This plan has changed since you opened it. Here it is as it stands today."
        const val OVER_WHATS_RECOMMENDED =
            "Your own choice over the recommendation. Targets still adapt each week from your logs and weigh-ins."
        const val OVER_THEIR_OWN =
            "Your own choice over the recommendation. Its targets take over from yours, and adapt each week from " +
                "your logs and weigh-ins."
        const val CUT = "Lose fat steadily over a few months."
        const val CHANGED_ELSEWHERE = "This plan has changed since you opened it."
    }
}
