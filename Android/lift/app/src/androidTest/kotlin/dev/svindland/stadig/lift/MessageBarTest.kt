package dev.svindland.stadig.lift

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.MessageButton
import dev.svindland.stadig.design.RootPage
import dev.svindland.stadig.design.RootProblem
import dev.svindland.stadig.design.StadigTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** The message of what couldn't be saved, with another app's words and tags. What Lift's root says with it is [RootProblemTest]'s. */
class MessageBarTest {
    @get:Rule
    val rule = createComposeRule()

    private var problem by mutableStateOf(Any())
    private val taps = mutableListOf<String>()

    private fun host(fontScale: Float? = null) {
        rule.setContent {
            val base = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(base.density, fontScale ?: base.fontScale)) {
                StadigTheme(accent = Ink.macro) {
                    val said =
                        RootProblem(
                            problem,
                            WORDS,
                            testTag = "other.problem",
                            dismiss = MessageButton("Leave it", "other.leave") { taps += "leave" },
                            tryAgain = MessageButton("Send again", "other.again") { taps += "again" },
                        )
                    RootPage(said, undo = null, Modifier.requiredWidth(320.dp)) {}
                }
            }
        }
        rule.waitForIdle()
    }

    private fun spoken() =
        rule.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.LiveRegion), useUnmergedTree = true)

    @Test
    fun itsWordsAndButtonsAreTheApps() {
        host()
        spoken().assertCountEquals(1)
        assertEquals(listOf(WORDS), spoken()[0].fetchSemanticsNode().config[SemanticsProperties.Text].map { it.text })
        assertEquals(RowWords(listOf("Leave it")), rule.rowWords("other.leave"))
        assertEquals(RowWords(listOf("Send again")), rule.rowWords("other.again"))
        rule.letADoubleTapPass()
        rule.onNodeWithTag("other.leave").performClick()
        rule.onNodeWithTag("other.again").performClick()
        rule.runOnIdle { assertEquals(listOf("leave", "again"), taps) }
    }

    /** The same words for something else that failed: a reader says them again, and a tap made as they come was for what was there. */
    @Test
    fun theNextFailureIsANewMessage() {
        host()
        rule.letADoubleTapPass()
        val first = spoken()[0].fetchSemanticsNode().id
        rule.runOnUiThread { problem = Any() }
        rule.waitForIdle()
        assertNotEquals("It's the same place, so nothing is said", first, spoken()[0].fetchSemanticsNode().id)
        val at =
            rule
                .onNodeWithTag("other.again")
                .fetchSemanticsNode()
                .boundsInRoot.center
        rule.onRoot().performTouchInput { click(at) }
        rule.runOnIdle { assertEquals(emptyList<String>(), taps) }
        rule.letADoubleTapPass()
        rule.onNodeWithTag("other.again").performClick()
        rule.runOnIdle { assertEquals(listOf("again"), taps) }
    }

    @Test
    fun nothingIsCutAtTwiceTheText() {
        host(fontScale = 2f)
        rule.assertUncut("other.problem")
    }

    private var refused by mutableStateOf(false)

    /**
     * What an app says as its root does: something that can be tried again, and once it's [refused] something that can't, with the same
     * words so that only the button is another. Trying again is what has it refused.
     */
    private fun hostOneThatIsRefused(fontScale: Float) {
        rule.setContent {
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, fontScale)) {
                StadigTheme(accent = Ink.macro) {
                    val again =
                        MessageButton("Try again", "other.again") {
                            taps += "again"
                            refused = true
                        }
                    val said =
                        RootProblem(
                            refused,
                            WORDS,
                            testTag = "other.problem",
                            dismiss = MessageButton("Dismiss", "other.leave") { taps += "leave" },
                            tryAgain = again.takeUnless { refused },
                        )
                    RootPage(said, undo = null, Modifier.requiredWidth(320.dp)) {
                        Box(Modifier.fillMaxSize().testTag("page").clickable { taps += "page" })
                    }
                }
            }
        }
        rule.waitForIdle()
    }

    private fun place(tag: String) = rule.onNodeWithTag(tag).fetchSemanticsNode().boundsInRoot

    /** Dismiss is the last, so it's in one place whether Try again is before it or not. */
    private fun assertDismissStaysWithoutTryAgain(fontScale: Float) {
        hostOneThatIsRefused(fontScale)
        val dismiss = place("other.leave")
        val again = place("other.again")
        assertTrue("Try again at $again is before Dismiss at $dismiss", again.right <= dismiss.left)
        rule.assertUncut("other.problem")
        rule.runOnUiThread { refused = true }
        rule.waitForIdle()
        rule.onNodeWithTag("other.again").assertDoesNotExist()
        assertEquals("Dismiss", dismiss, place("other.leave"))
        rule.assertUncut("other.problem")
        // Where Try again was there's nothing to press, however late the tap.
        rule.letADoubleTapPass()
        rule.onRoot().performTouchInput { click(again.center) }
        rule.runOnIdle { assertEquals(emptyList<String>(), taps) }
        rule.onNodeWithTag("other.leave").performClick()
        rule.runOnIdle { assertEquals(listOf("leave"), taps) }
    }

    @Test
    fun whatCantBeTriedAgainHasDismissWhereItWas() = assertDismissStaysWithoutTryAgain(fontScale = 1f)

    @Test
    fun soItHasAtTwiceTheText() = assertDismissStaysWithoutTryAgain(fontScale = 2f)

    /** The second tap of a double tap on Try again, when the answer is one that can't be: it isn't for the new message. */
    @Test
    fun aSecondTapAsItsRefusedPressesNothing() {
        hostOneThatIsRefused(fontScale = 1f)
        rule.letADoubleTapPass()
        val again = place("other.again").center
        rule.onRoot().performTouchInput { click(again) }
        rule.waitForIdle()
        val dismiss = place("other.leave").center
        for (at in listOf(again, dismiss)) rule.onRoot().performTouchInput { click(at) }
        rule.runOnIdle { assertEquals(listOf("again"), taps) }
        rule.letADoubleTapPass()
        rule.onNodeWithTag("other.leave").performClick()
        rule.runOnIdle { assertEquals(listOf("again", "leave"), taps) }
    }

    /** Without its other button the same message can have another height, and the page's foot goes with it. */
    @Test
    fun aSecondTapAsItsRefusedDoesntPressThePageEither() {
        hostOneThatIsRefused(fontScale = 1f)
        rule.letADoubleTapPass()
        val foot = place("page").bottom
        rule.runOnUiThread { refused = true }
        rule.waitForIdle()
        assertNotEquals("The page's foot has moved", foot, place("page").bottom)
        val last = place("page").bottomCenter - Offset(0f, 2f)
        rule.onRoot().performTouchInput { click(last) }
        rule.runOnIdle { assertEquals(emptyList<String>(), taps) }
        rule.letADoubleTapPass()
        rule.onRoot().performTouchInput { click(last) }
        rule.runOnIdle { assertEquals(listOf("page"), taps) }
    }

    private companion object {
        const val WORDS = "Couldn't save Yogurt, Greek, plain, nonfat"
    }
}
