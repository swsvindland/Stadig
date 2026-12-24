package dev.svindland.stadig.lift

import android.app.Activity
import android.app.Instrumentation
import android.content.ActivityNotFoundException
import android.content.Intent
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsConfiguration
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.doubleClick
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.SourceRow
import dev.svindland.stadig.design.SourceTopicCard
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.shared.SourcesView
import dev.svindland.stadig.lift.shared.liftSources
import dev.svindland.stadig.lift.sources.SourcesLink
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/**
 * The Sources link and its sheet on a device, over Swift's own studies: what it lists, what a tap on one opens, and what is said
 * when no app can. That each page has the link, and opens its own, is that page's test.
 */
class SourcesTest {
    @get:Rule
    val rule = createComposeRule()

    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private var browser: Browser? = null

    @After
    fun letGo() {
        browser?.let(instrumentation::removeMonitor)
    }

    /** Stands where a browser would: notes each page asked for, and opens none, or answers with [refusal] while there is one. */
    private class Browser : Instrumentation.ActivityMonitor() {
        @Volatile
        var refusal: RuntimeException? = null

        @Volatile
        var asked: List<Intent> = emptyList()

        override fun onStartActivity(intent: Intent): Instrumentation.ActivityResult? {
            if (intent.action != Intent.ACTION_VIEW) return null
            refusal?.let { throw it }
            asked = asked + intent
            return Instrumentation.ActivityResult(Activity.RESULT_OK, null)
        }
    }

    private fun browser(refusal: RuntimeException? = null): Browser =
        Browser().also {
            it.refusal = refusal
            browser = it
            instrumentation.addMonitor(it)
        }

    private fun studies(screen: String): SourcesView =
        (runBlocking { liftSources(screen) } as BridgeResult.Ok<SourcesView>).value

