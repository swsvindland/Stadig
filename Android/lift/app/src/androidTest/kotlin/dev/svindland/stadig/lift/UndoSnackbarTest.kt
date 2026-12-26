package dev.svindland.stadig.lift

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.AccessibilityManager
import androidx.compose.ui.platform.LocalAccessibilityManager
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalUndoAction
import dev.svindland.stadig.design.RootPage
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.UndoMessage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/**
 * The snackbar with Undo both apps have, with made-up words, called as the apps call it: the root is given the newest thing there is to
 * say, from an app that keeps it until it's told that it has gone.
 */
class UndoSnackbarTest {
    @get:Rule
    val reader = ReaderRule()

    @get:Rule
    val rule = createComposeRule()

    /** What an app's model keeps of the last thing done. */
    private data class Receipt(
        val id: Int,
        val words: String,
        val undo: String? = "Undo",
    )

    private var newest by mutableStateOf<Receipt?>(null)

    /** How often the screen has been drawn again: each time, the message is made anew. */
    private var drawn by mutableStateOf(0)

    /** What the app was told, in order. */
    private val told = mutableListOf<String>()

    @Composable
    private fun App(
        fontScale: Float?,
        manager: AccessibilityManager?,
    ) {
        val base = LocalDensity.current
        CompositionLocalProvider(
            LocalDensity provides Density(base.density, fontScale ?: base.fontScale),
            LocalAccessibilityManager provides manager,
        ) {
            StadigTheme(accent = Ink.lift) {
                val time = drawn
                val message =
                    newest?.let { receipt ->
                        UndoMessage(
                            receipt,
                            receipt.words,
                            receipt.undo,
                            dismiss = "Dismiss",
                            onUndo = { told += "undo ${receipt.id}" + if (time > 0) " at $time" else "" },
                            onGone = {
                                told += "gone ${receipt.id}"
                                if (newest == receipt) newest = null
                            },
                        )
                    }
                RootPage(problem = null, message, Modifier.requiredWidth(320.dp)) {
                    val undo = LocalUndoAction.current
                    Box(Modifier.size(48.dp).testTag("row").semantics { customActions = listOfNotNull(undo()) })
                }
            }
        }
    }

    private fun host(
        fontScale: Float? = null,
        manager: AccessibilityManager? = null,
    ) = rule.setContent { App(fontScale, manager) }

    private fun say(receipt: Receipt) {
        rule.runOnUiThread { newest = receipt }
        rule.waitUntil(timeoutMillis = 10_000) { shown(receipt.words) == 1 }
        rule.waitForIdle()
    }

    private fun shown(what: String) = rule.onAllNodesWithText(what).fetchSemanticsNodes().size

