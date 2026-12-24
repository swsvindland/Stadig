package dev.svindland.stadig.lift

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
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
import dev.svindland.stadig.design.ProblemBar
import dev.svindland.stadig.design.StadigTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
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
                    Box(Modifier.requiredWidth(320.dp).fillMaxSize(), contentAlignment = Alignment.BottomCenter) {
                        ProblemBar(
                            problem,
                            WORDS,
                            testTag = "other.problem",
                            dismiss = MessageButton("Leave it", "other.leave") { taps += "leave" },
                            tryAgain = MessageButton("Send again", "other.again") { taps += "again" },
                        )
                    }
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

    private companion object {
        const val WORDS = "Couldn't save Yogurt, Greek, plain, nonfat"
    }
}
