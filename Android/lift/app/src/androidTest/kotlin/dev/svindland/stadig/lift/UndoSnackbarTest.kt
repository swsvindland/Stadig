package dev.svindland.stadig.lift

import android.accessibilityservice.AccessibilityServiceInfo
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.AccessibilityManager
import androidx.compose.ui.platform.LocalAccessibilityManager
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.UndoSnackbarHost
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.filterNotNull
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** The snackbar with Undo both apps have, with made-up words, shown as the apps show it: the newest takes the place of the one before. */
class UndoSnackbarTest {
    @get:Rule
    val rule = createComposeRule()

    private val state = SnackbarHostState()
    private val words = MutableStateFlow<String?>(null)
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private var exploring = false
    private val results = mutableListOf<Pair<String, SnackbarResult>>()

    private fun host(
        fontScale: Float? = null,
        manager: AccessibilityManager? = null,
    ) = rule.setContent {
        val base = LocalDensity.current
        CompositionLocalProvider(
            LocalDensity provides Density(base.density, fontScale ?: base.fontScale),
            LocalAccessibilityManager provides manager,
        ) {
            LaunchedEffect(Unit) {
                words.filterNotNull().collectLatest {
                    results += it to state.showSnackbar(it, "Undo", duration = SnackbarDuration.Long)
                }
            }
            StadigTheme(accent = Ink.lift) {
                Box(Modifier.requiredWidth(320.dp).fillMaxSize()) {
                    UndoSnackbarHost(state, Modifier.align(Alignment.BottomCenter))
                }
            }
        }
    }

    private fun say(what: String) {
        rule.runOnUiThread { words.value = what }
        rule.waitUntil(timeoutMillis = 10_000) { shown(what) == 1 }
        rule.waitForIdle()
    }

    private fun shown(what: String) = rule.onAllNodesWithText(what).fetchSemanticsNodes().size

