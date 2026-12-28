package dev.svindland.stadig.lift

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.TextLayoutResult
import androidx.test.espresso.Espresso
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.PlanAnswer
import dev.svindland.stadig.lift.shared.ProfileEditRequest
import dev.svindland.stadig.lift.shared.ProfileTyping
import dev.svindland.stadig.lift.shared.SettingRequest
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import dev.svindland.stadig.lift.shared.R as SharedR

/** Settings, its Focus page and its sources over the real Swift, by the ways to them. */
class SettingsPageTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val host = SheetHost(rule)
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private var browser: Browser? = null

    @After
    fun close() {
        browser?.let(instrumentation::removeMonitor)
        host.close()
    }

    private fun settings(
        vararg more: String,
        first: String = "settings.focus",
    ) = host.tabs("-seedSampleData", "-openSettings", *more, first = first)

    private fun waitForWords(
        tag: String,
        words: String,
    ) = host.waitUntil("$tag says $words") { host.exists(tag) && words in rule.drawn(tag) }

    /** The menu is closed, for the page under it to be tapped. */
    private fun plansMenu() {
        host.tap("plan.options")
        host.waitFor("plan.settings")
    }

    @Test
    fun theGearOpensItAndBackReturns() {
        host.tabs("-seedSampleData", first = "today.scores")
        host.tap("today.settings")
        host.waitFor("settings.focus")
        assertFalse("A page hides the tabs", host.exists("tab.plan"))
        host.tap("settings.back")
        host.waitFor("today.scores")
        host.waitFor("tab.plan")
    }

    /** From Plan's menu it's over Plan, and so is Focus, which says where it was opened from. */
    @Test
    fun plansMenuOpensItOnPlan() {
        host.tabs("-seedSampleData", "-tab", "plan", first = "plan.block")
        plansMenu()
        host.tap("plan.settings")
        host.waitFor("settings.focus")
        host.tap("settings.focus")
        host.waitFor("settings.focusPage")
        assertTrue(rule.drawn("settings.focusPage").startsWith("SETTINGS Focus "))
        Espresso.pressBack()
        host.waitFor("settings.focusPage", shown = false)
        host.waitFor("settings.screen")
        Espresso.pressBack()
        host.waitFor("plan.block")
        plansMenu()
        assertEquals("Focus: None", rule.drawn("plan.focus"))
        host.tap("plan.focus")
        host.waitFor("settings.focusShoulders")
        assertTrue(rule.drawn("settings.focusPage").startsWith("PLAN Focus "))
        host.tap("settings.focusShoulders")
        Espresso.pressBack()
        host.waitFor("plan.block")
        plansMenu()
        waitForWords("plan.focus", "Focus: Shoulders")
    }

    /** Left at once, before Swift has said that it's saved. */
    @Test
    fun aSwitchStaysAfterLeaving() {
        host.tabs("-seedSampleData", first = "today.scores")
        host.tap("today.settings")
        host.waitFor("settings.conditioning")
        val before = host.isOn("settings.conditioning")
        host.tap("settings.conditioning")
        host.tap("settings.back")
        host.waitFor("today.scores")
        host.tap("today.settings")
        host.waitUntil("It's as it was left") {
            host.exists("settings.conditioning") && host.isOn("settings.conditioning") != before
        }
        assertEquals(
            listOf(SettingRequest("conditioning", !before, null)),
            host.bridge.asked.filterIsInstance<SettingRequest>(),
        )
    }

    @Test
    fun aChangeThatFailsIsPutBackAndSaid() {
        settings()
        val before = host.isOn("settings.mobility")
        host.bridge.failing = { it is SettingRequest }
        host.tap("settings.mobility")
        host.waitFor("root.problem")
        host.waitUntil("It's put back") { host.isOn("settings.mobility") == before }
        host.tap("root.tryAgain")
        host.waitFor("root.problem", shown = false)
        host.waitUntil("It's saved") { host.isOn("settings.mobility") != before }
    }

    @Test
    fun aMenusPickIsSaved() {
        settings()
        assertTrue(rule.drawn("settings.phase"), "Not set" !in rule.drawn("settings.phase"))
        host.tap("settings.phase")
        host.tap("settings.phase.none")
        waitForWords("settings.phase", "Not set")
        host.tap("settings.proportions")
        host.waitFor("settings.proportions.leannessOnly")
        host.tap("settings.proportions.leannessOnly")
        waitForWords("settings.proportions", "Leanness only")
    }

    /** Thirty minutes is short enough for pairs, and a block that has them is out of step without them. */
    @Test
    fun supersetsOffOffersAReplanOnPlan() {
        val model = host.tabs("-seedSampleData", "-strengthBlock", "-tab", "plan", first = "plan.block")
        model.trainFor(minutes = 30)
        host.tap("plan.replan")
        host.tap("nextBlock.start")
        host.waitFor("nextBlock.sheet", shown = false)
        host.waitFor("plan.outOfStep", shown = false)
        plansMenu()
        host.tap("plan.settings")
        host.tap("settings.supersets")
        host.tap("settings.back")
        host.waitFor("plan.outOfStep")
        waitForWords("plan.outOfStep", "supersets are now off")
    }

    private fun LiftAppModel.trainFor(minutes: Int) =
        runBlocking {
            val untyped = ProfileTyping(birthYear = null, height = null, heightUnit = null)
            val page = (profileEdit(ProfileEditRequest(false, null, null, untyped)) as BridgeResult.Ok).value
            val changed = page.draft.copy(minutesPerSession = minutes)
            check(
                (
                    profileEdit(
                        ProfileEditRequest(true, page.original, changed, untyped),
                    ) as BridgeResult.Ok
                ).value.done !=
                    null,
            )
        }

    @Test
    fun aThirdAreaCantBePicked() {
        settings("-settingsPage", "focus", first = "settings.focusPage")
        host.tap("settings.focusShoulders")
        host.tap("settings.focusCalves")
        waitForWords("settings.focusPage", "2 OF 2")
        assertEquals("Two areas are picked", rule.rowWords("settings.focusChest").state)
        assertFalse(host.isEnabled("settings.focusChest"))
        rule.onNodeWithTag("settings.focusChest").performScrollTo().performClick()
        host.tap("settings.focusCalves")
        host.waitForEnabled("settings.focusChest")
        host.tap("settings.back")
        waitForWords("settings.focus", "Shoulders")
        assertFalse(rule.drawn("settings.focus"), "Chest" in rule.drawn("settings.focus"))
    }

    @Test
    fun theSourcesAreAllThere() {
        settings()
        host.tap("settings.sources")
        host.waitFor("sources.topic")
        assertTrue("${host.count("sources.topic")} topics", host.count("sources.topic") > 5)
        assertFalse("There are no more to show", host.exists("sources.all"))
        host.tap("settings.back")
        host.waitFor("settings.focus")
    }

    /** What the licence asks for is behind the links, so each is one to a finger and to a reader. */
    @Test
    fun theCreditsLinksOpenTheBrowser() {
        val browser = Browser().also(instrumentation::addMonitor)
        this.browser = browser
        settings()
        rule.onNodeWithTag("settings.drawingCredit").performScrollTo()
        val text = creditText()
        val links = text.getLinkAnnotations(0, text.length)
        assertEquals(LINKS, links.map { (it.item as LinkAnnotation.Url).url })
        assertEquals(
            listOf("Workout Guide", "Bryl Lim", "Everkinetic", "CC BY-SA 4.0", "Stadig's changes to them"),
            links.map { text.substring(it.start, it.end) },
        )
        for (link in links) follow(link)
        // Tapped at once, only the first opens: the others could be the second half of a double tap.
        rule.waitForIdle()
        assertEquals(LINKS.take(1), browser.asked.map { it.dataString })
        // A phone with no browser is told where it is.
        Thread.sleep(700)
        browser.refusal = SecurityException("Not exported")
        follow(links[3])
        host.waitFor("sources.noApp")
        assertTrue(LINKS[3] in rule.drawn("sources.noApp"))
    }

    /** A closed page goes on fading over the one that comes back, where Start session is: a setting would go off that nobody sees go. */
    @Test
    fun aPageOnItsWayOutChangesNothing() {
        settings("-settingsPage", "focus", first = "settings.focusPage")
        tapAsItFades(middle("settings.focusShoulders"))
        host.waitFor("settings.mobility")
        tapAsItFades(middle("settings.mobility"))
        host.waitFor("tab.plan")
        assertEquals(emptyList<Any>(), host.bridge.asked.filter { it is SettingRequest || it is PlanAnswer })
    }

    @Test
    fun aPageOnItsWayOutOpensNoBrowser() {
        val browser = Browser().also(instrumentation::addMonitor)
        this.browser = browser
        settings()
        val credit =
            rule
                .onNodeWithTag("settings.drawingCredit")
                .performScrollTo()
                .fetchSemanticsNode()
                .boundsInWindow.topLeft
        val words = creditLayout()
        val link = words.layoutInput.text.let { it.getLinkAnnotations(0, it.length).first() }
        tapAsItFades(credit + words.getBoundingBox(link.start).center)
        assertEquals(emptyList<String>(), browser.asked.map { it.dataString })
    }

    /** Where the middle of [tag] is in the window, once it's in sight. */
    private fun middle(tag: String): Offset =
        rule
            .onNodeWithTag(tag)
            .performScrollTo()
            .fetchSemanticsNode()
            .boundsInWindow.center

    /** Goes back with the system's Back, which moves nothing on the page, and taps [place] with the page half gone. */
    private fun tapAsItFades(place: Offset) {
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        Espresso.pressBack()
        rule.mainClock.advanceTimeBy(FADING)
        assertTrue("The page is still fading", host.exists("page.leaving"))
        rule.onRoot().performTouchInput { click(place) }
        rule.mainClock.advanceTimeByFrame()
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
    }

    /** The whole row reacts, out to the edges of its card, whether it opens a page or is a switch. */
    @Test
    fun everyRowIsAsWideAsItsCard() {
        settings()
        val (page, switch, sources) =
            listOf("settings.focus", "settings.mobility", "settings.sources").map {
                rule
                    .onNodeWithTag(it)
                    .performScrollTo()
                    .fetchSemanticsNode()
                    .boundsInWindow
            }
        assertEquals(switch.left to switch.right, page.left to page.right)
        assertEquals(switch.left to switch.right, sources.left to sources.right)
    }

    private fun follow(link: AnnotatedString.Range<LinkAnnotation>) =
        instrumentation.runOnMainSync { checkNotNull(link.item.linkInteractionListener).onClick(link.item) }

    private fun creditText(): AnnotatedString = creditLayout().layoutInput.text

    private fun creditLayout(): TextLayoutResult {
        val laidOut = mutableListOf<TextLayoutResult>()
        val credit = rule.onNodeWithTag("settings.drawingCredit").fetchSemanticsNode().config
        instrumentation.runOnMainSync {
            assertTrue(
                checkNotNull(credit[SemanticsActions.GetTextLayoutResult].action)(laidOut),
            )
        }
        return laidOut.single()
    }

    /** What isn't on Android isn't promised: the heart rate and the floor mode, Health, and iCloud. An iPhone is only what restores a backup. */
    @Test
    fun nothingNamesTheWatchHealthOrICloud() {
        settings()
        val data =
            InstrumentationRegistry.getInstrumentation().targetContext.getString(
                SharedR.string.settings_data_detail,
            )
        val all = rule.drawn("settings.screen")
        val words = all.replace(data, "")
        assertTrue("Your data says what a backup's for: $all", words != all)
        for (name in listOf("Watch", "Health", "iCloud", "Heart", "Floor", "Apple", "iPhone")) {
            assertFalse("$name is in: $words", Regex("\\b$name\\b", RegexOption.IGNORE_CASE).containsMatchIn(words))
        }
    }

    /** The phase as Stadig Macro has it, too, whose words are longer than the question's. */
    @Test
    fun atTwiceTheFontNothingIsCut() {
        host.launch("-macro", "cut", "-openSettings", twiceTheText = true, first = "settings.focus")
        host.waitFor("settings.macroPhase")
        rule.assertTextsUncut("settings.screen")
        host.tap("settings.focus")
        host.waitFor("settings.focusCalves")
        rule.assertTextsUncut("settings.focusPage")
    }

    private companion object {
        /** Into the 700 ms a page takes to fade, and past the time a double tap has. */
        const val FADING = 400L

        val LINKS =
            listOf(
                "https://github.com/bryllim/workout-guide",
                "https://bryllim.com",
                "https://github.com/everkinetic/data",
                "https://creativecommons.org/licenses/by-sa/4.0/",
                "https://github.com/swsvindland/Stadig/blob/main/Scripts/exercise-drawings/ATTRIBUTION.md",
            )
    }
}