    private fun shows(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun centre(tag: String) =
        rule
            .onNodeWithTag(tag)
            .fetchSemanticsNode()
            .boundsInRoot.center

    /** Longer than it takes to fade. */
    private fun letItFade() = rule.mainClock.advanceTimeBy(500)

    @Test
    fun itsWordsAreSaidOnceAndTheActionIsAButtonOfItsOwn() {
        host()
        say(FIRST)
        rule.onAllNodesWithText(FIRST.words).assertCountEquals(1)
        assertEquals(listOf(FIRST.words), rule.rowWords("toast.message").words)
        // One place speaks as it comes. A second, on the words, would have them said twice.
        rule
            .onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.LiveRegion), useUnmergedTree = true)
            .assertCountEquals(1)
        assertEquals(RowWords(listOf("Undo")), rule.rowWords("toast.undo"))
        assertEquals("It goes by itself, so there's nothing to dismiss", false, shows("toast.dismiss"))
    }

    @Test
    fun theActionIsTakenAndItGoes() {
        host()
        say(FIRST)
        rule.letADoubleTapPass()
        rule.onNodeWithTag("toast.undo").performClick()
        letItFade()
        assertEquals(0, shown(FIRST.words))
        assertEquals(listOf("undo 1", "gone 1"), told)
    }

    /**
     * What a row can offer a reader, who has the message after everything on the page. It's the Undo of the message that's up: one kept from
     * the message before it does nothing, and it's gone with the message.
     */
    @Test
    fun aRowCanHaveTheUndoToo() {
        host()

        fun actions() = rule.onNodeWithTag("row").fetchSemanticsNode().config[SemanticsActions.CustomActions]
        assertEquals("Nothing to undo yet", 0, actions().size)
        say(FIRST)
        val old = actions().single()
        say(SECOND)
        val undo = actions().single()
        assertEquals("Undo", undo.label)
        rule.runOnUiThread {
            assertFalse("The one before has gone", old.action())
            assertTrue("It's pressed", undo.action())
            assertFalse("And once", undo.action())
        }
        letItFade()
        assertEquals(listOf("undo 2", "gone 2"), told)
        assertEquals("Nothing to undo any more", 0, actions().size)
        say(Receipt(3, "Weighed in", undo = null))
        assertEquals("Nothing to take back", 0, actions().size)
    }

    /** The app has it at the press itself, with nothing in between: what it says next, on the heels of that, comes too late to stop it. */
    @Test
    fun undoIsTheAppsAtThePress() {
        host()
        say(FIRST)
        val undo = rule.onNodeWithTag("toast.undo").fetchSemanticsNode()
        val press = checkNotNull(undo.config[SemanticsActions.OnClick].action)
        val atOnce =
            rule.runOnUiThread {
                assertTrue("It's pressed", press())
                newest = SECOND
                told.toList()
            }
        assertEquals(listOf("undo 1", "gone 1"), atOnce)
        rule.waitUntil(timeoutMillis = 10_000) { shown(SECOND.words) == 1 }
        assertEquals(atOnce, told)
    }

    /** One at a time: the newer takes the older's place at once, and Undo is the newer's. */
    @Test
    fun aNewerOneTakesItsPlace() {
        host()
        say(FIRST)
        rule.runOnUiThread { newest = SECOND }
        letItFade()
        assertEquals(listOf(0, 1), listOf(shown(FIRST.words), shown(SECOND.words)))
        rule.onAllNodesWithTag("toast.undo").assertCountEquals(1)
        rule.letADoubleTapPass()
        rule.onNodeWithTag("toast.undo").performClick()
        letItFade()
        assertEquals(listOf("undo 2", "gone 2"), told)
    }

    /** The same drink logged twice: the second has its own ten seconds, and its own Undo. */
    @Test
    fun theSameWordsTwiceAreTwoMessages() {
        host()
        say(FIRST)
        rule.mainClock.advanceTimeBy(8_000)
        rule.runOnUiThread { newest = FIRST.copy(id = 7) }
        rule.mainClock.advanceTimeBy(8_000)
        assertEquals(1, shown(FIRST.words))
        rule.onNodeWithTag("toast.undo").performClick()
        letItFade()
        assertEquals(listOf("undo 7", "gone 7"), told)
    }

    /** The message is made anew whenever the screen is drawn. Its time goes on, and what it does is what it was last made with. */
    @Test
    fun drawnAgainItIsStillTheSameMessage() {
        host()
        say(FIRST)
        rule.mainClock.advanceTimeBy(8_000)
        rule.runOnUiThread { drawn = 1 }
        rule.waitForIdle()
        rule.onNodeWithTag("toast.undo").performClick()
        assertEquals(listOf("undo 1 at 1", "gone 1"), told)
        letItFade()
        say(SECOND)
        rule.mainClock.advanceTimeBy(8_000)
        rule.runOnUiThread { drawn = 2 }
        rule.mainClock.advanceTimeBy(3_000)
        assertEquals(0, shown(SECOND.words))
    }

    @Test
    fun theAppTakesItDown() {
        host()
        say(FIRST)
        rule.runOnUiThread { newest = null }
        letItFade()
        assertEquals(0, shown(FIRST.words))
        rule.mainClock.advanceTimeBy(20_000)
        assertEquals(emptyList<String>(), told)
    }

    /** A rotation: what the app still has to say is said by the new activity, and nobody is told that it has gone. */
    @Test
    fun aRecreateSaysItAgain() {
        val restoration = StateRestorationTester(rule)
        restoration.setContent { App(fontScale = null, manager = null) }
        say(FIRST)
        rule.mainClock.advanceTimeBy(8_000)
        restoration.emulateSavedInstanceStateRestore()
        rule.mainClock.advanceTimeBy(8_000)
        assertEquals(1, shown(FIRST.words))
        assertEquals(emptyList<String>(), told)
        rule.onNodeWithTag("toast.undo").performClick()
        assertEquals(listOf("undo 1", "gone 1"), told)
    }

    /** It comes up over what was tapped to bring it: the second tap of a double tap there isn't an Undo. */
    @Test
    fun aTapMadeAsItComesIsntAnUndo() {
        host()
        rule.runOnUiThread { newest = FIRST }
        rule.waitUntil(timeoutMillis = 10_000) { shown(FIRST.words) == 1 }
        val at = centre("toast.undo")
        rule.onRoot().performTouchInput { click(at) }
        rule.waitForIdle()
        assertEquals(emptyList<String>(), told)
        // The same for the one that takes its place: the tap was for the first one's Undo.
        rule.letADoubleTapPass()
        rule.runOnUiThread { newest = SECOND }
        rule.waitUntil(timeoutMillis = 10_000) { shown(SECOND.words) == 1 }
        rule.onRoot().performTouchInput { click(at) }
        rule.waitForIdle()
        assertEquals(emptyList<String>(), told)
    }

    @Test
    fun nothingIsCutAtTwiceTheText() {
        host(fontScale = 2f)
        for (what in listOf(SECOND, FIRST)) assertAllShown(what, "toast.undo")
    }

    @Test
    fun norWithDismissBesideIt() {
        reader.turn(on = true)
        host(fontScale = 2f)
        for (what in listOf(SECOND, FIRST)) assertAllShown(what, "toast.undo", "toast.dismiss")
    }

    private fun assertAllShown(
        what: Receipt,
        vararg buttons: String,
    ) {
        say(what)
        rule.assertUncut("toast.message")
        val bar = rule.onNodeWithTag("toast").fetchSemanticsNode().boundsInRoot
        val words = rule.onNodeWithTag("toast.message").fetchSemanticsNode().boundsInRoot
        val air = with(rule.density) { 8.dp.toPx() }
        assertTrue("The words at $words are against the edge of $bar", words.top - bar.top >= air)
        for (tag in buttons) {
            rule.assertUncut(tag)
            val button = rule.onNodeWithTag(tag).fetchSemanticsNode()
            assertInside(tag, button.boundsInRoot, bar)
            assertTrue("The words at $words run into $tag", !words.overlaps(button.boundsInRoot))
            val least = with(rule.density) { 48.dp.toPx() }
            val touch = button.touchBoundsInRoot
            assertTrue("$tag is $touch", touch.width >= least && touch.height >= least)
        }
    }

    /** A screen reader's user has to hear the words, find the button and press it, and TalkBack asks Android for no more than ten seconds. */
    @Test
    fun withAScreenReaderItWaitsToBeAnswered() {
        reader.turn(on = true)
        host()
        say(FIRST)
        rule.mainClock.advanceTimeBy(300_000)
        rule.onNodeWithTag("toast.undo").performClick()
        letItFade()
        assertEquals(0, shown(FIRST.words))
        assertEquals(listOf("undo 1", "gone 1"), told)
    }

    /** What waits to be answered can be sent away without taking anything back. */
    @Test
    fun withAScreenReaderItCanBeDismissed() {
        reader.turn(on = true)
        host()
        say(FIRST)
        assertEquals(RowWords(listOf("Dismiss")), rule.rowWords("toast.dismiss"))
        rule.letADoubleTapPass()
        rule.onNodeWithTag("toast.dismiss").performClick()
        letItFade()
        assertEquals(0, shown(FIRST.words))
        assertEquals(listOf("gone 1"), told)
    }

    /** Whether it waits, and whether it can be dismissed, are settled together as it comes: it still can be when the reader has gone. */
    @Test
    fun withTheReaderTurnedOffItCanStillBeDismissed() {
        reader.turn(on = true)
        host()
        say(FIRST)
        reader.turn(on = false)
        rule.runOnUiThread { drawn = 1 }
        rule.mainClock.advanceTimeBy(300_000)
        assertEquals(1, shown(FIRST.words))
        rule.onNodeWithTag("toast.dismiss").performClick()
        letItFade()
        assertEquals(0, shown(FIRST.words))
        assertEquals(listOf("gone 1"), told)
    }

    /** Android's answer for how long something stays, and what it was asked about. */
    private class Asks(
        val answer: (Long) -> Long,
    ) : AccessibilityManager {
        val controls = mutableListOf<Boolean>()

        override fun calculateRecommendedTimeoutMillis(
            originalTimeoutMillis: Long,
            containsIcons: Boolean,
            containsText: Boolean,
            containsControls: Boolean,
        ): Long {
            controls += containsControls
            return answer(originalTimeoutMillis)
        }
    }

    /** Ten seconds, unless the person has asked Android for longer to act. */
    @Test
    fun itStaysAsLongAsThePersonAsks() {
        val asks = Asks { it * 6 }
        host(manager = asks)
        say(FIRST)
        rule.mainClock.advanceTimeBy(58_000)
        assertEquals(1, shown(FIRST.words))
        assertEquals("It's asked for something with a control in it", listOf(true), asks.controls)
        rule.mainClock.advanceTimeBy(3_000)
        assertEquals(0, shown(FIRST.words))
        assertEquals(listOf("gone 1"), told)
    }

    @Test
    fun whoAsksForNoEndGetsDismissToo() {
        host(manager = Asks { Long.MAX_VALUE })
        say(FIRST)
        rule.mainClock.advanceTimeBy(300_000)
        rule.onNodeWithTag("toast.dismiss").performClick()
        letItFade()
        assertEquals(0, shown(FIRST.words))
        assertEquals(listOf("gone 1"), told)
    }

    @Test
    fun itGoesByItselfAfterTenSeconds() {
        host()
        say(FIRST)
        rule.mainClock.advanceTimeBy(8_000)
        assertEquals(1, shown(FIRST.words))
        rule.mainClock.advanceTimeBy(3_000)
        assertEquals(0, shown(FIRST.words))
        assertEquals(listOf("gone 1"), told)
    }

    /** A weight that was saved has nothing to take back. There's nothing to press, so with a reader on it goes by itself too. */
    @Test
    fun withNothingToTakeBackItOnlySaysSo() {
        reader.turn(on = true)
        host()
        say(Receipt(3, "Weighed in", undo = null))
        rule.assertUncut("toast.message")
        assertEquals(listOf(false, false), listOf(shows("toast.undo"), shows("toast.dismiss")))
        rule.mainClock.advanceTimeBy(11_000)
        assertEquals(0, shown("Weighed in"))
        assertEquals(listOf("gone 3"), told)
    }

    private companion object {
        val FIRST = Receipt(1, "Deleted Tuesday's long upper-body session, with its 24 sets")
        val SECOND = Receipt(2, "Deleted")
    }
}
