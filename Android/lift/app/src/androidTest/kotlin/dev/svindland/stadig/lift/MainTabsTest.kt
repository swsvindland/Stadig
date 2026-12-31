package dev.svindland.stadig.lift

import android.os.SystemClock
import android.view.KeyEvent
import android.view.ViewConfiguration
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.KeyInjectionScope
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.isEnabled
import androidx.compose.ui.test.isFocused
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation3.runtime.NavEntry
import androidx.navigation3.runtime.NavKey
import androidx.navigation3.runtime.entryProvider
import androidx.navigation3.ui.NavDisplay
import androidx.test.espresso.Espresso
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalWindow
import dev.svindland.stadig.design.StackPage
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.Window
import dev.svindland.stadig.design.windowShape
import dev.svindland.stadig.lift.exercise.ExerciseKey
import dev.svindland.stadig.lift.shared.FinishRequest
import dev.svindland.stadig.lift.shared.FinishResult
import dev.svindland.stadig.lift.shared.GymEditRequest
import dev.svindland.stadig.lift.shared.LiftAppBridge
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.LiftLink
import dev.svindland.stadig.lift.shared.LiftLinks
import dev.svindland.stadig.lift.shared.LiveBarScreen
import dev.svindland.stadig.lift.shared.LiveSessionScreen
import dev.svindland.stadig.lift.shared.PlanScreen
import dev.svindland.stadig.lift.shared.ProfileEditRequest
import dev.svindland.stadig.lift.shared.ProfileTyping
import dev.svindland.stadig.lift.shared.ProgressScreen
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import dev.svindland.stadig.lift.shared.SummaryScreen
import dev.svindland.stadig.lift.shared.TodayScreen
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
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
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.time.Instant
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/** The real Swift bridge, counting what the tabs ask it for, and keeping a session's start or its end waiting while a test says so. */
private class Watched(
    private val real: LiftAppBridge,
) : LiftAppBridge by real {
    val todays = AtomicInteger()
    val plans = AtomicInteger()

    /** How many times the bar has been answered. */
    val bars = AtomicInteger()

    /** Whether the bar can't be read. */
    val barFails = AtomicBoolean()

    /** The bar's answers wait for this. */
    @Volatile
    var barHeld: CompletableDeferred<Unit>? = null

    /** What Today and the session have been asked and haven't answered. */
    val out = AtomicInteger()

    @Volatile
    var startHeld: CompletableDeferred<Unit>? = null

    @Volatile
    var endHeld: CompletableDeferred<Unit>? = null

    /** What's on Progress waits for this. */
    @Volatile
    var progressHeld: CompletableDeferred<Unit>? = null

    /** Whether something moved in the session whose summary is read: nothing did in the sample lifter's. */
    val somethingMoved = AtomicBoolean()

    override suspend fun today(
        minutes: Int?,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<TodayScreen> {
        todays.incrementAndGet()
        return waitedFor { real.today(minutes, nowMillis, zoneId) }
    }

    override suspend fun liveBar(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<LiveBarScreen> {
        barHeld?.await()
        val answer = if (barFails.get()) BridgeResult.Failed(BridgeProblem.Storage) else real.liveBar(nowMillis, zoneId)
        return answer.also { bars.incrementAndGet() }
    }

    override suspend fun plan(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<PlanScreen> {
        plans.incrementAndGet()
        return real.plan(nowMillis, zoneId)
    }

    override suspend fun progress(
        range: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ProgressScreen> {
        progressHeld?.await()
        return real.progress(range, nowMillis, zoneId)
    }

    override suspend fun summary(
        sessionId: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<SummaryScreen> {
        val answer = real.summary(sessionId, nowMillis, zoneId)
        if (answer !is BridgeResult.Ok || !somethingMoved.get()) return answer
        return BridgeResult.Ok(answer.value.withWhatMoved())
    }

    override suspend fun session(
        request: SessionRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<LiveSessionScreen> {
        if (request.action == SessionActions.START) startHeld?.await()
        if (request.action == SessionActions.DISCARD) endHeld?.await()
        return waitedFor { real.session(request, nowMillis, zoneId) }
    }

    private suspend fun <Answer> waitedFor(ask: suspend () -> Answer): Answer {
        out.incrementAndGet()
        return ask().also { out.decrementAndGet() }
    }

    override suspend fun finishSession(
        request: FinishRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<FinishResult> {
        endHeld?.await()
        return real.finishSession(request, nowMillis, zoneId)
    }
}

/** As short as somebody presses it who presses it twice. */
private fun KeyInjectionScope.enter() = pressKey(Key.Enter, pressDurationMillis = 30)

/** What a page keeps while it's open. */
private class Kept : ViewModel() {
    var cleared = false

    override fun onCleared() {
        cleared = true
    }
}

/** The tabs and the stacks behind them, and the running session's bar over them, over the real Swift app model in memory. */
class MainTabsTest {
    @get:Rule(order = 0)
    val rule = createComposeRule()

    @get:Rule(order = 1)
    val keys = KeyboardRule()

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val bridge = Watched(RealLiftAppBridge("", "", inMemory = true))

    /** Noon on Wednesday 16 December 2026 in Oslo as the test starts, and running on from there: a rest is counted down. */
    private val started = SystemClock.elapsedRealtime()
    private val clock = { NOON + SystemClock.elapsedRealtime() - started }
    private val model =
        LiftAppModel(
            bridge,
            clock,
            MutableStateFlow("Europe/Oslo"),
            {},
            scope,
            RestAlarm.None,
            { true },
        )
    private val restoring = StateRestorationTester(rule)

    /** The window the app is told of, in dp, drawn as small as this phone's has it; null for the phone's own. */
    private var window by mutableStateOf<Pair<Int, Int>?>(null)

    @After
    fun letGo() {
        model.close()
        scope.cancel()
    }

    /** The main screen of someone set up, with a session at [sessionAt] (or none), at [fontScale], as the debug [flags] open it. */
    private fun host(
        sessionAt: String? = null,
        fontScale: Float = 1f,
        flags: List<String> = emptyList(),
        initial: List<NavKey> = listOf(TodayKey),
        first: String = "tab.plan",
        links: LiftLinks? = null,
        seeded: Boolean = false,
    ) {
        runBlocking {
            if (seeded) {
                val sample = LaunchArguments.parse(listOf("-seedSampleData"), debug = true)
                model.debugSession(checkNotNull(sample.debugSession))
            } else {
                model.skipOnboarding()
            }
            if (sessionAt != null) {
                val arguments = LaunchArguments.parse(listOf("-startSession", "-sessionAt", sessionAt), debug = true)
                model.debugSession(checkNotNull(arguments.debugSession))
            }
        }
        val arguments = LaunchArguments.parse(flags, debug = true).copy(uiTesting = true)
        restoring.setContent {
            val base = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(base.density, fontScale)) {
                InTheWindow {
                    StadigTheme(accent = Ink.lift) {
                        MainScreen(
                            model,
                            arguments,
                            initial = initial,
                            sessionSheet = arguments.sessionSheet,
                            clock = clock,
                            links = links,
                        )
                    }
                }
            }
        }
        waitFor(first)
        rule.letADoubleTapPass()
    }

    @Composable
    private fun InTheWindow(content: @Composable () -> Unit) {
        val own = LocalWindow.current
        val base = LocalDensity.current
        val (across, down) = window?.let { (across, down) -> across.dp to down.dp } ?: (own.width to own.height)
        val small = minOf(1f, own.width / across, own.height / down)
        CompositionLocalProvider(
            LocalWindow provides Window(across, down, windowShape(across, down), fold = null),
            LocalDensity provides Density(base.density * small, base.fontScale),
        ) { Box(Modifier.size(across, down)) { content() } }
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    // The first call loads the Swift libraries: a slow emulator takes a while.
    private fun waitFor(tag: String) = rule.waitUntil("$tag is there", 30_000) { exists(tag) }

    private fun waitForNo(tag: String) = rule.waitUntil("$tag is gone", 10_000) { !exists(tag) }

    /** A tap that's meant, not the second of two. */
    private fun tap(tag: String) {
        rule.letADoubleTapPass()
        rule.onNodeWithTag(tag).performClick()
        rule.waitForIdle()
    }

    private fun scrolled(tag: String): Float =
        checkNotNull(
            rule
                .onNodeWithTag(tag)
                .fetchSemanticsNode()
                .config
                .getOrNull(SemanticsProperties.VerticalScrollAxisRange),
        ).value()

    /** Its scroll, and what Swift last said of it: nothing has moved, so it isn't asked again. */
    @Test
    fun switchingTabsKeepsEachPlace() {
        host(fontScale = 2f)
        waitFor("today.hero")
        rule.onNodeWithTag("today.startSession").performScrollTo()
        val place = scrolled("today.screen")
        assertTrue("Today is long enough to scroll", place > 0)
        val asked = bridge.todays.get()
        tap("tab.plan")
        waitFor("plan.eyebrow")
        assertEquals("Plan is read once", 1, bridge.plans.get())
        tap("tab.today")
        waitFor("today.screen")
        assertEquals("Today is where it was", place, scrolled("today.screen"))
        assertEquals("Today isn't asked again", asked, bridge.todays.get())
        tap("tab.plan")
        waitFor("plan.eyebrow")
        assertEquals("Nor is Plan", 1, bridge.plans.get())
    }

    /** Neither tab is a page over the other, so neither fades into it, whichever of its pages it was left on. */
    @Test
    fun theTabsChangePlacesAtOnce() {
        host()
        waitFor("today.startSession")
        assertAtOnce("tab.plan" to "plan.screen", "tab.today" to "today.screen")
        // The tabs are beside a page over one, too.
        rule.runOnIdle { window = UPRIGHT }
        tap("tab.plan")
        waitFor("plan.why")
        tap("plan.why")
        waitFor("plan.whyPage")
        waitForNo("plan.screen")
        assertAtOnce(
            "tab.today" to "today.screen",
            "tab.plan" to "plan.whyPage",
            "tab.progress" to "progress.screen",
        )
    }

    /** It's the tabs that change at once, and not the pages: one that opens over another still comes as Navigation has it. */
    @Test
    fun aPageOverOneFadesInBesideTheTabsToo() {
        window = UPRIGHT
        host(sessionAt = "rest")
        tap("tab.plan")
        waitFor("plan.why")
        for ((pressed, page) in listOf("plan.why" to "plan.whyPage", "session.accessory" to "session.screen")) {
            rule.letADoubleTapPass()
            rule.mainClock.autoAdvance = false
            rule.onNodeWithTag(pressed).performClick()
            rule.waitUntil("$page is there", 10_000) {
                exists(page).also { if (!it) rule.mainClock.advanceTimeByFrame() }
            }
            repeat(2) { rule.mainClock.advanceTimeByFrame() }
            assertTrue("The one under $page is still seen", exists("page.leaving"))
            rule.mainClock.autoAdvance = true
            rule.waitForIdle()
        }
    }

    /** Each tab pressed and the page it shows. The one before has no tag of its own any more while it fades, but its mark ([StackPage]). */
    private fun assertAtOnce(vararg changes: Pair<String, String>) {
        for ((next, page) in changes) {
            rule.letADoubleTapPass()
            rule.mainClock.autoAdvance = false
            rule.onNodeWithTag(next).performClick()
            rule.waitUntil("$page is there", 10_000) {
                exists(page).also { if (!it) rule.mainClock.advanceTimeByFrame() }
            }
            repeat(2) { rule.mainClock.advanceTimeByFrame() }
            assertFalse("Nothing fades as $page comes", exists("page.leaving"))
            rule.mainClock.autoAdvance = true
            rule.waitForIdle()
        }
    }

    /** One key, as somebody at a keyboard has it. */
    private fun press(key: Int) {
        InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(key)
        rule.waitForIdle()
    }

    /** What a keyboard's focus is on, by its tag. */
    private fun focused(): String? =
        rule
            .onAllNodes(isFocused())
            .fetchSemanticsNodes()
            .firstOrNull()
            ?.config
            ?.getOrNull(SemanticsProperties.TestTag)

    private fun tabTo(place: String) {
        var pressed = 0
        while (focused() != place && pressed++ < 40) press(KeyEvent.KEYCODE_TAB)
        assertEquals(place, focused())
    }

    /** Plan in a window with the tabs at its side, and a keyboard's focus on the row that opens a page there. */
    private fun atTheRowOfAPage() {
        window = 900 to 700
        host()
        tap("tab.plan")
        waitFor("plan.why")
        rule.letADoubleTapPass()
        useTheKeys()
        tabTo("plan.why")
    }

    /** Android gives it to the first thing in the window once what it was on has gone, and here that's at the side. */
    @Test
    fun aKeyboardComesAlongToAPageBesideTheTabs() {
        atTheRowOfAPage()
        press(KeyEvent.KEYCODE_ENTER)
        waitFor("plan.whyPage")
        rule.waitUntil("Plan has gone", 10_000) { !exists("page.leaving") }
        rule.waitForIdle()
        assertEquals("plan.back", focused())
        // And from there to the page that's back.
        press(KeyEvent.KEYCODE_BACK)
        waitFor("plan.why")
        rule.waitUntil("Why has gone", 10_000) { !exists("page.leaving") }
        rule.waitForIdle()
        press(KeyEvent.KEYCODE_TAB)
        assertEquals("On from the page itself", "plan.options", focused())
    }

    /** How far down it is, in sight or not. */
    private fun top(tag: String): Float =
        rule
            .onNodeWithTag(tag)
            .fetchSemanticsNode()
            .positionInRoot.y

    /** Enter on a [row] that the page has to go down to, which opens [opened], and Back. */
    private fun assertThePageStaysAt(
        row: String,
        opened: String,
    ) {
        waitFor(row)
        rule.letADoubleTapPass()
        useTheKeys()
        val before = top(row)
        tabTo(row)
        val place = top(row)
        assertTrue("The page has gone down", place < before)
        press(KeyEvent.KEYCODE_ENTER)
        waitFor(opened)
        waitForNo("page.leaving")
        press(KeyEvent.KEYCODE_BACK)
        waitFor(row)
        waitForNo("page.leaving")
        rule.waitForIdle()
        assertEquals("${focused()} has it", place, top(row))
    }

    /** The row is at the page's foot, and the first thing there is at its top. */
    @Test
    fun aPageStaysWhereItWasAsAKeyboardIsBackOnIt() {
        window = 900 to 700
        host(first = "tab.progress", seeded = true)
        tap("tab.progress")
        assertThePageStaysAt("progress.history", opened = "history.screen")
        press(KeyEvent.KEYCODE_TAB)
        assertEquals("And it goes on from the page", "progress.rangeMonth", focused())
    }

    /** Its way out is at its foot, and after a session where something moved there's more to press above the row. */
    @Test
    fun theSummaryStaysWhereItWasToo() {
        window = 411 to 500
        bridge.somethingMoved.set(true)
        host(sessionAt = "summary", initial = PUT_BACK, first = "summary.done")
        assertThePageStaysAt("summary.sets", opened = "sessionDetail.screen")
        press(KeyEvent.KEYCODE_TAB)
        assertEquals("And it goes on from the page", "summary.sources", focused())
    }

    /** No page has gone as the app opens, so it's for Android to say where a keyboard begins. */
    @Test
    fun aKeyboardBeginsAtTheFirstThingThereIs() {
        window = 900 to 700
        useTheKeys()
        host()
        press(KeyEvent.KEYCODE_TAB)
        assertEquals("nav.sidebar", focused())
    }

    /** There's nothing on the page by then that could take it. */
    @Test
    fun aKeyboardComesAlongToATabThatIsntReadYet() {
        window = 900 to 700
        val held = CompletableDeferred<Unit>()
        bridge.progressHeld = held
        host(first = "today.scores", seeded = true)
        rule.letADoubleTapPass()
        useTheKeys()
        tabTo("today.scores")
        press(KeyEvent.KEYCODE_ENTER)
        waitFor("progress.screen")
        waitForNo("page.leaving")
        rule.waitForIdle()
        held.complete(Unit)
        waitFor("progress.history")
        press(KeyEvent.KEYCODE_TAB)
        assertEquals("progress.rangeMonth", focused())
    }

    private fun isAtTheSide(place: String?) = place != null && (place.startsWith("tab.") || place.startsWith("nav."))

    /** Whoever goes to the tabs while the page is still coming is about to press one. */
    @Test
    fun aKeyboardStaysWhereItsTakenAsAPageComes() {
        atTheRowOfAPage()
        rule.mainClock.autoAdvance = false
        press(KeyEvent.KEYCODE_ENTER)
        rule.waitUntil("Why is there", 10_000) {
            exists("plan.whyPage").also { if (!it) rule.mainClock.advanceTimeByFrame() }
        }
        repeat(5) { rule.mainClock.advanceTimeByFrame() }
        assertTrue("Plan is still seen", exists("page.leaving"))
        press(KeyEvent.KEYCODE_DPAD_LEFT)
        rule.mainClock.advanceTimeByFrame()
        val taken = focused()
        assertTrue("To the side: $taken", isAtTheSide(taken))
        repeat(50) {
            rule.mainClock.advanceTimeBy(50)
            assertEquals(taken, focused())
        }
        assertFalse("Plan has gone", exists("page.leaving"))
        rule.mainClock.autoAdvance = true
    }

    /** Each set logged would have Swift read Today again, behind whatever is over it. It reads it as the person comes back. */
    @Test
    fun aWriteBehindPlanIsReadOnComingBackToToday() {
        host()
        waitFor("today.startSession")
        val asked = bridge.todays.get()
        tap("tab.plan")
        waitFor("plan.eyebrow")
        runBlocking { model.session(SessionRequest.of(SessionActions.START)) }
        waitFor("session.accessory")
        rule.waitForIdle()
        assertEquals("Nobody sees Today", asked, bridge.todays.get())
        tap("tab.today")
        waitFor("today.resumeSession")
        assertEquals("It asks once", asked + 1, bridge.todays.get())
    }

    /** An exercise's page can be, from Plan and over a session: closed in one, the other's keeps its ViewModel. */
    @Test
    fun aPageOpenInBothTabsIsTwoPages() {
        val made = mutableListOf<Kept>()
        lateinit var stacks: MainStacks
        rule.setContent {
            stacks = rememberMainStacks(emptyList())
            val entries =
                stacks.entries(
                    entryProvider(fallback = { NavEntry(it) {} }) {
                        entry<AssessmentKey> { viewModel { Kept().also { made += it } } }
                    },
                )
            NavDisplay(entries, onBack = stacks::back)
        }
        rule.runOnIdle { stacks.open(AssessmentKey, from = TodayKey) }
        rule.waitForIdle()
        rule.runOnIdle {
            stacks.select(MainTab.PLAN)
            stacks.open(AssessmentKey, from = PlanKey)
        }
        rule.waitForIdle()
        assertEquals("Each its own ViewModel", 2, made.size)
        rule.runOnIdle {
            stacks.select(MainTab.TODAY)
            stacks.close(AssessmentKey)
        }
        rule.waitUntil("Today's is let go", 10_000) { made[0].cleared }
        assertFalse("Plan's isn't", made[1].cleared)
        rule.runOnIdle { stacks.select(MainTab.PLAN) }
        rule.runOnIdle { assertEquals("Plan's page is as it was", AssessmentKey, stacks.top) }
        assertEquals(2, made.size)
    }

    /** A lift, its substitute, and the lift again. Closed, it's the one showing that goes, and the one under it is as it was. */
    @Test
    fun aPageTwiceInOneTabIsTwoPages() {
        val made = mutableListOf<Kept>()
        val between = SummaryKey("between")
        lateinit var stacks: MainStacks
        rule.setContent {
            stacks = rememberMainStacks(emptyList())
            val entries =
                stacks.entries(
                    entryProvider(fallback = { NavEntry(it) {} }) {
                        entry<AssessmentKey> { viewModel { Kept().also { made += it } } }
                    },
                )
            NavDisplay(entries, onBack = stacks::back)
        }
        rule.runOnIdle { stacks.open(AssessmentKey, from = TodayKey) }
        rule.runOnIdle { stacks.open(between, from = AssessmentKey) }
        rule.runOnIdle { stacks.open(AssessmentKey, from = between) }
        rule.waitForIdle()
        assertEquals("Each its own ViewModel", 2, made.size)
        rule.runOnIdle { stacks.close(AssessmentKey) }
        rule.runOnIdle { assertEquals("The one that showed has gone", between, stacks.top) }
        rule.waitUntil("Its ViewModel is let go", 10_000) { made[1].cleared }
        assertFalse("The first one's isn't", made[0].cleared)
        rule.runOnIdle { stacks.close(between) }
        rule.waitForIdle()
        rule.runOnIdle { assertEquals(AssessmentKey, stacks.top) }
        assertEquals("It's as it was", 2, made.size)
    }

    /** A sheet's Save is at its foot, over the tabs: they're under the finger once it has closed. */
    @Test
    fun aDoubleTapOnASheetsSaveStaysOnToday() {
        host(flags = listOf("-sheet", "logActivity"))
        waitFor("logActivity.save")
        rule.waitUntil("It can be saved", 10_000) {
            rule.onAllNodes(hasTestTag("logActivity.save") and isEnabled()).fetchSemanticsNodes().isNotEmpty()
        }
        rule.doubleTap("logActivity.save", under = "tab.plan") { !exists("logActivity.save") }
        waitForNo("logActivity.save")
        rule.waitForIdle()
        rule.onNodeWithTag("tab.today").assertIsSelected()
    }

    /** One of the [tabs] after another, as quickly as each is answered: the last comes within a double tap's time of the first. */
    private fun inAHurry(
        vararg tabs: String,
        press: (String) -> Unit,
    ) {
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        val began = rule.mainClock.currentTime
        for (tab in tabs) {
            press(tab)
            repeat(2) { rule.mainClock.advanceTimeByFrame() }
        }
        val took = rule.mainClock.currentTime - began
        assertTrue("$took ms", took < ViewConfiguration.getDoubleTapTimeout())
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
    }

    /** The tabs stay where they are as one opens, so a tap on another is meant for that one, and so is one on the first again. */
    @Test
    fun tabsTappedInAHurryEndOnTheLast() {
        host()
        for (size in listOf(null, 900 to 700)) {
            rule.runOnIdle { window = size }
            tap("tab.today")
            inAHurry("tab.plan", "tab.progress") { rule.onNodeWithTag(it).performClick() }
            rule.onNodeWithTag("tab.progress").assertIsSelected()
            waitFor("progress.screen")
            inAHurry("tab.plan", "tab.today", "tab.plan") { rule.onNodeWithTag(it).performClick() }
            rule.onNodeWithTag("tab.plan").assertIsSelected()
            waitFor("plan.screen")
        }
    }

    /** Enter on the [tab], a key's way [towards] it from the one before. */
    private fun goAndPress(
        tab: String,
        towards: Key,
    ) {
        if (focused() != tab) rule.onNode(isFocused()).performKeyInput { pressKey(towards, 10) }
        assertEquals(tab, focused())
        rule.onNodeWithTag(tab).performKeyInput { enter() }
    }

    /** A second Enter is held as a second tap is, and this one is another tab's. */
    @Test
    fun tabsPressedInAHurryEndOnTheLast() {
        window = 900 to 700
        host()
        rule.letADoubleTapPass()
        useTheKeys()
        tabTo("tab.plan")
        inAHurry("tab.plan", "tab.progress") { goAndPress(it, Key.DirectionDown) }
        rule.onNodeWithTag("tab.progress").assertIsSelected()
        waitFor("progress.screen")
        // The last is the first again.
        inAHurry("tab.plan", "tab.progress", "tab.plan") {
            goAndPress(it, if (it == "tab.plan") Key.DirectionUp else Key.DirectionDown)
        }
        rule.onNodeWithTag("tab.plan").assertIsSelected()
        waitFor("plan.screen")
    }

    /** Why, open on Plan in a window with the tabs at its side, and Today shown. */
    private fun leaveWhyOpenOnPlan() {
        window = 900 to 700
        host()
        tap("tab.plan")
        waitFor("plan.why")
        tap("plan.why")
        waitFor("plan.whyPage")
        waitForNo("page.leaving")
        tap("tab.today")
    }

    /** The first has the page as it was left, and the second would be the one that takes the tab to its first. */
    @Test
    fun aDoubleTapOnATabLeavesItsPageOpen() {
        leaveWhyOpenOnPlan()
        inAHurry("tab.plan", "tab.plan") { rule.onNodeWithTag(it).performClick() }
        assertTrue("Why is open still", exists("plan.whyPage"))
        tap("tab.today")
        useTheKeys()
        tabTo("tab.plan")
        inAHurry("tab.plan", "tab.plan") { rule.onNodeWithTag(it).performKeyInput { enter() } }
        assertTrue("After two of Enter too", exists("plan.whyPage"))
        tap("tab.plan")
        waitFor("plan.screen")
    }

    /** A bar is away over the page that was left open, and its Back has a keyboard's focus by the second. */
    @Test
    fun twoOfEnterInABarLeaveItsPageOpen() {
        leaveWhyOpenOnPlan()
        rule.runOnIdle { window = null }
        rule.letADoubleTapPass()
        useTheKeys()
        tabTo("tab.plan")
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("tab.plan").performKeyInput { enter() }
        var frames = 0
        while (focused() != "plan.back") {
            assertTrue("${focused()} has it", frames++ < 15)
            rule.mainClock.advanceTimeByFrame()
        }
        rule.onNodeWithTag("plan.back").performKeyInput { enter() }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertTrue("Why is open still", exists("plan.whyPage"))
        assertFalse("Plan is under it", exists("plan.screen"))
    }

    /** Done is at the summary's foot, over where the tabs are back. */
    @Test
    fun aDoubleTapOnTheSummarysDonePressesNoTab() {
        host(sessionAt = "summary", first = "summary.done")
        val done = rule.onNodeWithTag("summary.done").fetchSemanticsNode().boundsInRoot
        rule.doubleTap("summary.done", under = "tab.plan") { exists("tab.plan") }
        val tab = rule.onNodeWithTag("tab.plan").fetchSemanticsNode().boundsInRoot
        assertTrue("$done is where $tab is", done.overlaps(tab))
        rule.onNodeWithTag("tab.today").assertIsSelected()
    }

    @Test
    fun backGoesFromPlanToToday() {
        host()
        tap("tab.plan")
        waitFor("plan.screen")
        rule.onNodeWithTag("tab.plan").assertIsSelected()
        Espresso.pressBack()
        waitFor("today.screen")
        rule.onNodeWithTag("tab.today").assertIsSelected()
        waitForNo("plan.screen")
    }

    @Test
    fun aPageHidesTheBar() {
        host(sessionAt = "set")
        waitFor("session.accessory")
        rule.onNodeWithTag("today.assessment").performScrollTo()
        tap("today.assessment")
        waitFor("today.assessmentPage")
        assertFalse("The tabs' bar", exists("tab.plan"))
        assertFalse("The session's", exists("session.accessory"))
        tap("today.assessmentBack")
        waitFor("tab.plan")
        waitFor("session.accessory")
    }

    /** A tablet's rail stays where a phone's bar goes, and so does the session at the foot of the page. */
    @Test
    fun aSubpageKeepsTheRailAndHidesTheBar() {
        window = UPRIGHT
        host(sessionAt = "set")
        waitFor("session.accessory")
        rule.onNodeWithTag("today.assessment").performScrollTo()
        tap("today.assessment")
        waitFor("today.assessmentPage")
        rule.onNodeWithTag("tab.today").assertIsSelected()
        assertTrue("The session's", exists("session.accessory"))

        fun bounds(tag: String) = rule.onNodeWithTag(tag).fetchSemanticsNode().boundsInRoot
        val room = bounds("session.accessory")
        assertTrue("The row is beside the rail", room.left >= bounds("tab.today").right)
        val page = bounds("today.assessmentPage")
        assertEquals("And the page's column over the middle of it", room.center.x, page.center.x, 1f)
        rule.runOnIdle { window = PHONE }
        waitForNo("tab.today")
        assertFalse("The session's", exists("session.accessory"))
        assertTrue("The page is still there", exists("today.assessmentPage"))
        rule.runOnIdle { window = UPRIGHT }
        waitFor("tab.today")
        tap("tab.plan")
        waitFor("plan.screen")
        tap("tab.today")
        waitFor("today.assessmentPage")
        tap("tab.today")
        waitFor("today.screen")
        waitForNo("today.assessmentPage")
    }

    @Test
    fun theSessionHidesAllOfThem() {
        for (size in listOf(PHONE, ON_ITS_SIDE, UPRIGHT, TABLET)) {
            rule.runOnUiThread { window = size }
            if (size == PHONE) host(sessionAt = "set")
            waitFor("session.accessory")
            assertTrue("$size: the tabs", exists("tab.plan"))
            tap("session.accessory")
            waitFor("session.screen")
            assertFalse("$size: the tabs", exists("tab.plan"))
            assertFalse("$size: its bar, and the settings", exists("session.accessory") || exists("nav.settings"))
            tap("session.minimize")
            waitForNo("session.screen")
        }
    }

    /** Folded, the phone has no place for Program, and shows Plan. Unfolded, it's as it was, unless the person went on meanwhile. */
    @Test
    fun aNarrowWindowShowsPlanForProgramAndDoesntForget() {
        window = TABLET
        lateinit var stacks: MainStacks
        rule.setContent {
            InTheWindow {
                stacks = rememberMainStacks(emptyList(), places = MainTab.entries)
                val entries = stacks.entries(entryProvider(fallback = { NavEntry(it) {} }) {})
                NavDisplay(entries, onBack = stacks::back)
            }
        }

        fun goTo(size: Pair<Int, Int>) {
            rule.runOnIdle { window = size }
            rule.waitForIdle()
        }

        fun assertShows(
            tab: MainTab,
            top: NavKey = tab.root,
        ) = rule.runOnIdle { assertEquals(tab to top, stacks.tab to stacks.top) }

        rule.runOnIdle {
            assertEquals("A wide one has them all, in iOS's order", MainTab.entries, stacks.places)
            stacks.select(MainTab.PROGRAM)
        }
        assertShows(MainTab.PROGRAM)
        for (size in listOf(PHONE, ON_ITS_SIDE)) {
            goTo(size)
            assertShows(MainTab.PLAN)
            rule.runOnIdle { assertEquals("A phone's four", MainTab.THERE, stacks.places) }
        }
        rule.runOnIdle { stacks.open(PlanDaysKey, from = PlanKey) }
        goTo(TABLET)
        assertShows(MainTab.PROGRAM)
        goTo(PHONE)
        assertShows(MainTab.PLAN, top = PlanDaysKey)
        rule.runOnIdle { stacks.select(MainTab.PLAN) }
        assertShows(MainTab.PLAN)
        goTo(TABLET)
        assertShows(MainTab.PLAN)
        for ((tab, instead) in listOf(MainTab.LIBRARY to MainTab.PLAN, MainTab.HISTORY to MainTab.PROGRESS)) {
            goTo(TABLET)
            rule.runOnIdle { stacks.select(tab) }
            goTo(PHONE)
            assertShows(instead)
        }
        rule.runOnIdle { stacks.back() }
        assertShows(MainTab.TODAY)
        goTo(TABLET)
        assertShows(MainTab.TODAY)
    }

    /** The settings are beside every page of a wide window, and go over the one that shows. */
    @Test
    fun theSettingsOpenFromBesideAnyPage() {
        window = TABLET
        host()
        tap("tab.plan")
        waitFor("plan.screen")
        tap("nav.settings")
        waitFor("settings.screen")
        rule.onNodeWithTag("tab.plan").assertIsSelected()
        tap("settings.profile")
        waitForNo("settings.screen")
        tap("nav.settings")
        waitFor("settings.screen")
        tap("nav.settings")
        rule.waitForIdle()
        tap("settings.back")
        waitFor("plan.screen")
        waitForNo("settings.screen")
        assertFalse("They're there once", exists("settings.screen"))
    }

    /** One of the settings' pages, with [chip] pressed there, which is saved when the page is left. */
    private fun change(
        page: String,
        chip: String,
    ) {
        tap("nav.settings")
        waitFor("settings.$page")
        tap("settings.$page")
        waitFor(chip)
        waitForNo("settings.screen")

        fun look() =
            rule.onNodeWithTag(chip).fetchSemanticsNode().config.let {
                it.getOrNull(SemanticsProperties.Selected) to it.getOrNull(SemanticsProperties.ToggleableState)
            }
        val before = look()
        rule.onNodeWithTag(chip).performScrollTo()
        tap(chip)
        rule.waitUntil("$chip has turned", 10_000) { look() != before }
    }

    private fun <Answer> stored(answer: BridgeResult<Answer>): Answer = (answer as BridgeResult.Ok).value

    private fun daysAWeek(): Int =
        runBlocking {
            val nothing = ProfileTyping(birthYear = null, height = null, heightUnit = null)
            val asked = ProfileEditRequest(save = false, original = null, draft = null, nothing)
            stored(bridge.profileEdit(asked, clock(), "Europe/Oslo")).original.daysPerWeek
        }

    private fun hasASauna(): Boolean =
        runBlocking {
            val asked = GymEditRequest(save = false, original = null, draft = null, tap = null)
            "sauna" in stored(bridge.gymEdit(asked, clock(), "Europe/Oslo")).original.apparatus
        }

    /** The page is out of sight then and still on its tab, so it isn't closed: it would be saved only once somebody came back to it. */
    @Test
    fun whatsChangedInAboutYouIsSavedByAnotherTab() {
        window = UPRIGHT
        host()
        assertNotEquals(6, daysAWeek())
        change("profile", "settings.days6")
        assertNotEquals("Not before it's left", 6, daysAWeek())
        tap("tab.plan")
        waitFor("plan.screen")
        rule.waitUntil("It's six days", 10_000) { daysAWeek() == 6 }
    }

    /** Today's pages stay under another tab's, and another tab's are under nobody's: they go another way. */
    @Test
    fun soItIsFromAnotherTabThanToday() {
        window = UPRIGHT
        host()
        tap("tab.progress")
        waitFor("progress.screen")
        change("profile", "settings.days6")
        assertNotEquals("Not before it's left", 6, daysAWeek())
        tap("tab.today")
        waitFor("today.screen")
        rule.waitUntil("It's six days", 10_000) { daysAWeek() == 6 }
    }

    @Test
    fun soItIsFromThereToAThird() {
        window = UPRIGHT
        host()
        tap("tab.progress")
        waitFor("progress.screen")
        change("profile", "settings.days6")
        assertNotEquals("Not before it's left", 6, daysAWeek())
        tap("tab.plan")
        waitFor("plan.screen")
        rule.waitUntil("It's six days", 10_000) { daysAWeek() == 6 }
    }

    @Test
    fun soItIsByResume() {
        window = UPRIGHT
        host(sessionAt = "rest")
        change("profile", "settings.days6")
        assertNotEquals("Not before it's left", 6, daysAWeek())
        tap("session.accessory")
        waitFor("session.screen")
        rule.waitUntil("It's six days", 10_000) { daysAWeek() == 6 }
    }

    @Test
    fun soItIsInTheGym() {
        window = UPRIGHT
        host()
        val before = hasASauna()
        change("gym", "gym.recovery.sauna")
        assertEquals("Not before it's left", before, hasASauna())
        tap("tab.plan")
        waitFor("plan.screen")
        rule.waitUntil("The sauna is as it was tapped", 10_000) { hasASauna() != before }
    }

    @Test
    fun theChoiceIsKeptThroughARecreation() {
        window = 1024 to 768
        host()

        fun offers(words: String) = hasContentDescription(words) and hasTestTag("nav.sidebar")
        rule.onNode(offers("Show sidebar")).assertExists()
        tap("nav.sidebar")
        rule.onNode(offers("Hide sidebar")).assertExists()
        restoring.emulateSavedInstanceStateRestore()
        waitFor("tab.plan")
        rule.onNode(offers("Hide sidebar")).assertExists()
    }

    /** One for the session, whatever the window and whichever page it's on. */
    @Test
    fun aNotificationsPageOpensInAnyWindow() {
        val links = LiftLinks(model.state, MutableStateFlow(false))
        window = TABLET
        host(sessionAt = "rest", links = links)
        for (size in listOf(TABLET, UPRIGHT, ON_ITS_SIDE, PHONE)) {
            rule.runOnIdle { window = size }
            tap("tab.plan")
            waitFor("plan.screen")
            rule.runOnUiThread { links.came(LiftLink.SESSION) }
            waitFor("session.screen")
            tap("session.minimize")
            waitForNo("session.screen")
            rule.onNodeWithTag("tab.plan").assertIsSelected()
        }
    }

    @Test
    fun aRecreateKeepsTheTabAndItsPages() {
        host(sessionAt = "set")
        tap("tab.plan")
        waitFor("session.accessory")
        tap("session.accessory")
        waitFor("session.exerciseName")
        restoring.emulateSavedInstanceStateRestore()
        waitFor("session.exerciseName")
        tap("session.minimize")
        waitFor("plan.screen")
        rule.onNodeWithTag("tab.plan").assertIsSelected()
        restoring.emulateSavedInstanceStateRestore()
        waitFor("plan.screen")
        rule.onNodeWithTag("tab.plan").assertIsSelected()
    }

    @Test
    fun theSessionBarResumesFromPlan() {
        host()
        tap("tab.plan")
        waitFor("plan.screen")
        assertFalse("There's no session", exists("session.accessory"))
        runBlocking { model.session(SessionRequest.of(SessionActions.START)) }
        waitFor("session.accessory")
        val name = rule.drawn("session.accessory").removeSuffix(" Resume")
        assertEquals("Read once, as a button", RowWords(listOf("$name, Resume")), rule.rowWords("session.accessory"))
        tap("session.accessory")
        waitFor("session.exerciseName")
        assertEquals(name, rule.drawn("session.exerciseName"))
        assertFalse("The bar went as the page opened", exists("session.accessory"))
        tap("session.minimize")
        waitFor("plan.screen")
        waitFor("session.accessory")
    }

    /** The second tap finds the session's dock where the bar was: on a small phone, a rest's fifteen seconds more. */
    @Test
    fun aDoubleTapOnResumePressesNothingInTheSession() {
        host(sessionAt = "rest")
        tap("session.accessory")
        waitFor("rest.length")
        val length = rule.drawn("rest.length")
        tap("session.minimize")
        waitFor("session.accessory")
        rule.doubleTap("session.accessory", under = "rest.more") { exists("rest.more") }
        // One that's meant, so the first would have been answered by now too.
        tap("rest.more")
        rule.waitUntil("It's longer", 10_000) { rule.drawn("rest.length") != length }
        val once = rule.drawn("rest.length")
        tap("rest.less")
        rule.waitUntil("It's as it was before the one that was meant", 10_000) { rule.drawn("rest.length") != once }
        assertEquals(length, rule.drawn("rest.length"))
    }

    @Test
    fun theSummaryOpensOverPlan() {
        host(sessionAt = "rest")
        tap("tab.plan")
        waitFor("session.accessory")
        tap("session.accessory")
        waitFor("session.options")
        tap("session.options")
        waitFor("session.finishNow")
        tap("session.finishNow")
        waitFor("feedback.save")
        tap("feedback.save")
        waitFor("summary.done")
        assertFalse("The bars are away", exists("tab.plan"))
        tap("summary.done")
        waitFor("plan.screen")
        rule.onNodeWithTag("tab.plan").assertIsSelected()
        assertFalse("Its bar went with the session", exists("session.accessory"))
        assertFalse("It opens once", exists("summary.done"))
    }

    /** Opens the session from its bar and, from its menu, the way to end it: [item]. */
    private fun openTheEnd(item: String) {
        waitFor("session.accessory")
        tap("session.accessory")
        waitFor("session.options")
        tap("session.options")
        waitFor(item)
        tap(item)
    }

    /** Behind a backup that's being made Swift takes a while, and the person taps again. A third tap, later on, is one of its own. */
    @Test
    fun twoTapsOnTheNotificationWhileSwiftIsBusyAndAThirdLater() {
        val links = LiftLinks(model.state, MutableStateFlow(false))
        host(sessionAt = "rest", links = links)
        val held = CompletableDeferred<Unit>().also { bridge.barHeld = it }
        repeat(2) {
            rule.runOnUiThread { links.came(LiftLink.SESSION) }
            rule.waitForIdle()
        }
        assertFalse("Swift hasn't said that one runs", exists("session.screen"))
        held.complete(Unit)
        waitFor("session.screen")
        rule.waitForIdle()
        assertNull("One is left, to open the session by itself later", links.waiting.value)
        Espresso.pressBack()
        waitForNo("session.screen")
        tap("tab.plan")
        waitFor("plan.screen")
        rule.runOnUiThread { links.came(LiftLink.SESSION) }
        waitFor("session.screen")
    }

    /** The one on the screen went before Swift had answered it. */
    @Test
    fun aTapIsFollowedByTheScreenThatsMadeAgain() {
        val links = LiftLinks(model.state, MutableStateFlow(false))
        host(sessionAt = "rest", links = links)
        val held = CompletableDeferred<Unit>().also { bridge.barHeld = it }
        rule.runOnUiThread { links.came(LiftLink.SESSION) }
        rule.waitForIdle()
        restoring.emulateSavedInstanceStateRestore()
        held.complete(Unit)
        waitFor("session.screen")
        rule.waitForIdle()
        assertNull(links.waiting.value)
        Espresso.pressBack()
        waitForNo("session.screen")
        rule.waitForIdle()
        assertFalse("It opens once", exists("session.screen"))
    }

    /** Back is quicker than Swift. The summary opens over whatever shows by then, and nothing goes on saying the session runs. */
    @Test
    fun aFinishLeftBeforeItsAnswerOpensItsSummary() {
        host(sessionAt = "rest")
        val held = CompletableDeferred<Unit>().also { bridge.endHeld = it }
        openTheEnd("session.finishNow")
        waitFor("feedback.save")
        tap("feedback.save")
        waitForNo("feedback.save")
        Espresso.pressBack()
        waitForNo("session.screen")
        waitFor("today.resumeSession")
        held.complete(Unit)
        waitFor("summary.done")
        tap("summary.done")
        waitFor("today.hero")
        rule.waitForIdle()
        assertFalse("Today has no session to resume", exists("today.resumeSession"))
        assertFalse("Nor has the bar", exists("session.accessory"))
        assertFalse("It opens once", exists("summary.done"))
    }

    @Test
    fun aDiscardLeftBeforeItsAnswerIsHeardOnToday() {
        host(sessionAt = "rest")
        val held = CompletableDeferred<Unit>().also { bridge.endHeld = it }
        openTheEnd("session.discard")
        waitFor("session.confirmDiscard")
        tap("session.confirmDiscard")
        waitForNo("session.confirmDiscard")
        Espresso.pressBack()
        waitForNo("session.screen")
        waitFor("today.resumeSession")
        held.complete(Unit)
        waitFor("today.startSession")
        waitForNo("session.accessory")
        assertFalse("Today has no session to resume", exists("today.resumeSession"))
    }

    /** Lets the page draw itself, a frame at a time and never while Swift is answering, until [there]. */
    private fun frames(
        until: String,
        there: () -> Boolean,
    ) = rule.waitUntil(until, 15_000) {
        there().also { if (!it && bridge.out.get() == 0) rule.mainClock.advanceTimeByFrame() }
    }

    /** The page is still fading as the next session opens, and is the same one. It's that session's now, and goes as it ends. */
    @Test
    fun aSessionStartedAsTheLastOneFadesEndsAsAnyDoes() {
        host(sessionAt = "rest")
        openTheEnd("session.discard")
        waitFor("session.confirmDiscard")
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("session.confirmDiscard").performClick()
        frames("Another can be started") { exists("today.startSession") }
        assertTrue("The last one's page is still there", exists("page.leaving"))
        rule.onNodeWithTag("today.startSession").performSemanticsAction(SemanticsActions.OnClick)
        frames("It has opened") { !exists("tab.plan") }
        rule.mainClock.autoAdvance = true
        tap("session.options")
        waitFor("session.finishNow")
        tap("session.finishNow")
        waitFor("feedback.save")
        tap("feedback.save")
        waitFor("today.startSession")
        waitForNo("session.screen")
    }

    @Test
    fun aRestCountsDownInTheBar() {
        host(sessionAt = "rest")
        waitFor("session.accessory")
        val clock = Regex("""^Rest (\d+):(\d\d) Resume$""")

        fun left(): Int {
            val drawn = rule.drawn("session.accessory")
            val (minutes, seconds) = checkNotNull(clock.find(drawn)) { "It says $drawn" }.destructured
            return minutes.toInt() * 60 + seconds.toInt()
        }
        val first = left()
        rule.waitUntil("It counts", 10_000) { left() < first }
    }

    /** From Plan, over the session: Back is the set again, and Plan is as it was. */
    @Test
    fun anExerciseOpensOverTheSession() {
        host(sessionAt = "rest")
        tap("tab.plan")
        waitFor("session.accessory")
        tap("session.accessory")
        openAbout()
        assertFalse("The bars are away", exists("tab.plan"))
        tap("library.close")
        waitFor("rest.length")
        waitForNo("library.detail")
        tap("session.minimize")
        waitFor("plan.screen")
    }

    /** `-todayPage assessment -tab plan`: each page is on its own tab's stack, and the app opens on the last tab they name. */
    @Test
    fun aLaunchPutsEachPageOnItsOwnTab() {
        val flags = listOf("-todayPage", "assessment", "-tab", "plan")
        host(flags = flags, initial = LaunchArguments.parse(flags, debug = true).firstPages())
        waitFor("plan.screen")
        rule.onNodeWithTag("tab.plan").assertIsSelected()
        Espresso.pressBack()
        waitFor("today.assessmentPage")
        tap("today.assessmentBack")
        waitFor("today.screen")
        tap("tab.plan")
        waitFor("plan.screen")
    }

    /** `-sessionSheet about` opens the page of the exercise in front over the session, once: closing it leaves the session. */
    @Test
    fun aLaunchOpensAboutOnce() {
        host(sessionAt = "rest", flags = listOf("-sessionSheet", "about"))
        tap("session.accessory")
        waitFor("library.name")
        tap("library.close")
        waitFor("session.screen")
        waitForNo("library.detail")
        tap("session.minimize")
        waitFor("today.screen")
        tap("session.accessory")
        waitFor("session.screen")
        rule.waitForIdle()
        assertFalse("Nor when the session is resumed", exists("library.detail"))
    }

    /**
     * The app was closed with an exercise's page over the session's, and the session is over: Swift closes one left for hours. Nothing was
     * done in it, so there's no summary to say so.
     */
    @Test
    fun aSessionThatsOverTakesItsExercisesAlongWithoutASummary() {
        host(initial = PUT_BACK, first = "today.screen")
        waitForNo("library.detail")
        assertFalse(exists("session.screen"))
        assertTrue("The bars are back", exists("tab.plan"))
    }

    /** The same with a summary, which stands over the tab. */
    @Test
    fun aSessionThatsOverTakesItsExercisesAlongUnderItsSummary() {
        host(sessionAt = "summary", initial = PUT_BACK, first = "summary.done")
        waitForNo("library.detail")
        tap("summary.done")
        waitFor("today.screen")
        waitForNo("summary.done")
        assertFalse(exists("session.screen") || exists("library.detail"))
    }

    /** Nor does that wait for the bar to say that no session runs. */
    @Test
    fun aSummaryTakesTheSessionsPagesAlongThoughTheBarCantBeRead() {
        bridge.barFails.set(true)
        host(sessionAt = "summary", initial = PUT_BACK, first = "summary.done")
        waitForNo("library.detail")
        tap("summary.done")
        waitFor("today.screen")
        waitForNo("summary.done")
        assertFalse(exists("session.screen") || exists("library.detail"))
    }

    /** One that still runs is there under the exercise's page, as it was left. */
    @Test
    fun aSessionThatStillRunsIsThereUnderItsExercise() {
        host(sessionAt = "rest", initial = PUT_BACK, first = "library.name")
        rule.waitUntil("It's been asked about", 10_000) { bridge.bars.get() > 0 }
        rule.waitForIdle()
        assertTrue(exists("library.detail"))
        tap("library.close")
        waitFor("rest.length")
    }

    /** The page of the exercise in front of you, over the session. */
    private fun openAbout() {
        waitFor("session.options")
        tap("session.options")
        waitFor("session.aboutExercise")
        tap("session.aboutExercise")
        waitFor("library.name")
        waitForNo("session.screen")
    }

    /** Leaving Today drops a session that hasn't opened yet: a page that opens by itself minutes later is worse than Resume. */
    @Test
    fun startThenPlanStaysOnPlan() {
        host()
        waitFor("today.startSession")
        val held = CompletableDeferred<Unit>()
        bridge.startHeld = held
        rule.onNodeWithTag("today.startSession").performScrollTo()
        tap("today.startSession")
        tap("tab.plan")
        waitFor("plan.screen")
        held.complete(Unit)
        waitFor("session.accessory")
        assertFalse("It didn't open over Plan", exists("session.screen"))
        tap("tab.today")
        waitFor("today.resumeSession")
        rule.waitForIdle()
        assertFalse("Nor on coming back to Today", exists("session.screen"))
    }

    private companion object {
        /** Windows, in dp: a phone and one on its side, and a tablet held upright and on its side. */
        val PHONE = 411 to 914
        val ON_ITS_SIDE = 914 to 411
        val UPRIGHT = 800 to 1280
        val TABLET = 1280 to 800

        /** What a phone has kept of the stacks: the session with an exercise's page over it. */
        val PUT_BACK = listOf(TodayKey, SessionKey, ExerciseKey("barbell-bench-press"))

        /** 12:00 on Wednesday 16 December 2026 in Oslo. */
        val NOON = Instant.parse("2026-12-16T11:00:00Z").toEpochMilli()
    }
}
