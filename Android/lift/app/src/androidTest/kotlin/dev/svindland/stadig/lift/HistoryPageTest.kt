package dev.svindland.stadig.lift

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.swipeLeft
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.test.espresso.Espresso
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.history.HistoryContent
import dev.svindland.stadig.lift.history.OnHistory
import dev.svindland.stadig.lift.history.historyPatterns
import dev.svindland.stadig.lift.shared.HistoryScreen
import dev.svindland.stadig.lift.shared.LiftAppBridge
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.PageState
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RecordAnswer
import dev.svindland.stadig.lift.shared.RecordRequest
import dev.svindland.stadig.lift.shared.RestAlarm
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
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.time.Instant
import java.time.ZoneId
import java.util.UUID
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong

/** The real Swift bridge, except that a delete waits, or it or the list fails, while a test says so; and the history is what a test has [made]. */
private class HistoryMade(
    private val real: LiftAppBridge,
) : LiftAppBridge by real {
    val deletesFail = AtomicBoolean(false)
    val listsFail = AtomicBoolean(false)

    /** What the next delete waits for. */
    @Volatile
    var held: CompletableDeferred<Unit>? = null

    @Volatile
    var made: (HistoryScreen, limit: Int) -> HistoryScreen = { screen, _ -> screen }

    override suspend fun history(
        limit: Int,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<HistoryScreen> {
        if (listsFail.get()) return BridgeResult.Failed(BridgeProblem.Storage)
        val answer = real.history(limit, nowMillis, zoneId)
        return if (answer is BridgeResult.Ok) BridgeResult.Ok(made(answer.value, limit)) else answer
    }

    override suspend fun recordAnswer(
        request: RecordRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<RecordAnswer> {
        held?.await()
        if (deletesFail.get()) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.recordAnswer(request, nowMillis, zoneId)
    }
}

/** History on a device, in the whole app, whose root has the Undo: the sample lifter's on Wednesday 16 December 2026, from the real Swift. */
class HistoryPageTest {
    @get:Rule
    val keyboard = KeyboardRule()

    @get:Rule
    val reader = ReaderRule()

    @get:Rule
    val rule = createComposeRule()

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val bridge = HistoryMade(RealLiftAppBridge("", "", inMemory = true))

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
    private val restoring = StateRestorationTester(rule)

    @After
    fun letGo() {
        bridge.held?.complete(Unit)
        model.close()
        scope.cancel()
    }

    private fun host(
        fontScale: Float = 1f,
        width: Dp? = null,
        seeded: Boolean = true,
        flags: List<String> = emptyList(),
        first: String = "history.session",
    ) {
        val all = listOf("-uiTesting", "-tab", "progress", "-history") + flags
        val arguments = LaunchArguments.parse(if (seeded) all + "-seedSampleData" else all, debug = true)
        runBlocking { if (seeded) model.debugSession(checkNotNull(arguments.debugSession)) else model.skipOnboarding() }
        restoring.setContent {
            val base = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(base.density, fontScale)) {
                StadigTheme(accent = Ink.lift) {
                    Box(if (width == null) Modifier else Modifier.requiredWidth(width)) {
                        RootScreen(model, arguments)
                    }
                }
            }
        }
        waitFor(first)
        rule.letADoubleTapPass()
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    // The first call loads the Swift libraries: a slow emulator takes a while.
    private fun waitFor(tag: String) = rule.waitUntil("$tag is there", 30_000) { exists(tag) }

    private fun waitForNo(tag: String) = rule.waitUntil("$tag is gone", 10_000) { !exists(tag) }

    /** A tap that's meant, not the second of two, on the first of its kind, scrolled to. */
    private fun tap(tag: String) {
        val node = rule.onAllNodesWithTag(tag)[0]
        if (isScrolled(node.fetchSemanticsNode())) node.performScrollTo()
        rule.letADoubleTapPass()
        node.performClick()
        rule.waitForIdle()
    }

    private fun placeOfTheFirst() =
        rule
            .onAllNodesWithTag("history.session")[0]
            .fetchSemanticsNode()
            .boundsInRoot

    /** What a reader has of the rows of a kind that are in sight, from the newest. */
    private fun said(tag: String = "history.session"): List<String> =
        List(rule.onAllNodesWithTag(tag).fetchSemanticsNodes().size) { rule.rowWords(tag, it).words.single() }

    private fun swipeTheFirst(tag: String = "history.session") {
        rule.letADoubleTapPass()
        rule.onAllNodesWithTag(tag)[0].performTouchInput { swipeLeft() }
    }

    /** And the same row again: it comes back in its place, and not swiped away still. */
    @Test
    fun aSwipeDeletesAndUndoBringsItBack() {
        host()
        val before = said()
        val counts = rule.drawn("history.counts")
        val place = placeOfTheFirst()
        repeat(2) {
            swipeTheFirst()
            waitFor("toast")
            assertEquals(before[1], said().first())
            assertEquals(listOf("Deleted"), rule.rowWords("toast.message").words)
            tap("toast.undo")
            rule.waitUntil("It's back", 10_000) { said().first() == before.first() }
            waitForNo("toast")
            rule.waitForIdle()
            assertEquals("Not swiped away still", place, placeOfTheFirst())
            assertEquals(counts, rule.drawn("history.counts"))
        }
    }

    /** It goes from the list at once, and is in its place again when the delete fails: that's said at the root, wherever the person is. */
    @Test
    fun aDeleteThatFailsIsSaidAfterBack() {
        host()
        val before = said()
        val hold = CompletableDeferred<Unit>()
        bridge.held = hold
        bridge.deletesFail.set(true)
        swipeTheFirst()
        rule.waitUntil("Gone before Swift has answered", 5_000) { said().first() == before[1] }
        assertFalse(exists("toast"))
        Espresso.pressBack()
        waitFor("progress.strength")
        hold.complete(Unit)
        waitFor("root.problem")
        assertFalse("Nothing to undo", exists("toast"))
        tap("progress.history")
        waitFor("history.session")
        assertEquals(before.first(), said().first())
    }

    /** A reader has no swipe: the row says it can be deleted. */
    @Test
    fun talkBackCanDelete() {
        host()
        val before = said()
        val row = rule.onAllNodesWithTag("history.session")[0].fetchSemanticsNode()
        val delete =
            row.config
                .getOrNull(SemanticsActions.CustomActions)
                .orEmpty()
                .single()
        assertEquals("Delete", delete.label)
        rule.runOnUiThread { assertTrue(delete.action()) }
        waitFor("toast")
        assertEquals(before[1], said().first())
    }

    /**
     * The message comes after every row there is, so the row that's next has its Undo too, for as long as there's one. It takes back what the
     * message is about: the second of two that were deleted, while the first stays away.
     */
    @Test
    fun talkBackCanUndoFromTheNextRow() {
        host()
        val before = said()

        fun actions() = row(0).fetchSemanticsNode().config[SemanticsActions.CustomActions]
        delete(0)
        waitFor("toast")
        val first = model.deleted.value
        val both = actions()
        assertEquals(listOf("Delete", "Undo"), both.map { it.label })
        rule.runOnUiThread { assertTrue(both.first().action()) }
        rule.waitUntil("The second has gone", 10_000) { model.deleted.value.let { it != null && it != first } }
        assertEquals(before[2], said().first())
        val undo = actions().last()
        rule.runOnUiThread { assertTrue(undo.action()) }
        rule.waitUntil("It's back", 10_000) { said().first() == before[1] }
        rule.waitUntil("The message has gone", 10_000) { !exists("toast") }
        assertEquals(listOf("Delete"), actions().map { it.label })
    }

    @Test
    fun aLongPressOffersDelete() {
        host()
        val before = said("history.activity")
        rule.onAllNodesWithTag("history.activity")[0].performTouchInput { longClick() }
        waitFor("history.menu.delete")
        assertFalse("Nothing yet", exists("toast"))
        tap("history.menu.delete")
        waitFor("toast")
        assertFalse(before.first() in said("history.activity"))
    }

    /** There's no more to it, as on iOS. A session is one, and opens in full. */
    @Test
    fun anActivityIsNotAButton() {
        host()
        val activity = rule.rowWords("history.activity")
        assertEquals("$activity", null to false, activity.role to activity.pressed)
        assertTrue("$activity", ", effort " in activity.words.single())
        val session = rule.rowWords("history.session")
        assertEquals("$session", Role.Button to true, session.role to session.pressed)
        tap("history.session")
        waitFor("sessionDetail.set")
        Espresso.pressBack()
        waitFor("history.session")
    }

    @Test
    fun nothingYet() {
        host(seeded = false, first = "history.empty")
        assertEquals("Nothing yet Sessions and outside activities show here.", rule.drawn("history.empty"))
        assertFalse(exists("history.counts"))
        tap("history.back")
        waitFor("progress.history")
        assertTrue(rule.drawn("progress.history").endsWith("0 sessions · 0 activities"))
    }

    /** The newest [limit] of a hundred and thirty sessions in one month, by the first of [screen]'s. */
    private fun many(
        screen: HistoryScreen,
        limit: Int,
    ): HistoryScreen {
        val month = screen.months.first()
        val row = month.rows.first { it.kind == "session" }
        val rows = List(MANY) { row.copy(id = UUID(0, it + 1L).toString(), title = "Session ${MANY - it}") }
        return screen.copy(
            sessions = MANY,
            activities = 0,
            months = listOf(month.copy(count = MANY, rows = rows.take(limit))),
            more = limit < MANY,
        )
    }

    /** Sixty at a time, each lot asked for as the end of the last comes near. */
    @Test
    fun scrollingReachesTheOldest() {
        bridge.made = ::many
        host()
        rule.waitUntil("The oldest is reached", 60_000) {
            rule.onNodeWithTag("history.screen").performTouchInput { swipeUp(durationMillis = 100) }
            rule.waitForIdle()
            said().any { ", Session 1, " in it }
        }
    }

    /** The page has its rows still from before the session's was over it, and is at the top of them. */
    @Test
    fun backFromASessionAsksForNoMore() {
        val asked = CopyOnWriteArrayList<Int>()
        bridge.made = { screen, limit -> many(screen, limit).also { asked += limit } }
        host()
        tap("history.session")
        waitFor("sessionDetail.deleted")
        Espresso.pressBack()
        waitFor("history.session")
        rule.waitForIdle()
        assertEquals(listOf(60), asked.distinct())
    }

    /** Rows are where the button was, and a session opens on a tap. */
    @Test
    fun theSecondTapOnTryAgainOpensNoSession() {
        bridge.made = ::many
        bridge.listsFail.set(true)
        host(first = "history.retry")
        val button = rule.onNodeWithTag("history.retry").fetchSemanticsNode().boundsInRoot
        bridge.listsFail.set(false)
        rule.doubleTapInPlace("history.retry", within = "history.screen") { exists("history.session") }
        val rows = rule.onAllNodesWithTag("history.session").fetchSemanticsNodes().map { it.boundsInRoot }
        assertTrue("$button is over one of $rows", rows.any { button.center in it })
        assertFalse("It opened", exists("sessionDetail.screen"))
    }

    /**
     * What couldn't be read goes from over the rows, one of them is deleted, it's put back, and there's a new one: each moves those under it,
     * and the second tap is on another by then.
     */
    @Test
    fun theSecondTapOnRowsThatMovedOpensNothing() {
        val seeded = LaunchArguments.parse(listOf("-seedSampleData"), debug = true).debugSession
        val screen =
            runBlocking {
                model.debugSession(checkNotNull(seeded))
                many((model.history(60) as BridgeResult.Ok).value, 60)
            }
        val month = screen.months.single()
        val newer = month.copy(rows = listOf(month.rows.first().copy(id = "newer")) + month.rows)
        var state by mutableStateOf(PageState(screen, BridgeProblem.Storage))
        var away by mutableStateOf(emptySet<String>())
        val moves =
            listOf(
                { state = PageState(screen, null) },
                { away = setOf(month.rows.first().id) },
                { away = emptySet() },
                { state = PageState(screen.copy(sessions = MANY + 1, months = listOf(newer)), null) },
            )
        val opened = mutableListOf<String>()
        val onHistory =
            OnHistory(
                session = {
                    opened += it
                    moves.getOrNull(opened.size - 1)?.invoke()
                },
            )
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                HistoryContent(state, away, historyPatterns(ZoneId.of("Europe/Oslo")), onHistory)
            }
        }
        for (taps in 1..moves.size) {
            rule.doubleTapInPlace("history.session", within = "history.screen", index = 3) { opened.size >= taps }
            assertEquals("$opened", taps, opened.size)
        }
    }

    /**
     * Enter has its menu, as a long press does, and has nothing else to do there: an activity doesn't open. Once it's gone the focus is on the
     * next row, and not on Back.
     */
    @Test
    fun aKeyboardDeletesAnActivity() {
        InstrumentationRegistry.getInstrumentation().setInTouchMode(false)
        host()
        val before = said("history.activity")

        fun enter(tag: String) {
            val node = rule.onAllNodesWithTag(tag)[0]
            node.performSemanticsAction(SemanticsActions.RequestFocus)
            rule.letADoubleTapPass()
            node.performKeyInput { pressKey(Key.Enter) }
        }
        enter("history.activity")
        waitFor("history.menu.delete")
        enter("history.menu.delete")
        waitFor("toast")
        assertFalse(before.first() in said("history.activity"))
        rule.waitForIdle()
        rule.onAllNodesWithTag("history.session")[0].assertIsFocused()
    }

    /** The button goes as it's pressed, and it had the focus. TalkBack would look for another place then, and the first is Back. */
    @Test
    fun theMessagesButtonsGiveAReadersFocusBack() {
        reader.turn(on = true)
        host()
        for (button in listOf("toast.undo", "toast.dismiss")) {
            reader.goTo(row(0))
            val next = said()[1]
            delete(0)
            waitFor(button)
            rule.waitUntil("It's on the next", 5_000) { reader.isOn(row(0)) }
            reader.goTo(rule.onNodeWithTag(button))
            rule.letADoubleTapPass()
            rule.onNodeWithTag(button).performClick()
            rule.waitUntil("$button has gone", 10_000) { !exists(button) }
            rule.waitUntil("It's on that again", 5_000) { reader.isOn(row(said().indexOf(next))) }
        }
    }

    /** The page alone, with [count] sessions, each of which goes as soon as it's deleted. */
    private fun alone(count: Int) {
        val seeded = LaunchArguments.parse(listOf("-seedSampleData"), debug = true).debugSession
        val screen =
            runBlocking {
                model.debugSession(checkNotNull(seeded))
                many((model.history(60) as BridgeResult.Ok).value, count)
            }
        var away by mutableStateOf(emptySet<String>())
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                HistoryContent(
                    PageState(screen, null),
                    away,
                    historyPatterns(ZoneId.of("Europe/Oslo")),
                    OnHistory(delete = { away = away + it.id }),
                )
            }
        }
    }

    private fun row(index: Int) = rule.onAllNodesWithTag("history.session")[index]

    /** Deletes the row at [index] as a reader does, by its action. */
    private fun delete(index: Int) {
        val actions = row(index).fetchSemanticsNode().config[SemanticsActions.CustomActions]
        rule.runOnUiThread { assertTrue(actions.single().action()) }
        rule.waitForIdle()
    }

    /** The row after it, from the last the one before it, and from the only one what comes in its place: never Back, which leaves the page. */
    @Test
    fun theFocusOfARowThatGoesStaysOnThePage() {
        InstrumentationRegistry.getInstrumentation().setInTouchMode(false)
        alone(3)
        row(0).performSemanticsAction(SemanticsActions.RequestFocus)
        delete(0)
        row(0).assertIsFocused()
        row(1).performSemanticsAction(SemanticsActions.RequestFocus)
        delete(1)
        row(0).assertIsFocused()
        delete(0)
        rule.onNodeWithTag("history.empty").assertIsFocused()
    }

    /** A reader's isn't a keyboard's, and has to be sent there itself. */
    @Test
    fun aReadersFocusStaysOnThePageToo() {
        reader.turn(on = true)
        alone(3)
        reader.goTo(row(0))
        delete(0)
        rule.waitUntil("It's on the next", 5_000) { reader.isOn(row(0)) }
        reader.goTo(row(1))
        delete(1)
        rule.waitUntil("It's on the one before", 5_000) { reader.isOn(row(0)) }
        delete(0)
        rule.waitUntil("It's on what's there instead", 5_000) { reader.isOn(rule.onNodeWithTag("history.empty")) }
    }

    /** The row at the foot is where a reader's swipes have it, all the way down. The next isn't drawn yet, and the message comes over it. */
    @Test
    fun aReadersFocusIsClearOfTheMessage() {
        reader.turn(on = true)
        host()
        val rows = rule.onAllNodes(hasTestTag("history.session") or hasTestTag("history.activity"))
        val foot =
            rule
                .onNodeWithTag("history.screen")
                .fetchSemanticsNode()
                .boundsInRoot.bottom
        val last = rows.fetchSemanticsNodes().indexOfLast { it.positionInRoot.y + it.size.height <= foot }
        reader.goTo(rows[last])
        val actions = rows[last].fetchSemanticsNode().config[SemanticsActions.CustomActions]
        rule.runOnUiThread { assertTrue(actions.single().action()) }
        waitFor("toast")
        rule.waitUntil("It's on the next", 5_000) { reader.isOn(rows[last]) }
        val over =
            rule
                .onNodeWithTag("toast")
                .fetchSemanticsNode()
                .boundsInRoot.top
        assertTrue("It's over the message", rows[last].fetchSemanticsNode().boundsInRoot.bottom <= over)
    }

    /** The message has its Undo still, and the row is still out. */
    @Test
    fun aDeleteSurvivesARotation() {
        host()
        val before = said()
        swipeTheFirst()
        waitFor("toast")
        restoring.emulateSavedInstanceStateRestore()
        waitFor("history.session")
        waitFor("toast")
        assertEquals(before[1], said().first())
        tap("toast.undo")
        rule.waitUntil("It's back", 10_000) { said().first() == before.first() }
    }

    /** At the root of a tab the running session's bar is at the foot, and the message stands on it. */
    @Test
    fun theMessageStandsOnTheSessionsBar() {
        host(fontScale = 2f, flags = listOf("-startSession"), first = "session.minimize")
        tap("session.minimize")
        waitFor("history.session")
        swipeTheFirst()
        waitFor("toast")
        Espresso.pressBack()
        waitFor("session.accessory")
        waitFor("toast")
        val bar = rule.onNodeWithTag("session.accessory").fetchSemanticsNode().boundsInRoot
        val message = rule.onNodeWithTag("toast").fetchSemanticsNode().boundsInRoot
        assertTrue("$message over $bar", message.bottom <= bar.top + 1f)
        rule.assertTextsUncut("toast")
        rule.assertTextsUncut("session.accessory")
    }

    @Test
    fun atTwiceTheFontNothingIsCut() {
        host(fontScale = 2f, width = 320.dp)
        rule.assertTextsUncut("history.counts")
        for (tag in listOf("history.session", "history.activity")) rule.assertUncut(tag)
    }

    private companion object {
        /** Noon in Oslo. */
        val NOON = Instant.parse("2026-12-16T11:00:00Z").toEpochMilli()

        const val MANY = 130
    }
}