    private fun open(screen: String) {
        rule.setContent { StadigTheme(accent = Ink.lift) { SourcesLink(screen) } }
        rule.onNodeWithTag("$screen.sources").performClick()
        waitFor("sources.sheet")
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    // The first call loads the Swift libraries: a slow emulator takes a while.
    private fun waitFor(
        tag: String,
        there: Boolean = true,
    ) = rule.waitUntil(timeoutMillis = 30_000) { exists(tag) == there }

    private fun config(
        tag: String,
        index: Int = 0,
    ): SemanticsConfiguration = rule.onAllNodesWithTag(tag)[index].fetchSemanticsNode().config

    /** The words of every node with [tag], top to bottom. */
    private fun listed(tag: String): List<List<String>> =
        rule.onAllNodesWithTag(tag).fetchSemanticsNodes().map { node ->
            node.config
                .getOrNull(SemanticsProperties.Text)
                .orEmpty()
                .map { it.text }
        }

    @Test
    fun theSheetListsAPagesTopicsAndTheirStudies() {
        val expected = studies("onboarding")
        open("onboarding")
        assertEquals(
            expected.topics.map { listOf(it.title.uppercase()) },
            listed("sources.topic"),
        )
        assertEquals(
            expected.topics
                .flatMap { it.citations }
                .map { listOf(it.title, "${it.authors} · ${it.published}") },
            listed("sources.citation"),
        )
    }

    @Test
    fun everySourceIsATapAway() {
        val expected = studies("heat")
        open("heat")
        assertEquals("The page's own first", expected.topics.size, listed("sources.topic").size)
        rule.onNodeWithTag("sources.all").performScrollTo().performClick()
        waitFor("sources.all", there = false)
        assertEquals(
            (expected.topics + expected.others).map { listOf(it.title.uppercase()) },
            listed("sources.topic"),
        )
    }

    @Test
    fun aStudyOpensWhereItIsPublished() {
        val browser = browser()
        val first = studies("summary").topics[0].citations[0]
        open("summary")
        rule.onAllNodesWithTag("sources.citation")[0].performScrollTo().performClick()
        rule.waitForIdle()
        assertEquals(listOf(first.url), browser.asked.map { it.dataString })
        assertFalse("Nothing is wrong", exists("sources.noApp"))
        assertTrue("The sheet is still there to come back to", exists("sources.sheet"))
    }

    @Test
    fun withNoAppForALinkTheSheetSaysSoAndWhereItIs() = saysWhereItIs(ActivityNotFoundException("No app opens it"))

    /** An app can take links and still not let another start it: it's as good as none, and never a crash. */
    @Test
    fun anAppThatMayNotBeOpenedIsSaidAsNoneIs() = saysWhereItIs(SecurityException("Not exported"))

    private fun saysWhereItIs(refusal: RuntimeException) {
        val browser = browser(refusal)
        val first = studies("summary").topics[0].citations[0]
        open("summary")
        rule.onAllNodesWithTag("sources.citation")[0].performScrollTo().performClick()
        waitFor("sources.noApp")
        val said = listed("sources.noApp").single().single()
        assertTrue("It gives the address: $said", said.contains(first.url))
        // One is installed since: the next tap opens it, and the line goes.
        browser.refusal = null
        rule.onAllNodesWithTag("sources.citation")[0].performScrollTo().performClick()
        waitFor("sources.noApp", there = false)
        assertEquals(listOf(first.url), browser.asked.map { it.dataString })
    }

    @Test
    fun aDoubleTapOpensAStudyOnce() {
        val browser = browser()
        val first = studies("summary").topics[0].citations[0]
        open("summary")
        val row = rule.onAllNodesWithTag("sources.citation")[0].performScrollTo()
        row.performTouchInput { doubleClick() }
        rule.waitForIdle()
        assertEquals(listOf(first.url), browser.asked.map { it.dataString })
        // Come back to, it opens again.
        Thread.sleep(700)
        row.performClick()
        rule.waitForIdle()
        assertEquals(listOf(first.url, first.url), browser.asked.map { it.dataString })
    }

    @Test
    fun aReaderHearsWhatIOSSays() {
        val first = studies("summary").topics[0].citations[0]
        rule.setContent { StadigTheme(accent = Ink.lift) { SourcesLink("summary") } }
        assertEquals(
            RowWords(listOf("Sources. The studies and guidelines behind these numbers")),
            rule.rowWords("summary.sources"),
        )
        assertEquals("Sources", rule.drawn("summary.sources"))
        rule.onNodeWithTag("summary.sources").assertHeightIsAtLeast(48.dp)
        rule.onNodeWithTag("summary.sources").performClick()
        waitFor("sources.citation")
        // A row's description and its texts are all read, so each word is in one of them: the texts, and "link" on the arrow.
        val study = config("sources.citation")
        assertEquals(
            listOf(first.title, "${first.authors} · ${first.published}"),
            study[SemanticsProperties.Text].map { it.text },
        )
        assertEquals(listOf("link"), study[SemanticsProperties.ContentDescription])
        assertTrue("A topic is a heading", config("sources.topic").contains(SemanticsProperties.Heading))
        rule.onAllNodesWithTag("sources.citation")[0].assertHeightIsAtLeast(48.dp)
    }

    @Test
    fun doneClosesTheSheetAndTheLinkOpensItAgain() {
        open("heat")
        rule.onNodeWithTag("sources.done").performClick()
        waitFor("sources.sheet", there = false)
        rule.onNodeWithTag("heat.sources").performClick()
        waitFor("sources.sheet")
    }

    @Test
    fun anAnswerThatFailsSaysSoAndTheNextTapAsksAgain() {
        var failing = true
        val expected = studies("heat")
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                SourcesLink("heat") {
                    if (failing) BridgeResult.Failed(BridgeProblem.Unexpected) else BridgeResult.Ok(expected)
                }
            }
        }
        rule.onNodeWithTag("heat.sources").performClick()
        waitFor("sources.problem")
        assertFalse("No empty sheet", exists("sources.sheet"))
        failing = false
        rule.onNodeWithTag("heat.sources").performClick()
        waitFor("sources.sheet")
        assertFalse("The problem is over", exists("sources.problem"))
    }

    /** The same words again would look like a tap that did nothing. */
    @Test
    fun aSecondFailureIsSeenToBeOne() {
        val answers = Channel<BridgeResult<SourcesView>>(Channel.UNLIMITED)
        rule.setContent { StadigTheme(accent = Ink.lift) { SourcesLink("heat") { answers.receive() } } }
        rule.onNodeWithTag("heat.sources").performClick()
        answers.trySend(BridgeResult.Failed(BridgeProblem.Unexpected))
        waitFor("sources.problem")
        val first = rule.drawn("sources.problem")
        rule.onNodeWithTag("heat.sources").performClick()
        waitFor("sources.problem", there = false)
        answers.trySend(BridgeResult.Failed(BridgeProblem.Unexpected))
        waitFor("sources.problem")
        assertNotEquals(first, rule.drawn("sources.problem"))
        // One that works is the end of it, so the next that fails is a first again.
        rule.onNodeWithTag("heat.sources").performClick()
        answers.trySend(BridgeResult.Ok(studies("heat")))
        waitFor("sources.sheet")
        assertFalse("The problem is over", exists("sources.problem"))
    }

    /** Swift knows every page with a link, so asking again would get the same answer: nothing is left to tap. */
    @Test
    fun aPageSwiftHasNoneForSaysSoAndIsntAskedAgain() {
        rule.setContent { StadigTheme(accent = Ink.lift) { SourcesLink("nowhere") } }
        rule.onNodeWithTag("nowhere.sources").performClick()
        waitFor("sources.problem")
        assertEquals("There are no sources for this page.", rule.drawn("sources.problem"))
        assertFalse("There's nothing to tap", exists("nowhere.sources"))
    }

    /** The list at twice the text, as the sheet holds it: a sheet is a window of its own, which a test can't give a density. */
    @Test
    fun atTwiceTheFontNoStudyIsCutOff() {
        val expected = studies("onboarding")
        rule.setContent {
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, 2f)) {
                StadigTheme(accent = Ink.lift) {
                    Column(Modifier.verticalScroll(rememberScrollState())) {
                        for (topic in expected.topics + expected.others) {
                            SourceTopicCard(topic.title, topic.summary) {
                                for (study in topic.citations) {
                                    SourceRow(study.title, study.authors, study.published, study.url)
                                }
                            }
                        }
                    }
                }
            }
        }
        val texts =
            rule
                .onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsActions.GetTextLayoutResult), useUnmergedTree = true)
                .fetchSemanticsNodes()
        assertTrue("There is text to check", texts.size > expected.topics.size)
        for (text in texts) {
            val layouts = mutableListOf<TextLayoutResult>()
            val read = text.config[SemanticsActions.GetTextLayoutResult].action
            assertTrue("A text's layout can't be read", read != null && read(layouts))
            for (layout in layouts) assertFalse("'${layout.layoutInput.text}' is cut off", isCut(layout))
        }
    }
}
