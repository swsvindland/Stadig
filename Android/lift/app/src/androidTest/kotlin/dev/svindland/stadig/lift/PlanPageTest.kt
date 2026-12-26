package dev.svindland.stadig.lift

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsNotDisplayed
import androidx.compose.ui.test.hasParent
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.navigation3.runtime.NavKey
import androidx.test.espresso.Espresso
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.plan.OnPlan
import dev.svindland.stadig.lift.plan.PlanContent
import dev.svindland.stadig.lift.plan.WeekBars
import dev.svindland.stadig.lift.shared.LiftAppBridge
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.NextBlockPromptView
import dev.svindland.stadig.lift.shared.PageState
import dev.svindland.stadig.lift.shared.PlanLifeRow
import dev.svindland.stadig.lift.shared.PlanOptionsView
import dev.svindland.stadig.lift.shared.PlanScreen
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.ReplanPromptView
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.lift.shared.WeekBarView
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.time.Instant
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicLong

/** The real Swift bridge, except that Plan can't be read while a test says so, and is [made] into what no launch has. */
private class PlanFails(
    private val real: LiftAppBridge,
) : LiftAppBridge by real {
    val failing = AtomicBoolean(false)

    @Volatile
    var made: (PlanScreen) -> PlanScreen = { it }

    override suspend fun plan(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<PlanScreen> {
        if (failing.get()) return BridgeResult.Failed(BridgeProblem.Storage)
        val answer = real.plan(nowMillis, zoneId)
        return if (answer is BridgeResult.Ok) BridgeResult.Ok(made(answer.value)) else answer
    }
}

/** Plan and the pages under it on a device: the sample lifter's block on Wednesday 16 December 2026, from the real Swift. */
class PlanPageTest {
    @get:Rule
    val rule = createComposeRule()

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val bridge = PlanFails(RealLiftAppBridge("", "", inMemory = true))

    /** Each call is a second after the last, so a newer write is newer. */
    private val clock = AtomicLong(NOON)
    private val model =
        LiftAppModel(
            bridge,
            { clock.addAndGet(1_000) },
            MutableStateFlow("Europe/Oslo"),
            {},
            scope,
            RestAlarm.None,
            { true },
        )

    @After
    fun letGo() {
        model.close()
        scope.cancel()
    }

    private fun host(
        initial: List<NavKey> = listOf(PlanKey),
        fontScale: Float = 1f,
        first: String = "plan.block",
        flags: List<String> = emptyList(),
    ) {
        val arguments = LaunchArguments.parse(listOf("-seedSampleData") + flags, debug = true)
        runBlocking { model.debugSession(checkNotNull(arguments.debugSession)) }
        rule.setContent {
            val base = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(base.density, fontScale)) {
                StadigTheme(accent = Ink.lift) {
                    MainScreen(
                        model,
                        LaunchArguments.NONE.copy(uiTesting = true),
                        initial = initial,
                        clock = clock::get,
                    )
                }
            }
        }
        waitFor(first)
        rule.letADoubleTapPass()
    }

    private fun count(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().size

    private fun exists(tag: String) = count(tag) > 0

    // The first call loads the Swift libraries: a slow emulator takes a while.
    private fun waitFor(tag: String) = rule.waitUntil("$tag is there", 30_000) { exists(tag) }

    /** A tap that's meant, not the second of two, on the thing scrolled to. */
    private fun tap(
        tag: String,
        index: Int = 0,
        scrolls: Boolean = true,
    ) {
        val node = rule.onAllNodesWithTag(tag)[index]
        // Back stands over what scrolls.
        if (scrolls && isScrolled(node.fetchSemanticsNode())) node.performScrollTo()
        rule.letADoubleTapPass()
        node.performClick()
        rule.waitForIdle()
    }

    @Test
    fun theBlockShowsItsWeeks() {
        host(flags = listOf("-strengthBlock"))
        assertTrue(rule.drawn("plan.eyebrow"), rule.drawn("plan.eyebrow").startsWith("CURRENT BLOCK · ENDS "))
        val line = checkNotNull(Regex("""week (\d+) of (\d+)$""").find(rule.drawn("plan.blockLine")))
        val (week, weeks) = line.destructured
        assertEquals("A bar a week", weeks.toInt(), count("plan.week"))
        val spoken = (0 until weeks.toInt()).map { rule.rowWords("plan.week", it).words.single() }
        assertEquals("This week says so: $spoken", "Week $week, Now", spoken[week.toInt() - 1])
        assertTrue("The deload goes by its name: $spoken", spoken.last().startsWith("Deload"))
    }

    @Test
    fun whyOpensItsPageAndSources() {
        host()
        tap("plan.why")
        waitFor("plan.whyCard")
        assertFalse("A page hides the tabs", exists("tab.plan"))
        rule.onNodeWithTag("plan.whyFacts").performScrollTo().assertIsDisplayed()
        tap("plan.why.sources")
        waitFor("sources.done")
        tap("sources.done", scrolls = false)
        rule.waitUntil("The sources went", 10_000) { !exists("sources.done") }
        tap("plan.back")
        waitFor("plan.block")
        waitFor("tab.plan")
    }

    @Test
    fun everyDayOpensTheDays() {
        host()
        val days = rule.drawn("plan.allDays").filter { it.isDigit() }.toInt()
        tap("plan.allDays")
        waitFor("plan.blockDay")
        assertEquals("A card a day", days, count("plan.blockDay"))
        val drawn = (0 until days).map { rule.drawn("plan.blockDay", it) }
        assertEquals("One of them is next: $drawn", 1, drawn.count { "NEXT" in it })
        tap("plan.blockDay", index = days - 1)
        waitFor("day.slot")
        tap("plan.back")
        // Back to the days, and then to Plan.
        waitFor("plan.blockDay")
        Espresso.pressBack()
        waitFor("plan.block")
    }

    @Test
    fun aPlannedSessionOpensItsDay() {
        host()
        val row = rule.rowWords("plan.day")
        assertEquals("It's a button that says its state", Role.Button to true, row.role to row.pressed)
        assertTrue("${row.state}", row.state in listOf("Today", "Planned"))
        tap("plan.day")
        waitFor("day.slot")
        assertTrue("$row", rule.drawn("plan.dayPage").contains(row.words[1]))
    }

    @Test
    fun aSlotOpensItsExercise() {
        host()
        tap("plan.day")
        waitFor("day.slot")
        val row = rule.rowWords("day.slot")
        assertEquals("It's a button", Role.Button to true, row.role to row.pressed)
        tap("day.slot")
        waitFor("library.name")
        assertEquals(row.words.first(), rule.drawn("library.name"))
        assertFalse("It goes back to the day, and doesn't close", exists("library.close"))
        tap("library.back", scrolls = false)
        waitFor("day.slot")
        rule.waitUntil("The exercise's page went", 10_000) { !exists("library.detail") }
    }

    /** The room after the session, which has a page as an exercise does. */
    @Test
    fun theSaunaOpensItsRoom() {
        host(flags = listOf("-gymSauna"))
        tap("plan.day")
        waitFor("day.heat")
        val room = rule.rowWords("day.heat").words.first()
        tap("day.heat")
        waitFor("library.name")
        assertEquals(room, rule.drawn("library.name"))
    }

    /** `-exercise`: over Plan, which Back shows. */
    @Test
    fun aLaunchOpensAnExerciseOverPlan() {
        val arguments =
            LaunchArguments.parse(
                listOf("-seedSampleData", "-exercise", "barbell-bench-press"),
                debug = true,
            )
        runBlocking { model.debugSession(checkNotNull(arguments.debugSession)) }
        rule.setContent { StadigTheme(accent = Ink.lift) { RootScreen(model, arguments) } }
        waitFor("library.name")
        assertEquals("Barbell Bench Press", rule.drawn("library.name"))
        rule.letADoubleTapPass()
        Espresso.pressBack()
        waitFor("plan.block")
    }

    /** Its record, over Plan, as History opens it. */
    @Test
    fun aDoneSessionOpensItsDetail() {
        host()
        rule.onAllNodesWithTag("plan.session")[0].performScrollTo().assertIsDisplayed()
        val row = rule.rowWords("plan.session")
        assertEquals(RowWords(row.words, state = "Done"), row)
        rule.letADoubleTapPass()
        rule.onAllNodesWithTag("plan.session")[0].performClick()
        waitFor("sessionDetail.set")
        val page = rule.drawn("sessionDetail.screen")
        assertTrue(page, page.startsWith("HISTORY · "))
        tap("sessionDetail.back")
        waitFor("plan.block")
    }

    /** From the menu, as iOS's, and then by its row (F10): what's ahead has nothing to end, and Delete calls it off. */
    @Test
    fun aVacationAheadCanBeReopenedAndDeleted() {
        host()
        assertFalse(exists("plan.lifeMode"))
        tap("plan.options")
        waitFor("plan.addVacation")
        tap("plan.addVacation", scrolls = false)
        waitFor("lifeMode.save")
        tap("lifeMode.save", scrolls = false)
        rule.waitUntil("The sheet goes", 15_000) { !exists("lifeMode.sheet") }
        waitFor("plan.lifeMode")
        val row = rule.rowWords("plan.lifeMode")
        assertEquals("Vacation", row.words.first())
        assertEquals("It opens", Role.Button to true, row.role to row.pressed)
        tap("plan.lifeMode")
        waitFor("lifeMode.delete")
        tap("lifeMode.delete")
        rule.waitUntil("The sheet goes", 15_000) { !exists("lifeMode.sheet") }
        rule.waitUntil("Its row goes", 15_000) { !exists("plan.lifeMode") }
    }

    /** The menu closes on a tap, and its switch says what Swift has saved, on this visit and the next. */
    @Test
    fun prioritiseStaysAsItWasPut() {
        host()

        fun isOn() =
            rule
                .onNodeWithTag("plan.prioritise")
                .fetchSemanticsNode()
                .config
                .getOrNull(SemanticsProperties.ToggleableState) == ToggleableState.On

        fun open() {
            tap("plan.options")
            waitFor("plan.prioritise")
        }

        fun flip() {
            tap("plan.prioritise", scrolls = false)
            rule.waitUntil("The menu closed", 10_000) { !exists("plan.prioritise") }
        }
        open()
        val before = isOn()
        flip()
        open()
        rule.waitUntil("It's saved", 10_000) { isOn() != before }
        Espresso.pressBack()
        rule.waitUntil("The menu closed", 10_000) { !exists("plan.prioritise") }
        tap("tab.today", scrolls = false)
        waitFor("today.screen")
        tap("tab.plan", scrolls = false)
        waitFor("plan.block")
        open()
        assertEquals("It's as it was left", !before, isOn())
        flip()
        open()
        rule.waitUntil("It's put back", 10_000) { isOn() == before }
    }

    /** No launch has someone set up without a block, so this is the page over a screen that says so; the bridge's tests have the answer. */
    @Test
    fun noBlockStartsTheAssessment() {
        val started = AtomicInteger()
        val screen =
            PlanScreen(
                block = null,
                canStartAssessment = true,
                prompt = null,
                replan = null,
                options =
                    PlanOptionsView(
                        planNextBlock = false,
                        replan = null,
                        autoPrioritise = false,
                        focus = emptyList(),
                    ),
                priorities = null,
                week = null,
                life = listOf(PlanLifeRow("1", "injury", "2026-12-16", end = null)),
            )
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                PlanContent(PageState(screen, null), OnPlan(startAssessment = { started.incrementAndGet() }))
            }
        }
        assertEquals(
            "No block yet Finish setup to start your assessment. Start your assessment",
            rule.drawn("plan.noBlock"),
        )
        assertFalse("Nothing says when a block ends", exists("plan.eyebrow"))
        assertEquals("Injury Since Wed, Dec 16", rule.drawn("plan.lifeMode"))
        tap("plan.startAssessment")
        assertEquals(1, started.get())
    }

    /** What was read before stays, with a way to read again. */
    @Test
    fun aPlanThatCantBeReadSaysSo() {
        bridge.failing.set(true)
        host(first = "plan.retry")
        assertFalse(exists("plan.block"))
        bridge.failing.set(false)
        tap("plan.retry")
        waitFor("plan.block")
        assertFalse(exists("plan.retry"))
    }

    /** A day is where the button was, and opens on a tap. */
    @Test
    fun theSecondTapOnTryAgainOpensNoDay() {
        bridge.failing.set(true)
        host(initial = listOf(PlanKey, PlanDaysKey), first = "plan.retry")
        bridge.failing.set(false)
        rule.doubleTapInPlace("plan.retry", within = "plan.daysPage") { exists("plan.blockDay") }
        rule.waitForIdle()
        assertFalse("A day opened", exists("plan.dayPage"))
        assertTrue(exists("plan.daysPage"))
    }

    /** No week of it is this one, and what it came to is at its end. */
    @Test
    fun aBlockThatsOverShowsItsLastWeek() {
        val bars =
            (1..6).map {
                WeekBarView(
                    number = it,
                    deload = it == 6,
                    height = 0.8,
                    state = "done",
                    current = false,
                    done = true,
                    away = false,
                )
            }
        rule.setContent {
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, 2f)) {
                StadigTheme(accent = Ink.lift) { Box(Modifier.width(280.dp)) { WeekBars(bars) } }
            }
        }
        rule.onAllNodesWithTag("plan.week")[5].assertIsDisplayed()
        rule.onAllNodesWithTag("plan.week")[0].assertIsNotDisplayed()
    }

    /** The mark stands before the words, and the two of them in the middle: the words alone are off to the end of it. */
    @Test
    fun theBlocksButtonsHaveTheirMarks() {
        // The next block already waiting has no button to plan it.
        val wrappingUp = NextBlockPromptView("wrappingUp", start = null, headline = null)
        bridge.made = { it.withEveryCard().copy(prompt = wrappingUp) }
        host()
        for (tag in listOf("plan.nextBlock", "plan.replan")) {
            rule.onNodeWithTag(tag).performScrollTo()
            val button = rule.onNodeWithTag(tag).fetchSemanticsNode().boundsInRoot
            val words =
                rule
                    .onNode(
                        hasParent(hasTestTag(tag)) and SemanticsMatcher.keyIsDefined(SemanticsProperties.Text),
                        useUnmergedTree = true,
                    ).fetchSemanticsNode()
                    .boundsInRoot
            val aside = with(rule.density) { (words.center.x - button.center.x).toDp() }
            assertTrue("$tag has its words $aside from its middle", aside > 8.dp)
        }
    }

    /** With every card there is, and in the block's third week: at this size its bars scroll, and to this week. */
    @Test
    fun atTwiceTheFontNothingIsCut() {
        bridge.made = { it.withEveryCard() }
        host(fontScale = 2f, flags = listOf("-gymSauna"))
        // The weeks scroll sideways at this size, inside the page that scrolls down.
        rule.onNodeWithTag("plan.weeks").performScrollTo()
        val now = (0 until count("plan.week")).single { "Now" in rule.rowWords("plan.week", it).words.single() }
        assertEquals("The third week", 2, now)
        val card = rule.onNodeWithTag("plan.weeks").fetchSemanticsNode()
        val weeks = rule.onAllNodesWithTag("plan.week").fetchSemanticsNodes()
        assertTrue("They have scrolled to it", weeks[0].positionInRoot.x < card.positionInRoot.x)
        val start = weeks[now].positionInRoot.x
        assertTrue("It shows from its start", start >= card.positionInRoot.x)
        assertTrue("To its end", start + weeks[now].size.width <= card.positionInRoot.x + card.size.width)
        rule.assertTextsUncut("plan.weeks")
        for (tag in listOf(
            "plan.eyebrow",
            "plan.split",
            "plan.blockLine",
            "plan.nextBlockCard",
            "plan.outOfStep",
            "plan.priorities",
            "plan.thisWeek",
        )) {
            rule.assertTextsUncut(tag)
        }
        assertEquals("Each life mode has a row", 2, count("plan.lifeMode"))
        for (row in 0..1) rule.assertUncut("plan.lifeMode", row)
        tap("plan.why")
        waitFor("plan.whyCard")
        rule.assertTextsUncut("plan.whyPage")
        tap("plan.back")
        waitFor("plan.allDays")
        tap("plan.allDays")
        waitFor("plan.blockDay")
        rule.assertTextsUncut("plan.daysPage")
        tap("plan.blockDay")
        waitFor("day.heat")
        rule.assertTextsUncut("plan.dayPage")
    }

    private fun PlanScreen.withEveryCard() =
        copy(
            prompt = NextBlockPromptView("waiting", start = "2027-01-04", headline = "Your chest gets the extra sets."),
            replan =
                ReplanPromptView(
                    waiting = true,
                    fromToday = false,
                    reasons = listOf("Planned for 4 days a week; you now train 5."),
                ),
            life =
                listOf(
                    PlanLifeRow("1", "injury", "2026-12-10", end = null),
                    PlanLifeRow("2", "vacation", "2026-12-28", end = "2027-01-03"),
                ),
        )

    private companion object {
        /** Noon in Oslo. */
        val NOON = Instant.parse("2026-12-16T11:00:00Z").toEpochMilli()
    }
}
