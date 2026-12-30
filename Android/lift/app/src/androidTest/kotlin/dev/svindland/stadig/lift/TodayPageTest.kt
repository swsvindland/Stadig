package dev.svindland.stadig.lift

import android.content.res.Configuration
import android.os.LocaleList
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasProgressBarRangeInfo
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeDown
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.test.espresso.Espresso
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.shared.ActionView
import dev.svindland.stadig.lift.shared.AppStatus
import dev.svindland.stadig.lift.shared.DeclaredView
import dev.svindland.stadig.lift.shared.LifeModeRequest
import dev.svindland.stadig.lift.shared.LiftAppBridge
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.LoggedView
import dev.svindland.stadig.lift.shared.MeasurementViewModel
import dev.svindland.stadig.lift.shared.QuestView
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.lift.shared.ScoreView
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import dev.svindland.stadig.lift.shared.TodayNote
import dev.svindland.stadig.lift.shared.TodayRequest
import dev.svindland.stadig.lift.shared.TodayScreen
import dev.svindland.stadig.lift.shared.TodaySheet
import dev.svindland.stadig.lift.shared.TodaySheetsViewModel
import dev.svindland.stadig.lift.shared.TodayViewModel
import dev.svindland.stadig.lift.shared.WeekDayView
import dev.svindland.stadig.lift.today.AssessmentCard
import dev.svindland.stadig.lift.today.OnSteps
import dev.svindland.stadig.lift.today.PageHeading
import dev.svindland.stadig.lift.today.TodayPage
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.DeviceZone
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.time.Instant
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicLong
import kotlin.math.abs

/**
 * The real Swift bridge, except that Today is [screen]: what the real one only answers on some days of the week, or after weeks of
 * training. It keeps what's tapped.
 */
