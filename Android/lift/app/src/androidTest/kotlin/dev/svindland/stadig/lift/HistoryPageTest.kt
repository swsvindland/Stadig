package dev.svindland.stadig.lift

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeLeft
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.test.espresso.Espresso
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.shared.HistoryScreen
import dev.svindland.stadig.lift.shared.LiftAppBridge
import dev.svindland.stadig.lift.shared.LiftAppModel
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
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong

/** The real Swift bridge, except that a delete waits or fails while a test says so, and the history is [made] into what no launch has. */
private class HistoryMade(
    private val real: LiftAppBridge,
) : LiftAppBridge by real {
    val deletesFail = AtomicBoolean(false)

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
    val rule = createComposeRule()

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val bridge = HistoryMade(RealLiftAppBridge("", inMemory = true))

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

    /** Sixty at a time, each lot asked for as the end of the last comes near. */
    @Test
    fun scrollingReachesTheOldest() {
        bridge.made = { screen, limit ->
            val month = screen.months.first()
            val row = month.rows.first { it.kind == "session" }
            val rows = List(MANY) { row.copy(id = "row $it", title = "Session ${MANY - it}") }
            screen.copy(
                sessions = MANY,
                activities = 0,
                months = listOf(month.copy(count = MANY, rows = rows.take(limit))),
                more = limit < MANY,
            )
        }
        host()
        rule.waitUntil("The oldest is reached", 60_000) {
            rule.onNodeWithTag("history.screen").performTouchInput { swipeUp(durationMillis = 100) }
            rule.waitForIdle()
            said().any { ", Session 1, " in it }
        }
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
