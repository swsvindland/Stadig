package dev.svindland.stadig.lift

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.test.espresso.Espresso
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.session.SessionDockPlaceholder
import dev.svindland.stadig.lift.session.SessionPage
import dev.svindland.stadig.lift.shared.DebugSession
import dev.svindland.stadig.lift.shared.LiftAppBridge
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.LiveSessionScreen
import dev.svindland.stadig.lift.shared.LiveSessionViewModel
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.lift.shared.SessionRequest
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.DeviceZone
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.concurrent.atomic.AtomicBoolean

/** The real Swift bridge, except that session answers, when told to, fail: the one case a real store won't make on cue. */
private class FailsNextSession(
    private val real: LiftAppBridge,
) : LiftAppBridge by real {
    /** While set, every session answer fails: the page asks more than once (its first `show`, and the model's first status). */
    val failing = AtomicBoolean(false)

    override suspend fun session(
        request: SessionRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<LiveSessionScreen> =
        if (failing.get()) {
            BridgeResult.Failed(BridgeProblem.Storage)
        } else {
            real.session(request, nowMillis, zoneId)
        }
}

/**
 * The session's page on a device, over the real Swift app model in memory: a started session on Today's back stack, and the page
 * alone where a test needs a failing bridge or a larger font.
 */
class SessionPageTest {
    @get:Rule
    val rule = createComposeRule()

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var model: LiftAppModel? = null
    private var bridge: FailsNextSession? = null

    @After
    fun letGo() {
        model?.close()
        scope.cancel()
    }

    /** An onboarded model with a session started (`-skipOnboarding -startSession`, `-sessionAt` as given), over the real bridge. */
    private fun built(sessionAt: String? = null): LiftAppModel {
        val wrapped = FailsNextSession(RealLiftAppBridge("", inMemory = true))
        bridge = wrapped
        val made = LiftAppModel(wrapped, System::currentTimeMillis, DeviceZone.zone, scope, RestAlarm.None)
        model = made
        runBlocking {
            made.skipOnboarding()
            made.debugSession(DebugSession(startSession = true, sessionAt = sessionAt, gymSauna = false))
        }
        return made
    }

    /** The whole main screen over the started session: Today with the session's page on it. */
    private fun hostMain(
        sessionAt: String? = null,
        wide: Boolean = false,
    ) {
        val made = built(sessionAt)
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                // A screen wider than the phone's: 900 dp, centred on the window, which is as wide as an unfolded phone or a tablet.
                val frame = if (wide) Modifier.requiredWidth(900.dp).fillMaxHeight().testTag("wide") else Modifier
                Box(frame) { MainScreen(made, initial = listOf(TodayKey, SessionKey)) }
            }
        }
        waitFor("session.exerciseName")
    }

    /** The page alone, with a session view model of its own, so a test can have the bridge fail under it or the text be large. */
    private fun hostPage(
        failFirst: Boolean = false,
        fontScale: Float? = null,
    ) {
        val made = built()
        if (failFirst) checkNotNull(bridge).failing.set(true)
        rule.setContent {
            val base = LocalDensity.current
            CompositionLocalProvider(
                LocalDensity provides if (fontScale == null) base else Density(base.density, fontScale),
            ) {
                StadigTheme(accent = Ink.lift) {
                    val session = viewModel { LiveSessionViewModel(made, System::currentTimeMillis) }
                    SessionPage(
                        session,
                        onMinimize = {},
                        onEnded = {},
                        dock = { SessionDockPlaceholder(it) },
                        sheets = {},
                    )
                }
            }
        }
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    // The first call loads the Swift libraries: a slow emulator takes a while.
    private fun waitFor(
        tag: String,
        timeout: Long = 30_000,
    ) = rule.waitUntil(timeoutMillis = timeout) { exists(tag) }

    private fun words(
        tag: String,
        index: Int = 0,
    ): String =
        rule
            .onAllNodesWithTag(tag)[index]
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.Text)
            ?.joinToString { it.text }
            .orEmpty()

    private fun progress(): Float =
        checkNotNull(
            rule
                .onNodeWithTag(
                    "session.strip",
                ).fetchSemanticsNode()
                .config
                .getOrNull(SemanticsProperties.ProgressBarRangeInfo),
        ).current

    @Test
    fun thePageShowsTheFirstLift() {
        hostMain()
        rule.onNodeWithTag("session.screen").assertExists()
        assertTrue("The session has a title", words("session.title").isNotBlank())
        assertTrue("The first exercise has a name", words("session.exerciseName").isNotBlank())
        assertTrue("The eyebrow names what it is", words("session.eyebrow").isNotBlank())
        rule.onNodeWithTag("session.strip").assertExists()
        // A running clock in minutes and seconds, and the place in the session.
        assertTrue(
            "The clock reads ${words("session.clock")}",
            Regex("""^(\d+:)?\d+:\d\d$""").matches(words("session.clock")),
        )
        assertTrue(
            "The place reads ${words("session.place")}",
            Regex("""^exercise 1 of \d+$""").matches(words("session.place")),
        )
        rule.onNodeWithTag("session.minimize").assertExists()
        rule.onNodeWithTag("session.options").assertExists()
        // The dock's place is at the bottom.
        rule.onNodeWithTag("session.dock").assertExists()
    }

    @Test
    fun theColumnIsNoWiderThan560dp() {
        hostMain(wide = true)
        val screen = rule.onNodeWithTag("session.screen").fetchSemanticsNode().boundsInRoot
        val frame = rule.onNodeWithTag("wide").fetchSemanticsNode().boundsInRoot
        val limit = with(rule.density) { 560.dp.toPx() }
        val one = with(rule.density) { 1.dp.toPx() }
        assertTrue("The frame is ${frame.width} px, not wider than the column's cap $limit", frame.width > limit + one)
        assertTrue("The column is ${screen.width} px wide, over the $limit px cap", screen.width <= limit + 1f)
        assertTrue("The column is ${screen.width} px wide, not the cap $limit", screen.width >= limit - 1f)
        assertTrue(
            "The column's centre ${screen.center.x} is not the frame's ${frame.center.x}",
            kotlin.math.abs(screen.center.x - frame.center.x) <= one,
        )
    }

    @Test
    fun backMinimizesAndTodayResumes() {
        hostMain()
        val title = words("session.title")
        val exercise = words("session.exerciseName")
        Espresso.pressBack()
        // The session keeps running: Today says so, with its name, and offers Resume.
        waitFor("today.resumeSession")
        assertFalse("The page went", exists("session.screen"))
        assertEquals(title, words("today.heroTitle"))
        rule.onNodeWithTag("today.resumeSession").performClick()
        waitFor("session.exerciseName")
        assertEquals(title, words("session.title"))
        assertEquals("It is the same session, at the same lift", exercise, words("session.exerciseName"))
    }

    @Test
    fun aFailedPullShowsTryAgain() {
        hostPage(failFirst = true)
        waitFor("session.retry")
        assertFalse("There is no screen to show yet", exists("session.exerciseName"))
        // The store is back: Try again asks again and gets the session.
        checkNotNull(bridge).failing.set(false)
        rule.onNodeWithTag("session.retry").performClick()
        waitFor("session.exerciseName")
        assertFalse("The problem went with the answer", exists("session.retry"))
    }

    @Test
    fun skipExerciseMovesOn() {
        hostMain()
        val first = words("session.exerciseName")
        rule.onNodeWithTag("session.options").performClick()
        waitFor("session.skipExercise")
        rule.onNodeWithTag("session.skipExercise").performClick()
        rule.waitUntil(timeoutMillis = 10_000) {
            exists("session.exerciseName") &&
                words("session.exerciseName") != first
        }
        assertNotEquals(first, words("session.exerciseName"))
        assertTrue("The place moved on", words("session.place").startsWith("exercise 2 of"))
    }

    @Test
    fun aNewSessionsStripIsEmpty() {
        hostMain()
        assertEquals("Nothing is done yet", 0f, progress(), 0f)
    }

    @Test
    fun theStripCountsProgress() {
        // A session a set into its rest: some of it done, and never more than all.
        hostMain(sessionAt = "rest")
        val done = progress()
        assertTrue("A set logged moves the strip, not $done", done > 0f && done <= 1f)
    }

    @Test
    fun atTwiceTheFontNothingIsCutOff() {
        hostPage(fontScale = 2f)
        waitFor("session.exerciseName")
        for (tag in listOf("session.title", "session.eyebrow", "session.exerciseName")) assertUncut(tag)
        // The first set row, scrolled to: its words, its number and its chip all inside the screen.
        val rowTag = if (exists("session.setRow")) "session.setRow" else "session.loggedSet"
        rule.onAllNodesWithTag(rowTag)[0].performScrollTo()
        assertUncut(rowTag)
    }

    /** The node's bounds sit inside the screen's, and no text in it is laid out cut off. */
    private fun assertUncut(
        tag: String,
        index: Int = 0,
    ) {
        val root = rule.onRoot(useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        val node = rule.onAllNodesWithTag(tag, useUnmergedTree = true)[index].fetchSemanticsNode()
        assertInside(tag, node.boundsInRoot, root)
        var seen = 0

        fun walk(at: SemanticsNode) {
            val results = mutableListOf<TextLayoutResult>()
            val read = at.config.getOrNull(SemanticsActions.GetTextLayoutResult)?.action
            if (read != null) assertTrue("$tag: a text's layout can't be read", read(results))
            for (layout in results) {
                seen++
                assertFalse(
                    "$tag: '${layout.layoutInput.text.text}' is cut off (${layout.size} in ${layout.layoutInput.constraints})",
                    isCut(layout),
                )
            }
            at.children.forEach(::walk)
        }
        walk(node)
        assertTrue("$tag holds text to check", seen > 0)
    }

    /**
     * Whether a laid-out text lost any of itself: it ran past its lines' limit or its height, or a line is wider than the box it
     * got. (`hasVisualOverflow` says the width part of this for text that fills its box, but it compares the box with the
     * paragraph's constraint, so any short text that wraps its content reads as cut.)
     */
    private fun isCut(layout: TextLayoutResult): Boolean =
        layout.didOverflowHeight ||
            layout.multiParagraph.didExceedMaxLines ||
            (0 until layout.lineCount).any { layout.getLineRight(it) > layout.size.width + 0.5f }

    private fun assertInside(
        tag: String,
        inner: Rect,
        outer: Rect,
    ) {
        val inside =
            inner.left >= outer.left - 1 && inner.right <= outer.right + 1 && inner.top >= outer.top - 1 &&
                inner.bottom <= outer.bottom + 1
        assertTrue("$tag at $inner is outside the screen $outer", inside)
    }
}