private class TodayIs(
    private val real: LiftAppBridge,
    private val screen: TodayScreen,
) : LiftAppBridge by real {
    val tapped = CopyOnWriteArrayList<TodayRequest>()

    override suspend fun today(
        minutes: Int?,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<TodayScreen> = BridgeResult.Ok(screen)

    override suspend fun todayAnswer(
        request: TodayRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> {
        tapped += request
        return real.status(nowMillis, zoneId)
    }
}

/** A rest day with a next planned day: the one note that names a weekday. */
private val REST_DAY =
    TodayScreen(
        today = "2026-12-12",
        week =
            listOf("2026-12-07", "2026-12-08", "2026-12-09", "2026-12-10", "2026-12-11", "2026-12-12", "2026-12-13")
                .map { WeekDayView(it, trained = false, planned = false, isToday = it == "2026-12-12") },
        banners = emptyList(),
        reentry = false,
        session = null,
        // 2026-12-17 is a Thursday.
        note = TodayNote(kind = "restDay", nextDay = "2026-12-17", text = null),
        hasBlock = true,
        live = null,
        shortOnTime = emptyList(),
        minutes = null,
        scores = emptyList(),
        assessment = null,
        actions = emptyList(),
        replan = null,
        recovery = null,
        quests = emptyList(),
        steps = null,
        stepsWaiting = null,
        stepsPending = false,
        declared = emptyList(),
        logged = emptyList(),
        weekQuestions = null,
    )

/** The same day with a row of every kind, and scores that are heading somewhere. */
private val FULL_DAY =
    REST_DAY.copy(
        reentry = true,
        scores =
            listOf(
                ScoreView("strength", "Strength", score = 57, trend = "ahead", change = null),
                ScoreView("endurance", "Endurance", score = null, trend = "notEnoughData", change = null),
                ScoreView("agility", "Agility", score = 40, trend = "regressing", change = null),
                ScoreView("discipline", "Discipline", score = 91, trend = "stalled", change = null),
            ),
        actions =
            listOf(
                // The engine's own, which end as sentences do (Analysis.swift).
                action(
                    "deloadEarly",
                    "Fatigue is up",
                    "Take this week as the deload: lighter and shorter, then a fresh block.",
                    "Three sessions ran hard.",
                ),
                action("checkIn", "Check-in tests are due", "Ten minutes of tests", "They set your mobility."),
                action("stall", "Bench press has stalled", "Eat a little more", "Two weeks at one weight."),
            ),
        quests = listOf(QuestView("hips", "Hips mobility", "Your weakest test.", minutes = 10, moved = true)),
        declared =
            listOf(
                DeclaredView("morning", "Yoga", "Morning", logged = true),
                DeclaredView("evening", "BJJ", "Evening", logged = false),
            ),
        logged = listOf(LoggedView("run", "Running", minutes = 45, intensity = 6)),
    )

private fun action(
    kind: String,
    title: String,
    action: String,
    detail: String,
) = ActionView("$kind-1", kind, title, detail, action, actionable = kind != "stall")

/** Today on a device, over the real Swift app model in memory: before a block, and after onboarding's assessment. */
class TodayPageTest {
    @get:Rule
    val rule = createComposeRule()

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var model: LiftAppModel? = null

    /** Each call is a second after the last, so a newer write is newer. */
    private val clock = AtomicLong(NOON)

    /** Whether Today asked for the session's page to open. */
    private val opened = AtomicBoolean(false)

    @After
    fun letGo() {
        model?.close()
        scope.cancel()
    }

    private fun host(
        onboard: Boolean,
        deviceLanguage: String? = null,
        screen: TodayScreen? = null,
    ) {
        val real = RealLiftAppBridge("", "", inMemory = true)
        val built =
            LiftAppModel(
                screen?.let { TodayIs(real, it) } ?: real,
                System::currentTimeMillis,
                DeviceZone.zone,
                { DeviceZone.check().join() },
                scope,
                RestAlarm.None,
                { true },
            )
        model = built
        // Onboard with the welcome's answers and the one goal "stronger", as `-skipOnboarding` does.
        if (onboard) runBlocking { built.skipOnboarding() }
        rule.setContent {
            val base = LocalConfiguration.current
            // A device in another language than the app's: the configuration says so, as the system would.
            val configuration =
                remember(base) {
                    Configuration(base).apply {
                        deviceLanguage?.let { setLocales(LocaleList(Locale.forLanguageTag(it))) }
                    }
                }
            CompositionLocalProvider(LocalConfiguration provides configuration) {
                StadigTheme(accent = Ink.lift) {
                    Page(
                        remember { TodayViewModel(built, SavedStateHandle()) },
                        remember { TodaySheetsViewModel(built, SavedStateHandle()) },
                        onOpenSession = { opened.set(true) },
                    )
                }
            }
        }
        // The first call loads the Swift libraries: a slow emulator takes a while.
        rule.waitUntil(
            timeoutMillis = 30_000,
        ) { rule.onAllNodesWithTag("today.date").fetchSemanticsNodes().isNotEmpty() }
    }

    /** The sample lifter, as `-seedSampleData` with [flags] gives it, at noon on Wednesday 16 December 2026. */
    private fun seeded(vararg flags: String): LiftAppModel {
        val built =
            LiftAppModel(
                RealLiftAppBridge("", "", inMemory = true),
                { clock.addAndGet(1_000) },
                MutableStateFlow("Europe/Oslo"),
                {},
                scope,
                RestAlarm.None,
                { true },
            )
        model = built
        val arguments = LaunchArguments.parse(listOf("-seedSampleData", *flags), debug = true)
        runBlocking { built.debugSession(checkNotNull(arguments.debugSession)) }
        return built
    }

    /** [content] on a phone [width] wide, with its text at [fontScale]; the device's own where they're null. */
    private fun show(
        width: Dp? = null,
        fontScale: Float? = null,
        content: @Composable () -> Unit,
    ) {
        rule.setContent {
            val base = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(base.density, fontScale ?: base.fontScale)) {
                StadigTheme(accent = Ink.lift) {
                    Box(if (width == null) Modifier else Modifier.requiredWidth(width)) { content() }
                }
            }
        }
        waitFor("today.scores", timeout = 30_000)
    }

    /** The main screen over the sample lifter, so that Today's rows have somewhere to go. */
    private fun hostSeeded(
        vararg flags: String,
        width: Dp? = null,
        fontScale: Float? = null,
    ): LiftAppModel {
        val built = seeded(*flags)
        show(width, fontScale) { MainScreen(built, LaunchArguments.NONE.copy(uiTesting = true)) }
        return built
    }

    /** Today's page by itself, with the sauna question asked. */
    @Composable
    private fun Page(
        today: TodayViewModel,
        sheets: TodaySheetsViewModel,
        onOpenSession: () -> Unit = {},
        launchSheet: TodaySheet? = null,
        onLaunched: () -> Unit = {},
    ) = TodayPage(
        today,
        sheets,
        remember { MeasurementViewModel(checkNotNull(model), SavedStateHandle()) },
        onOpenSession = onOpenSession,
        onOpenAssessment = {},
        onOpenProgress = {},
        onOpenBody = {},
        onReplan = {},
        onSettings = {},
        steps = OnSteps({}, {}, {}, isShut = false),
        arguments = LaunchArguments.NONE.copy(uiTesting = true),
        launchSheet = launchSheet,
        onLaunched = onLaunched,
        asksRecovery = true,
        onRecoveryAsked = {},
    )

    /** Today's page alone, for what it opens. */
    private fun hostPage(vararg flags: String): TodaySheetsViewModel {
        val built = seeded(*flags)
        val today = TodayViewModel(built, SavedStateHandle())
        val sheets = TodaySheetsViewModel(built, SavedStateHandle())
        show { Page(today, sheets) }
        return sheets
    }

    private fun LiftAppModel.today(): TodayScreen = runBlocking { (today(minutes = null) as BridgeResult.Ok).value }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(
        tag: String,
        shown: Boolean = true,
        timeout: Long = 10_000,
    ) = rule.waitUntil("$tag ${if (shown) "shows" else "goes"}", timeout) { exists(tag) == shown }

    private fun tap(tag: String) {
        rule.letADoubleTapPass()
        val node = rule.onNodeWithTag(tag)
        // What's in a menu or a small sheet has nothing to scroll in.
        if (isScrolled(node.fetchSemanticsNode())) node.performScrollTo()
        node.performClick()
    }

    private fun waitForPicked(
        tag: String,
        picked: Boolean,
    ) = rule.waitUntil("$tag is picked: $picked", 10_000) { rule.rowWords(tag).selected == picked }

    @Test
    fun theSeededTodayShowsItsCards() {
        val built = hostSeeded()
        val scores = built.today().scores.map { "today.score" + it.stat.replaceFirstChar(Char::uppercase) }
        assertEquals("The card's scores", 4, scores.size)
        val inTheCard = hasAnyAncestor(hasTestTag("today.scores"))
        for (score in scores) rule.onNode(hasTestTag(score) and inTheCard, useUnmergedTree = true).assertExists()
        val assessment = rule.rowWords("today.assessment")
        assertEquals(listOf("Assessment", assessment.words.last()), assessment.words)
        val week = assessment.words.last()
        assertTrue("It says $week", week.startsWith("Week ") && week.endsWith(" · what we've learned"))
        rule.onNodeWithTag("today.week").assertExists()
    }

    @Test
    fun anEffortTapFillsTheChipAndASecondEmptiesIt() {
        hostSeeded()
        val chip = "week.effort.0.hard"
        assertEquals(false, rule.rowWords(chip).selected)
        tap(chip)
        waitForPicked(chip, picked = true)
        tap(chip)
        waitForPicked(chip, picked = false)
    }

    /** A chip says its question with it, once, and whether it's the answer. */
    @Test
    fun anAnswerSaysWhatItAnswers() {
        hostSeeded("-forgotClass")
        val effort = rule.rowWords("week.effort.0.hard")
        assertEquals(Role.RadioButton, effort.role)
        assertTrue("It says ${effort.words}", Regex("How hard was \\w+day's .+: Hard").matches(effort.words.single()))
        val went = rule.rowWords("week.class.0.went").words.single()
        assertTrue("It says $went", Regex("Did you go to \\w+day's .+: Went").matches(went))
        assertEquals(listOf("Done. Stops asking about this week."), rule.rowWords("week.done").words)
    }

    @Test
    fun wentLogsTheClassAndItGoes() {
        hostSeeded("-forgotClass")
        tap("week.class.0.went")
        waitFor("week.class.0.went", shown = false)
        rule.onNodeWithTag("today.week").assertExists()
        assertFalse(exists("root.problem"))
    }

    /** What's under a row that goes comes up under the finger. The second tap of a double tap isn't for that. */
    @Test
    fun aSecondTapIsntForWhatCameUpUnderIt() {
        hostSeeded("-forgotClass")
        tap("week.class.0.didnt")
        waitFor("week.class.0.didnt", shown = false)
        rule.onNodeWithTag("week.done").performClick()
        rule.waitForIdle()
        rule.onNodeWithTag("week.done").assertExists()
        tap("week.done")
        waitFor("today.week", shown = false)
    }

    /**
     * Only a tap can be the second half of a double tap: a swipe made as soon as the class has gone is the page's. The week is the last
     * there is, so the page goes back up.
     */
    @Test
    fun aSwipeRightAfterWentScrolls() {
        hostSeeded("-forgotClass")
        waitFor("week.class.0.went")
        rule.onNodeWithTag("week.class.0.went").performScrollTo()
        rule.letADoubleTapPass()

        fun scroll() =
            rule.onNodeWithTag("today.screen").fetchSemanticsNode().config[SemanticsProperties.VerticalScrollAxisRange]
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("week.class.0.went").performClick()
        rule.waitUntil("The class goes", timeoutMillis = 15_000) {
            rule.mainClock.advanceTimeByFrame()
            !exists("week.class.0.went")
        }
        val before = scroll().value()
        assertTrue("There's more of the page above", before > 200)
        rule.onNodeWithTag("today.screen").performTouchInput { swipeDown(startY = height * 0.3f, endY = height * 0.8f) }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertTrue("It's at ${scroll().value()}, and was at $before", scroll().value() < before - 100)
        rule.onNodeWithTag("today.week").assertExists()
    }

    /** Its mark turns until what was asked for is in. */
    @Test
    fun aPullTurnsUntilItsIn() {
        val built = seeded()
        val pulls = AtomicInteger()
        val isIn = CompletableDeferred<Unit>()
        show {
            MainScreen(
                built,
                LaunchArguments.NONE.copy(uiTesting = true),
                onPull = {
                    pulls.incrementAndGet()
                    isIn.await()
                },
            )
        }

        fun marks() =
            rule.onAllNodes(hasProgressBarRangeInfo(ProgressBarRangeInfo.Indeterminate)).fetchSemanticsNodes().size
        assertEquals(0, marks())
        rule.onNodeWithTag("today.screen").performTouchInput { swipeDown(startY = height * 0.2f, endY = height * 0.9f) }
        rule.waitUntil("The pull asks", timeoutMillis = 5_000) { pulls.get() == 1 }
        rule.waitUntil("Its mark turns", timeoutMillis = 5_000) { marks() == 1 }
        isIn.complete(Unit)
        rule.waitUntil("It has gone", timeoutMillis = 5_000) { marks() == 0 }
        assertEquals(1, pulls.get())
    }

    @Test
    fun doneTakesTheWeekAway() {
        hostSeeded()
        tap("week.done")
        waitFor("today.week", shown = false)
    }

    @Test
    fun theSaunaQuestionPopsUpAndAnAnswerEndsIt() {
        hostSeeded("-askRecovery")
        waitFor("today.recoveryPrompt")
        rule.onNodeWithTag("today.recoveryQuestion").assertExists()
        tap("today.recoveryPromptSauna")
        waitFor("today.recoveryPrompt", shown = false)
        waitFor("today.recoveryQuestion", shown = false)
    }

    /** Back on the way down only takes the motion over: the answer was given. */
    @Test
    fun backAsTheSaunaQuestionGoesDownKeepsTheAnswer() {
        hostSeeded("-askRecovery")
        waitFor("today.recoveryPrompt")
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("today.recoveryPromptSauna").performClick()
        rule.mainClock.advanceTimeBy(64)
        assertTrue("It's still on its way down", exists("today.recoveryPrompt"))
        Espresso.pressBack()
        rule.mainClock.autoAdvance = true
        waitFor("today.recoveryPrompt", shown = false)
        waitFor("today.recoveryQuestion", shown = false)
    }

    /** One sheet at a time: a launch that opens one, or Log tapped before the question is there, comes first. */
    @Test
    fun theSaunaQuestionWaitsForAnotherSheet() {
        val built = seeded("-askRecovery")
        val sheets = TodaySheetsViewModel(built, SavedStateHandle())
        rule.runOnUiThread { sheets.open(TodaySheet.CheckIn) }
        val today = TodayViewModel(built, SavedStateHandle())
        show { Page(today, sheets) }
        rule.waitForIdle()
        assertTrue("There's a question to ask", exists("today.recoveryQuestion"))
        assertFalse("Asked over another sheet", exists("today.recoveryPrompt"))
        rule.runOnUiThread { sheets.close() }
        waitFor("today.recoveryPrompt")
    }

    /** Put away, it's a row for the rest of the visit, a rotation included. The next visit asks again (P138). */
    @Test
    fun theSaunaQuestionPopsUpOnceAVisit() {
        val built = seeded("-askRecovery")
        val restorer = StateRestorationTester(rule)
        restorer.setContent {
            StadigTheme(accent = Ink.lift) { MainScreen(built, LaunchArguments.NONE.copy(uiTesting = true)) }
        }
        waitFor("today.recoveryPrompt", timeout = 30_000)
        Espresso.pressBack()
        waitFor("today.recoveryPrompt", shown = false)
        restorer.emulateSavedInstanceStateRestore()
        waitFor("today.recoveryQuestion")
        rule.waitForIdle()
        assertFalse("Asked again on the same visit", exists("today.recoveryPrompt"))

        tap("today.assessment")
        waitFor("today.recoveryQuestion", shown = false)
        assertFalse("Asked over another page", exists("today.recoveryPrompt"))
        tap("today.assessmentBack")
        waitFor("today.recoveryPrompt")
    }

    @Test
    fun theRowAsksAboutTheSaunaToo() {
        hostSeeded("-askRecovery")
        waitFor("today.recoveryPrompt")
        Espresso.pressBack()
        waitFor("today.recoveryPrompt", shown = false)
        for (room in listOf("Sauna", "SteamRoom")) rule.onNodeWithTag("today.recovery$room").assertExists()
        tap("today.recoveryNeither")
        waitFor("today.recoveryQuestion", shown = false)
    }

    /** A thumb comes in from the side of the phone, and the card's edge is part of its row. */
    @Test
    fun aRowTakesATapAtTheCardsEdge() {
        hostSeeded()
        rule.onNodeWithTag("today.assessment").performScrollTo()
        rule.letADoubleTapPass()
        val row = rule.onNodeWithTag("today.assessment").fetchSemanticsNode().boundsInRoot
        val card = rule.onNodeWithTag("today.next").fetchSemanticsNode().boundsInRoot
        rule.onNodeWithTag("today.next").performTouchInput { click(Offset(3f, row.center.y - card.top)) }
        waitFor("today.assessmentPage")
    }

    /** iOS's `PageTitle`: 32 points, and no more than half again however large the text. Android itself has large text grow less than small. */
    @Test
    fun aTitleIsIOSsSizeAndGrowsNoMoreThanHalfAgain() {
        val scale = mutableStateOf(1f)
        rule.setContent {
            // A phone makes the page anew for another text size.
            key(scale.value) {
                CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, scale.value)) {
                    StadigTheme(accent = Ink.lift) { PageHeading(null, "Settings") }
                }
            }
        }
        for ((asked, least, most) in listOf(Triple(1f, 32f, 32f), Triple(2f, 36f, 48f))) {
            rule.runOnIdle { scale.value = asked }
            rule.waitForIdle()
            val input = rule.layoutOf("Settings").layoutInput
            val size =
                with(input.density) {
                    input.style.fontSize
                        .toDp()
                        .value
                }
            assertTrue("$size at $asked", size in least - 0.1f..most + 0.1f)
        }
    }

    @Test
    fun theAssessmentRowOpensItsPage() {
        hostSeeded()
        tap("today.assessment")
        waitFor("today.assessmentPage")
        waitFor("today.assessmentNote")
        val words = rule.drawn("today.assessmentPage")
        assertTrue("It says $words", words.contains("What we've learned", ignoreCase = true) && words.contains("weeks"))
        tap("today.assessmentBack")
        waitFor("today.assessmentPage", shown = false)
        rule.onNodeWithTag("today.screen").assertExists()
    }

    @Test
    fun aCrunchInForceIsABanner() {
        val sheets = hostPage()
        val built = checkNotNull(model)
        val until =
            runBlocking {
                val show =
                    LifeModeRequest(
                        "show",
                        periodID = null,
                        choice = "crunch",
                        draft = null,
                        moved = null,
                        change = null,
                        query = null,
                    )
                val screen = (built.lifeMode(show) as BridgeResult.Ok).value
                val save = show.copy(action = "save", choice = null, draft = screen.draft)
                assertTrue("It's saved", built.lifeMode(save) is BridgeResult.Ok)
                LocalDate.parse(screen.until)
            }
        waitFor("today.lifeMode")
        val banner = rule.rowWords("today.lifeMode")
        val day = DateTimeFormatter.ofPattern("EEE d", Locale.US).format(until)
        assertEquals("Crunch mode until $day", banner.words.first())
        assertEquals("Its title and what it does", 2, banner.words.size)
        assertEquals(Role.Button, banner.role)
        tap("today.lifeMode")
        rule.waitForIdle()
        val open = sheets.sheet.value
        assertTrue("It opened $open", open is TodaySheet.LifeMode && open.periodID != null && open.choice == null)
    }

    @Test
    fun theAddMenuOffersSix() {
        val sheets = hostPage()
        val offered =
            mapOf(
                "today.logActivity" to TodaySheet.LogActivity(declaredID = null, week = null),
                "today.checkIn" to TodaySheet.CheckIn,
                "today.addVacation" to TodaySheet.LifeMode(periodID = null, choice = "vacation"),
                "today.addCrunch" to TodaySheet.LifeMode(periodID = null, choice = "crunch"),
                "today.addInjury" to TodaySheet.LifeMode(periodID = null, choice = "injury"),
                "today.addIllness" to TodaySheet.LifeMode(periodID = null, choice = "illness"),
            )
        assertEquals(listOf("Add"), rule.rowWords("today.add").words)
        for ((tag, sheet) in offered) {
            tap("today.add")
            waitFor(tag)
            for (other in offered.keys) rule.onNodeWithTag(other).assertExists()
            tap(tag)
            waitFor(tag, shown = false)
            assertEquals(sheet, sheets.sheet.value)
            rule.runOnUiThread { sheets.close() }
        }
    }

    /** On the last day of the week that's asked about: the sheet is told which. */
    @Test
    fun logSomethingElseIsForTheWeekThatsAskedAbout() {
        val sheets = hostPage()
        tap("week.logOther")
        rule.waitForIdle()
        val open = sheets.sheet.value
        assertTrue("It opened $open", open is TodaySheet.LogActivity && open.week != null && open.declaredID == null)
    }

    /** It's one button, and says each score with how far it has moved. */
    @Test
    fun theScoresCardOpensProgress() {
        val built = hostSeeded()
        val card = rule.rowWords("today.scores")
        assertEquals(Role.Button to true, card.role to card.pressed)
        val said = card.words.single()
        assertTrue(said, said.startsWith("Your scores. Strength: ") && said.endsWith(". All progress"))
        for (score in built.today().scores) {
            val change = checkNotNull(score.change) { "${score.label} has moved" }
            val points = if (change.points == 0) "steady" else "${abs(change.points)}"
            assertTrue("$said, and $score", Regex("${score.label}: ${score.score}, [^.]*$points").containsMatchIn(said))
        }
        tap("today.scores")
        waitFor("progress.strength")
    }

    @Test
    fun atTwiceTheFontNothingIsCut() {
        hostSeeded("-forgotClass", fontScale = 2f)
        for (tag in listOf("today.header", "today.hero", "today.scores", "today.next", "today.week")) {
            rule.assertTextsUncut(tag)
        }
        tap("today.assessment")
        waitFor("today.assessmentNote")
        rule.assertTextsUncut("today.assessmentPage")
    }

    @Test
    fun wentAndDidntStayOnOneLine() = assertOneLine(fontScale = 1f)

    @Test
    fun wentAndDidntStayOnOneLineAtTwiceTheFont() = assertOneLine(fontScale = 2f)

    private fun assertOneLine(fontScale: Float) {
        hostSeeded("-forgotClass", width = 320.dp, fontScale = fontScale)
        val (went, didnt) = listOf("went", "didnt").map { rule.onNodeWithTag("week.class.0.$it").fetchSemanticsNode() }
        assertEquals(went.positionInRoot.y, didnt.positionInRoot.y)
        assertTrue("Didn't comes after Went", didnt.positionInRoot.x >= went.positionInRoot.x + went.size.width)
        rule.assertTextsUncut("today.week")
    }

    /** One line of what's in the session, with fewer lifts named where they'd wrap (P155); two only where even the shortest does. */
    @Test
    fun theHeroNamesTheLiftsThatFitOnOneLine() {
        val width = mutableStateOf(320.dp)
        val built = seeded()
        val today = TodayViewModel(built, SavedStateHandle())
        val sheets = TodaySheetsViewModel(built, SavedStateHandle())
        show {
            Box(Modifier.requiredWidth(width.value)) {
                Page(today, sheets)
            }
        }
        val session = checkNotNull(built.today().session)

        fun line(): TextLayoutResult {
            rule.waitForIdle()
            val results = mutableListOf<TextLayoutResult>()
            val contents = rule.onNodeWithTag("today.heroContents").fetchSemanticsNode()
            assertEquals(true, contents.config[SemanticsActions.GetTextLayoutResult].action?.invoke(results))
            return results.single()
        }

        fun named(line: TextLayoutResult): Int {
            val words = line.layoutInput.text
            return session.liftNames.count { words.contains(it, ignoreCase = true) }
        }
        val narrow = line()
        assertEquals("Named in '${narrow.layoutInput.text.text}'", 1, named(narrow))
        assertFalse("It's all there", isCut(narrow))
        width.value = 420.dp
        val phone = line()
        assertEquals("Lines of '${phone.layoutInput.text.text}'", 1, phone.lineCount)
        assertTrue("It names ${named(phone)}", named(phone) in 1 until session.liftNames.size)
        width.value = 560.dp
        val wide = line()
        assertEquals("Lines of '${wide.layoutInput.text.text}'", 1, wide.lineCount)
        assertEquals("It names", session.liftNames.size, named(wide))
    }

    /** Today with [screen] for its answer, whatever is tapped, and what was tapped. */
    private fun hostFixed(
        screen: TodayScreen,
        fontScale: Float? = null,
    ): Pair<TodaySheetsViewModel, List<TodayRequest>> {
        val bridge = TodayIs(RealLiftAppBridge("", "", inMemory = true), screen)
        val built =
            LiftAppModel(
                bridge,
                { clock.addAndGet(1_000) },
                MutableStateFlow("Europe/Oslo"),
                {},
                scope,
                RestAlarm.None,
                { true },
            )
        model = built
        runBlocking { built.skipOnboarding() }
        val today = TodayViewModel(built, SavedStateHandle())
        val sheets = TodaySheetsViewModel(built, SavedStateHandle())
        show(fontScale = fontScale) { Page(today, sheets) }
        return sheets to bridge.tapped
    }

    /** Each step says what, what to do and why, once; the two Today does itself are buttons, and the third isn't one. */
    @Test
    fun theNextStepsTodayDoesItselfAreButtons() {
        val (sheets, tapped) = hostFixed(FULL_DAY)
        assertEquals(
            RowWords(
                listOf(
                    "Fatigue is up. Do this next · Take this week as the deload: lighter and shorter, then a fresh " +
                        "block. Three sessions ran hard.",
                ),
            ),
            rule.rowWords("today.actionDeloadEarly"),
        )
        val stall = rule.rowWords("today.actionStall")
        val said = "Bench press has stalled. Do this next · Eat a little more. Two weeks at one weight."
        assertEquals(listOf(said), stall.words)
        assertTrue("It isn't a control", !stall.pressed && stall.role == null)
        tap("today.actionDeloadEarly")
        rule.waitUntil(timeoutMillis = 10_000) { tapped.isNotEmpty() }
        assertEquals(listOf("deloadNow" to "deloadEarly-1"), tapped.map { it.action to it.actionID })
        tap("today.actionCheckIn")
        rule.waitForIdle()
        assertEquals(TodaySheet.CheckIn, sheets.sheet.value)
    }

    @Test
    fun theOtherRowsAreReadOnce() {
        val (sheets, _) = hostFixed(FULL_DAY)
        val quest = rule.rowWords("today.quest")
        val moved = "Moved out of today's session · Your weakest test."
        assertEquals(listOf("Hips mobility", moved, "10 min"), quest.words)
        assertEquals("Yoga morning Logged", rule.drawn("today.declared", index = 0))
        val asked = "BJJ evening Log it after class: rounds, effort, how long you lasted. Log"
        assertEquals(asked, rule.drawn("today.declared", index = 1))
        val logged = rule.rowWords("today.logged")
        assertEquals(listOf("Running", "45 min · effort 6") to "Done", logged.words to logged.state)
        // The class that's logged has no Log any more.
        rule.onAllNodesWithTag("today.logDeclared").assertCountEquals(1)
        tap("today.logDeclared")
        rule.waitForIdle()
        assertEquals(TodaySheet.LogActivity(declaredID = "evening", week = null), sheets.sheet.value)
    }

    /** With nothing to measure from: the score by its name, and in a word where it's heading. Nothing to go on is said too. */
    @Test
    fun theScoresSayWhereTheyreHeading() {
        hostFixed(FULL_DAY)
        assertEquals("Strength rising 57", rule.drawn("today.scoreStrength"))
        assertEquals("Agility slipping 40", rule.drawn("today.scoreAgility"))
        assertEquals("Discipline steady 91", rule.drawn("today.scoreDiscipline"))
        assertEquals("Endurance –", rule.drawn("today.scoreEndurance"))
        val said = "Your scores. Strength: 57. Endurance: Not measured yet. Agility: 40. Discipline: 91. All progress"
        assertEquals(said, rule.rowWords("today.scores").words.single())
    }

    @Test
    fun atTwiceTheFontNoRowIsCut() {
        hostFixed(FULL_DAY, fontScale = 2f)
        for (tag in listOf("today.reentry", "today.scores", "today.next")) rule.assertTextsUncut(tag)
    }

    /** No card where there's nothing in it. */
    @Test
    fun aDayWithNothingElseHasNoOtherCards() {
        host(onboard = true, screen = REST_DAY)
        for (tag in listOf("today.scores", "today.next", "today.week", "today.lifeMode", "today.reentry")) {
            rule.onAllNodesWithTag(tag).assertCountEquals(0)
        }
    }

    /** A launch's `-sheet` opens it, once. */
    @Test
    fun aLaunchOpensItsSheet() {
        val built = seeded()
        val sheets = TodaySheetsViewModel(built, SavedStateHandle())
        val launch = mutableStateOf<TodaySheet?>(TodaySheet.CheckIn)
        show {
            Page(
                viewModel { TodayViewModel(built, SavedStateHandle()) },
                sheets,
                launchSheet = launch.value,
                onLaunched = { launch.value = null },
            )
        }
        assertEquals(TodaySheet.CheckIn, sheets.sheet.value)
        assertNull(launch.value)
    }

    @Test
    fun underNorwegianTodaySaysItsDaysInEnglish() {
        host(onboard = true, deviceLanguage = "nb-NO", screen = REST_DAY)
        val norwegian =
            Regex(
                "mandag|tirsdag|onsdag|torsdag|fredag|lørdag|søndag|januar|februar|mars|mai|juni|juli|desember",
                RegexOption.IGNORE_CASE,
            )
        val english = Regex("Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday", RegexOption.IGNORE_CASE)

        fun words(tag: String) =
            rule
                .onNodeWithTag(tag)
                .fetchSemanticsNode()
                .config
                .getOrNull(SemanticsProperties.Text)
                ?.joinToString { it.text }
                .orEmpty()
        val date = words("today.date")
        assertTrue("The date line says $date", english.containsMatchIn(date) && !norwegian.containsMatchIn(date))
        // The note names its next day, and says it in English.
        rule.waitUntil(timeoutMillis = 10_000) {
            rule.onAllNodesWithTag("today.heroNotes").fetchSemanticsNodes().isNotEmpty()
        }
        val note = words("today.heroNotes")
        assertTrue("The note says $note", note.contains("Thursday") && !norwegian.containsMatchIn(note))
    }

    @Test
    fun afterOnboardingTodayIsTheAssessment() {
        host(onboard = true)
        rule.onNodeWithTag("today.screen").assertExists()
        rule.waitUntil(timeoutMillis = 10_000) {
            rule.onAllNodesWithTag("today.heroEyebrow").fetchSemanticsNodes().isNotEmpty()
        }
        rule.onNodeWithTag("today.heroEyebrow").assertTextContains("Assessment", substring = true, ignoreCase = true)
        rule.onNodeWithTag("today.heroTitle").assertExists()
        rule.onNodeWithTag("today.heroContents").assertExists()
        rule.onNodeWithTag("today.weekStrip").assertExists()
        rule.onNodeWithTag("today.startSession").assertExists()
        // No block-less card with a block.
        rule.onAllNodesWithTag("today.noBlock").assertCountEquals(0)
    }

    /** Between the next steps and the sauna question, and it opens the sheet that rebuilds the plan. */
    @Test
    fun outOfStepOpensReplan() {
        val built = hostSeeded("-outOfStep", "-askRecovery")
        val replan = checkNotNull(built.today().replan)
        val row = rule.rowWords("today.replan")
        assertEquals(listOf("Your plan is out of step", replan.reason), row.words)
        assertEquals(Role.Button to true, row.role to row.pressed)
        // It's asked over the page once, and stays there as a row.
        waitFor("today.recoveryPrompt")
        Espresso.pressBack()
        waitFor("today.recoveryPrompt", shown = false)

        fun top(tag: String) =
            rule
                .onNodeWithTag(tag)
                .fetchSemanticsNode()
                .positionInRoot.y
        assertTrue("The question is under it", top("today.replan") < top("today.recoveryQuestion"))
        tap("today.replan")
        waitFor("nextBlock.start")
        assertEquals("Use this plan", rule.drawn("nextBlock.start"))
        tap("nextBlock.start")
        waitFor("nextBlock.sheet", shown = false)
        waitFor("today.replan", shown = false)
    }

    @Test
    fun noBlockPointsToPlan() {
        host(onboard = false)
        assertEquals("No block yet Plan your next block from the Plan tab.", rule.drawn("today.noBlock"))
    }

    /** Plan has the way on once there's enough to plan from. */
    @Test
    fun theAssessmentSaysWhenPlanIsReady() {
        val assessment = checkNotNull(seeded().today().assessment)
        val shown = mutableStateOf(assessment.copy(complete = false, canFinishEarly = false))
        rule.setContent { StadigTheme(accent = Ink.lift) { AssessmentCard(shown.value) } }
        assertFalse(exists("today.assessmentPlan"))
        shown.value = assessment.copy(complete = false, canFinishEarly = true)
        rule.waitForIdle()
        assertEquals("You can finish early from the Plan tab.", rule.drawn("today.assessmentPlan"))
        shown.value = assessment.copy(complete = true, canFinishEarly = true)
        rule.waitForIdle()
        assertEquals("Your first real block is ready to plan on the Plan tab.", rule.drawn("today.assessmentPlan"))
    }

    @Test
    fun withoutABlockTheCardSaysSo() {
        host(onboard = false)
        rule.onNodeWithTag("today.noBlock").assertExists()
        rule.onAllNodesWithTag("today.hero").assertCountEquals(0)
    }

    private fun heroMinutes(): Int {
        val text =
            rule
                .onNodeWithTag("today.heroMinutes")
                .fetchSemanticsNode()
                .config
                .getOrNull(SemanticsProperties.Text)
                ?.joinToString { it.text }
                .orEmpty()
        return Regex("""\d+""").find(text)?.value?.toInt() ?: error("No minutes in '$text'")
    }

    @Test
    fun startOpensTheSession() {
        host(onboard = true)
        rule.waitUntil(timeoutMillis = 10_000) {
            rule.onAllNodesWithTag("today.startSession").fetchSemanticsNodes().isNotEmpty()
        }
        rule.onNodeWithTag("today.startSession").performClick()
        // Swift started the session, and Today then asked for its page; a second tap on a page that is on its way adds nothing.
        rule.waitUntil(timeoutMillis = 10_000) { opened.get() }
        // Today now says it is running: Resume in Start's place.
        rule.waitUntil(timeoutMillis = 10_000) {
            rule.onAllNodesWithTag("today.resumeSession").fetchSemanticsNodes().isNotEmpty()
        }
        rule.onAllNodesWithTag("today.startSession").assertCountEquals(0)
    }

    @Test
    fun shortOnTimeChangesThePlan() {
        host(onboard = true)
        rule.waitUntil(timeoutMillis = 10_000) {
            rule.onAllNodesWithTag("today.minutes30").fetchSemanticsNodes().isNotEmpty()
        }
        rule.onNodeWithTag("today.minutes30").performClick()
        // Swift planned the session for the length picked: its estimate is that or less.
        rule.waitUntil(timeoutMillis = 10_000) { heroMinutes() <= 30 }
        // The chip says it is picked, and picking it again goes back to the block's own length.
        val picked =
            rule
                .onNodeWithTag(
                    "today.minutes30",
                ).fetchSemanticsNode()
                .config
                .getOrNull(SemanticsProperties.Selected)
        assertTrue("The picked length is marked, not $picked", picked == true)
        rule.onNodeWithTag("today.minutes30").performClick()
        rule.waitUntil(timeoutMillis = 10_000) { heroMinutes() > 30 }
    }

    @Test
    fun aSessionRunningShowsResume() {
        host(onboard = true)
        runBlocking { checkNotNull(model).session(SessionRequest.of(SessionActions.START)) }
        rule.waitUntil(timeoutMillis = 10_000) {
            rule.onAllNodesWithTag("today.resumeSession").fetchSemanticsNodes().isNotEmpty()
        }
        rule.onAllNodesWithTag("today.startSession").assertCountEquals(0)
        rule.onAllNodesWithTag("today.minutes30").assertCountEquals(0)
        rule.onNodeWithTag("today.heroEyebrow").assertTextContains("In progress", ignoreCase = true)
        rule.onNodeWithTag("today.resumeSession").performClick()
        rule.waitUntil(timeoutMillis = 10_000) { opened.get() }
    }

    private companion object {
        /** Noon in Oslo on Wednesday 16 December 2026. */
        val NOON = Instant.parse("2026-12-16T11:00:00Z").toEpochMilli()
    }
}