    @Test
    fun itsWordsAreSaidOnceAndTheActionIsAButtonOfItsOwn() {
        host()
        say(FIRST)
        rule.onAllNodesWithText(FIRST).assertCountEquals(1)
        assertEquals(listOf(FIRST), rule.rowWords("toast.message").words)
        // One place speaks as it comes. A second, on the words, would have them said twice.
        rule
            .onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.LiveRegion), useUnmergedTree = true)
            .assertCountEquals(1)
        assertEquals(RowWords(listOf("Undo")), rule.rowWords("toast.undo"))
    }

    @Test
    fun theActionIsTakenAndItGoes() {
        host()
        say(FIRST)
        rule.letADoubleTapPass()
        rule.onNodeWithTag("toast.undo").performClick()
        rule.waitUntil(timeoutMillis = 10_000) { shown(FIRST) == 0 }
        assertEquals(listOf(FIRST to SnackbarResult.ActionPerformed), results)
    }

    /** One at a time: the newer takes the older's place at once, and Undo is the newer's. */
    @Test
    fun aNewerOneTakesItsPlace() {
        host()
        say(FIRST)
        say(SECOND)
        rule.onAllNodesWithText(FIRST).assertCountEquals(0)
        rule.onAllNodesWithTag("toast.undo").assertCountEquals(1)
        rule.letADoubleTapPass()
        rule.onNodeWithTag("toast.undo").performClick()
        rule.waitUntil(timeoutMillis = 10_000) { shown(SECOND) == 0 }
        assertEquals(listOf(SECOND to SnackbarResult.ActionPerformed), results)
    }

    /** It comes up over what was tapped to bring it: the second tap of a double tap there isn't an Undo. */
    @Test
    fun aTapMadeAsItComesIsntAnUndo() {
        host()
        rule.runOnUiThread { words.value = FIRST }
        rule.waitUntil(timeoutMillis = 10_000) { shown(FIRST) == 1 }
        val at =
            rule
                .onNodeWithTag("toast.undo")
                .fetchSemanticsNode()
                .boundsInRoot.center
        rule.onRoot().performTouchInput { click(at) }
        rule.waitForIdle()
        assertEquals(emptyList<Any>(), results)
        rule.onNodeWithTag("toast.undo").assertIsDisplayed()
        // The same for the one that takes its place: the tap was for the first one's Undo.
        rule.letADoubleTapPass()
        rule.runOnUiThread { words.value = SECOND }
        rule.waitUntil(timeoutMillis = 10_000) { shown(SECOND) == 1 }
        rule.onRoot().performTouchInput { click(at) }
        rule.waitForIdle()
        assertEquals(emptyList<Any>(), results)
    }

    @Test
    fun nothingIsCutAtTwiceTheText() {
        host(fontScale = 2f)
        for (what in listOf(SECOND, FIRST)) {
            say(what)
            rule.assertUncut("toast.message")
            rule.assertUncut("toast.undo")
            val bar = rule.onNodeWithTag("toast").fetchSemanticsNode().boundsInRoot
            val words = rule.onNodeWithTag("toast.message").fetchSemanticsNode().boundsInRoot
            val undo = rule.onNodeWithTag("toast.undo").fetchSemanticsNode()
            assertInside("Undo", undo.boundsInRoot, bar)
            val air = with(rule.density) { 8.dp.toPx() }
            assertTrue("The words at $words are against the edge of $bar", words.top - bar.top >= air)
            assertTrue("The words at $words run into Undo", !words.overlaps(undo.boundsInRoot))
            val least = with(rule.density) { 48.dp.toPx() }
            val touch = undo.touchBoundsInRoot
            assertTrue("Undo is $touch", touch.width >= least && touch.height >= least)
        }
    }

    /** A screen reader's user has to hear the words, find the button and press it, and TalkBack asks Android for no more than ten seconds. */
    @Test
    fun withAScreenReaderItWaitsToBeAnswered() {
        exploreByTouch(true)
        host()
        say(FIRST)
        rule.mainClock.advanceTimeBy(300_000)
        rule.onNodeWithTag("toast.undo").assertIsDisplayed().performClick()
        rule.waitUntil(timeoutMillis = 10_000) { shown(FIRST) == 0 }
        assertEquals(listOf(FIRST to SnackbarResult.ActionPerformed), results)
    }

    /** Has the test's own accessibility service ask for what TalkBack does: that a touch says what's under it, and doesn't press it. */
    private fun exploreByTouch(on: Boolean) {
        val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
        val flag = AccessibilityServiceInfo.FLAG_REQUEST_TOUCH_EXPLORATION_MODE
        automation.serviceInfo =
            automation.serviceInfo.apply { flags = if (on) flags or flag else flags and flag.inv() }
        val manager = context.getSystemService(android.view.accessibility.AccessibilityManager::class.java)
        rule.waitUntil(timeoutMillis = 10_000) { manager.isTouchExplorationEnabled == on }
        exploring = on
    }

    @After
    fun stopExploring() {
        if (exploring) exploreByTouch(false)
    }

    /** Ten seconds, unless the person has asked Android for longer to act. */
    @Test
    fun itStaysAsLongAsThePersonAsks() {
        val asked = mutableListOf<Boolean>()
        host(
            manager =
                object : AccessibilityManager {
                    override fun calculateRecommendedTimeoutMillis(
                        originalTimeoutMillis: Long,
                        containsIcons: Boolean,
                        containsText: Boolean,
                        containsControls: Boolean,
                    ): Long {
                        asked += containsControls
                        return originalTimeoutMillis * 6
                    }
                },
        )
        say(FIRST)
        rule.mainClock.advanceTimeBy(50_000)
        rule.onNodeWithTag("toast.undo").assertIsDisplayed()
        assertEquals("It's asked for something with a control in it", listOf(true), asked)
        rule.mainClock.advanceTimeBy(12_000)
        rule.waitUntil(timeoutMillis = 10_000) { shown(FIRST) == 0 }
        assertEquals(listOf(FIRST to SnackbarResult.Dismissed), results)
    }

    @Test
    fun itGoesByItselfAfterTenSeconds() {
        host()
        say(FIRST)
        rule.mainClock.advanceTimeBy(8_000)
        rule.onNodeWithTag("toast.undo").assertIsDisplayed()
        rule.mainClock.advanceTimeBy(3_000)
        rule.waitUntil(timeoutMillis = 10_000) { shown(FIRST) == 0 }
        assertEquals(listOf(FIRST to SnackbarResult.Dismissed), results)
    }

    private companion object {
        const val FIRST = "Deleted Tuesday's long upper-body session, with its 24 sets"
        const val SECOND = "Deleted"
    }
}
