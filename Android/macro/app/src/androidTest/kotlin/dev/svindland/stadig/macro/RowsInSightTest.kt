package dev.svindland.stadig.macro

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenu
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.WindowInfo
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.test.isDisplayed
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.LocalUndoAction
import dev.svindland.stadig.design.RootPage
import dev.svindland.stadig.design.RowsFocus
import dev.svindland.stadig.design.UndoMessage
import dev.svindland.stadig.design.followedBy
import dev.svindland.stadig.design.rememberRowsFocus
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test

/**
 * The row that a reader's focus goes on to, as the one before it is deleted and a message says so. The page is scrolled, with the end of a
 * tall "a" over "b" and "c": once "a" has gone they're out of sight, unless the page is brought back to them.
 */
class RowsInSightTest {
    @get:Rule(order = 0)
    val reader = ReaderRule()

    @get:Rule(order = 1)
    val rule = createComposeRule()

    private var rows by mutableStateOf(listOf("a", "b", "c"))
    private var said by mutableStateOf<UndoMessage?>(null)
    private val brought = mutableListOf<String?>()

    /** The page's, for a test to change. */
    private var bring: (String?) -> Unit = brought::add
    private var menu by mutableStateOf(false)

    /** Swiped away, and with its room there still. */
    private var aside by mutableStateOf<String?>(null)

    /** Of the whole page, with null for all there is. */
    private var height by mutableStateOf<Dp?>(null)
    private lateinit var scroll: ScrollState
    private lateinit var focus: RowsFocus
    private lateinit var window: WindowInfo
    private var undo: () -> CustomAccessibilityAction? = { null }

    @Before
    fun aPageThatIsScrolled() {
        reader.turn(on = true)
        scroll = ScrollState(with(rule.density) { 900.dp.roundToPx() })
        rule.setContent {
            MacroTheme {
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) {
                    Box(height?.let { Modifier.fillMaxWidth().height(it) } ?: Modifier.fillMaxSize()) {
                        RootPage(problem = null, said) {
                            focus = rememberRowsFocus().also { it.bring = { row -> bring(row) } }
                            window = LocalWindowInfo.current
                            undo = LocalUndoAction.current
                            Column(Modifier.fillMaxSize().testTag("page").verticalScroll(scroll)) {
                                for (id in rows) {
                                    key(id) {
                                        val height = if (id == "a") 1000.dp else 60.dp
                                        val said =
                                            if (id == aside) {
                                                Modifier.clearAndSetSemantics {}
                                            } else {
                                                Modifier.followedBy(focus, id).testTag(id)
                                            }
                                        BasicText(id, said.height(height))
                                    }
                                }
                                BasicText("not a row", Modifier.testTag("other").height(60.dp))
                                Box(Modifier.testTag("low").size(100.dp, 20.dp).clickable {})
                                Spacer(Modifier.height(2000.dp))
                            }
                            DropdownMenu(
                                expanded = menu,
                                onDismissRequest = {},
                            ) { BasicText("Ignore", Modifier.testTag("menu")) }
                        }
                    }
                }
            }
        }
    }

    private fun node(tag: String) = rule.onNodeWithTag(tag)

    private fun isThere(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitForTheReaderOn(tag: String) =
        rule.waitUntil("It's on $tag", 5_000) {
            isThere(tag) &&
                reader.isOn(node(tag))
        }

    /** Each says the same, whichever row it's about, and so is as high as the others. Its Undo has the row be the first again. */
    private fun say(
        row: String?,
        words: String = "Deleted",
    ) {
        val takeBack = {
            rows = listOfNotNull(row) + rows
            said = null
        }
        said = UndoMessage(Any(), words, "Undo", "Dismiss", onUndo = takeBack, onGone = {}, row = row)
    }

    private fun frames(until: () -> Boolean) =
        rule.waitUntil("What's waited for is there", 5_000) {
            rule.mainClock.advanceTimeByFrame()
            until()
        }

    /** The phone tells of it as 48 dp high, as a finger needs. */
    @Test
    fun theReaderIsOnWhatsLowerThanAFingerNeeds() {
        reader.goTo(node("low"))
        rule.waitUntil("The phone has heard of it", 5_000) { reader.isOn(node("low")) }
        reader.goTo(node("c"))
        waitForTheReaderOn("c")
        assertFalse(reader.isOn(node("low")))
    }

    /** With "a" on its way out, and still on the page. */
    private fun goOnFromA() {
        reader.goTo(node("a"))
        rule.runOnUiThread { focus.leave("a", rows) }
        waitForTheReaderOn("b")
    }

    private fun itsOnBWithAGone() {
        goOnFromA()
        rows = rows - "a"
        say("a")
        rule.waitUntil("The message is up", 5_000) { isThere("toast") }
        isInSightWithTheReader("b")
    }

    /** The reader's goes with it, and is on nothing of the page after that. */
    private fun aMenuComesAndGoes() {
        aMenuComes()
        theMenuGoes()
    }

    /** All the way: closed as it still opens, another comes up over the page for a moment, which Android doesn't hear meanwhile. */
    private fun aMenuComes() {
        menu = true
        rule.waitUntil("The menu is up", 5_000) { node("menu").isDisplayed() && !window.isWindowFocused }
        reader.goTo(node("menu"))
        rule.mainClock.advanceTimeBy(300)
    }

    private fun theMenuGoes() {
        menu = false
        rule.waitUntil("The menu has gone", 5_000) { !isThere("menu") && window.isWindowFocused }
    }

    private fun nobodyIsTakenToBBy(messageAbout: String) {
        rule.waitForIdle()
        val before = scroll.value
        say(messageAbout)
        rule.waitUntil("The message is up", 5_000) { isThere("toast") }
        rule.waitForIdle()
        assertEquals("The page is where it was", before, scroll.value)
        assertFalse("It's on b", reader.isOn(node("b")))
    }

    private fun nobodyIsTakenFromAByAMessage() {
        reader.goTo(node("a"))
        rule.waitForIdle()
        val before = scroll.value
        say("d")
        rule.waitUntil("The message is up", 5_000) { isThere("toast") }
        rule.mainClock.advanceTimeBy(2_000)
        rule.waitForIdle()
        assertTrue("It's on a still", reader.isOn(node("a")))
        assertEquals("The page is where it was", before, scroll.value)
    }

    private fun isInSightWithTheReader(tag: String) {
        rule.waitForIdle()
        val row = node(tag).fetchSemanticsNode()
        val message = node("toast").fetchSemanticsNode().positionInRoot
        val seen = row.boundsInRoot
        assertTrue(
            "It's at $seen, and the message at $message",
            seen.height >= row.size.height - 1 && seen.bottom <= message.y,
        )
        waitForTheReaderOn(tag)
    }

    @Test
    fun itsBroughtBackOnceTheDeletedOneHasGone() {
        goOnFromA()
        rule.mainClock.autoAdvance = false
        say("a")
        frames { isThere("toast") }
        rule.mainClock.advanceTimeBy(200)
        rows = rows - "a"
        rule.mainClock.autoAdvance = true
        isInSightWithTheReader("b")
    }

    /** As a swiped row is: it's nothing to a reader before Swift has said that it has gone, and takes its room with it after that. */
    @Test
    fun itsBroughtBackOnceTheDeletedOnesRoomHasGone() {
        goOnFromA()
        aside = "a"
        say("a")
        rule.waitUntil("The message is up", 5_000) { isThere("toast") }
        isInSightWithTheReader("b")
        rule.mainClock.advanceTimeBy(500)
        rows = rows - "a"
        rule.waitForIdle()
        rule.mainClock.advanceTimeBy(500)
        isInSightWithTheReader("b")
    }

    @Test
    fun itsBroughtBackWithTheMessageAfterThat() {
        goOnFromA()
        rows = rows - "a"
        rule.waitForIdle()
        say("a")
        rule.waitUntil("The message is up", 5_000) { isThere("toast") }
        isInSightWithTheReader("b")
    }

    /** A message stays until it's answered, so there's often one up. The next takes its place, and nothing else changes. */
    @Test
    fun itsBroughtBackUnderAMessageThatWasUp() {
        say("one before it")
        rule.waitUntil("The message is up", 5_000) { isThere("toast") }
        rule.waitForIdle()
        goOnFromA()
        rule.mainClock.autoAdvance = false
        say("a")
        rule.mainClock.advanceTimeBy(500)
        rows = rows - "a"
        rule.mainClock.autoAdvance = true
        isInSightWithTheReader("b")
    }

    /** What Undo brings back can push the row with the focus under the message as that fades out, and the phone lets go of what's covered. */
    @Test
    fun anAnsweredMessageIsOffThePageBeforeItHasFadedOut() {
        itsOnBWithAGone()
        rule.mainClock.autoAdvance = false
        rule.runOnUiThread { assertTrue(checkNotNull(undo()).action()) }
        repeat(2) { rule.mainClock.advanceTimeByFrame() }
        assertFalse("It's in the way", isThere("toast.message") || isThere("toast.undo"))
    }

    /** Where a message comes, or is. What's half under one can lose the focus as it moves, and TalkBack goes to the page's first thing then. */
    @Test
    fun itsClearOfTheMessageBeforeItHasTheFocus() {
        val foot = goOnFromAToTheFoot()
        // Looked at between two frames too: the page is there with the next one.
        rule.waitUntil("It's on b", 5_000) {
            rule.mainClock.advanceTimeBy(1, ignoreFrameDuration = true)
            reader.isByComposeOn(node("b"))
        }
        val end = node("b").fetchSemanticsNode().boundsInRoot.bottom
        val message = with(rule.density) { 72.dp.roundToPx() }
        assertTrue("It ends at $end of $foot", end <= foot - message + 1)
    }

    /** While nothing on the page has the focus, TalkBack goes to one of what's in sight itself, with every scroll that it hears of. */
    @Test
    fun thePageDoesntGlideToIt() {
        val foot = goOnFromAToTheFoot()
        val before = scroll.value
        repeat(4) { rule.mainClock.advanceTimeByFrame() }
        waitForTheReaderOn("b")
        assertTrue("The page has gone up", scroll.value > before)
        // And once it's there it stays, right over where the message comes.
        val there = scroll.value
        rule.mainClock.advanceTimeBy(1_000)
        assertEquals(there, scroll.value)
        val end = node("b").fetchSemanticsNode().boundsInRoot.bottom
        assertEquals(foot - with(rule.density) { 72.dp.toPx() }, end, 1f)
    }

    /** With "b" the last of what's in sight, and the clock standing. How high the page is. */
    private fun goOnFromAToTheFoot(): Int {
        val foot = node("page").fetchSemanticsNode().size.height
        val row = node("b").fetchSemanticsNode()
        rule.runOnUiThread { val _ = scroll.dispatchRawDelta(row.positionInRoot.y + row.size.height - foot) }
        rule.waitForIdle()
        reader.goTo(node("a"))
        rule.mainClock.autoAdvance = false
        rule.runOnUiThread { focus.leave("a", rows) }
        return foot
    }

    /** A list draws a row once it's asked to, and then it can be past the page's end. */
    @Test
    fun soIsOneThatIsntDrawnYet() {
        rows = listOf("a")
        rule.waitForIdle()
        val foot = node("page").fetchSemanticsNode().size.height
        val row = node("a").fetchSemanticsNode()
        rule.runOnUiThread { val _ = scroll.dispatchRawDelta(row.positionInRoot.y + row.size.height - foot) }
        rule.waitForIdle()
        reader.goTo(node("a"))
        rule.runOnUiThread {
            bring = { rows = listOf("a", "b") }
            focus.leave("a", listOf("a", "b"))
        }
        waitForTheReaderOn("b")
        rule.waitForIdle()
        val end = node("b").fetchSemanticsNode().boundsInRoot.bottom
        assertTrue("It ends at $end of $foot", end <= foot - with(rule.density) { 72.dp.roundToPx() } + 1)
    }

    /** The row can go before the list has drawn the next, and with the page higher by as much that one is over its top. */
    @Test
    fun itsBroughtBackThoughItWasStillOnItsWay() {
        rows = rows - "b"
        rule.waitForIdle()
        reader.goTo(node("a"))
        rule.mainClock.autoAdvance = false
        bring = { if ("a" !in rows) rows = listOfNotNull(it) + rows }
        rule.runOnUiThread { focus.leave("a", listOf("a", "b", "c")) }
        say("a")
        rule.mainClock.advanceTimeBy(100)
        assertTrue("It's on its way", reader.isOn(node("a")))
        rows = listOf("c")
        rule.mainClock.autoAdvance = true
        waitForTheReaderOn("b")
    }

    /** By then there's the way it was on and the one it's brought back by, and the next row comes in sight for both. */
    @Test
    fun whatItGoesOnToIsSaidOnce() {
        rule.runOnUiThread { val _ = scroll.dispatchRawDelta(-scroll.value.toFloat()) }
        rows = rows - "b"
        rule.waitForIdle()
        reader.goTo(node("a"))
        rule.mainClock.autoAdvance = false
        bring = { if ("a" !in rows) rows = listOfNotNull(it) + rows }
        rule.runOnUiThread { focus.leave("a", listOf("a", "b", "c")) }
        say("a")
        rule.mainClock.advanceTimeBy(100)
        val times =
            reader.countsWhereItComes {
                rows = listOf("c")
                rule.mainClock.autoAdvance = true
                waitForTheReaderOn("b")
            }
        assertEquals(1, times)
    }

    /** What opens over the page has the focus then, and there's none on the page, as when that has lost it. */
    @Test
    fun nobodyIsTakenFromWhatHasOpenedSince() {
        goOnFromA()
        rule.mainClock.autoAdvance = false
        say("a")
        frames { isThere("toast") }
        menu = true
        frames { isThere("menu") && node("menu").isDisplayed() && !window.isWindowFocused }
        reader.goTo(node("menu"))
        rows = rows - "a"
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertTrue("It's on the menu still", reader.isOn(node("menu")))
        val before = with(rule.density) { 900.dp.roundToPx() }
        assertEquals("The page is where it was", before, scroll.value)
    }

    /**
     * A sheet or a menu, while the page has yet to draw the row: Android doesn't hear the page then. The row is free for a reader that comes
     * back to it.
     */
    @Test
    fun nobodyIsTakenFromWhatOpensOnTheWay() {
        goOnFromA()
        rule.mainClock.autoAdvance = false
        say("a")
        frames { isThere("toast") }
        rows = listOf("c")
        rule.mainClock.advanceTimeBy(100)
        menu = true
        repeat(3) { rule.mainClock.advanceTimeByFrame() }
        // The clock stands meanwhile, and with it the page.
        rule.waitUntil("The menu has the window's focus", 5_000) { !window.isWindowFocused }
        reader.goTo(node("menu"))
        rows = listOf("b", "c")
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertTrue("It's on the menu still", reader.isOn(node("menu")))
        theMenuGoes()
        reader.goTo(node("b"))
        waitForTheReaderOn("b")
    }

    /** The page has it by itself then, and Android was never told. */
    @Test
    fun aRowThatComesUnderAMenuIsFreeForWhoeverComesBack() {
        rows = listOf("a")
        rule.waitForIdle()
        reader.goTo(node("a"))
        rule.mainClock.autoAdvance = false
        rule.runOnUiThread { focus.leave("a", listOf("a", "b", "c")) }
        rule.mainClock.advanceTimeByFrame()
        menu = true
        repeat(3) { rule.mainClock.advanceTimeByFrame() }
        rule.waitUntil("The menu has the window's focus", 5_000) { !window.isWindowFocused }
        reader.goTo(node("menu"))
        rule.waitUntil("The page has let go", 5_000) { !reader.isByComposeOn(node("a")) }
        rows = listOf("b", "c")
        rule.mainClock.autoAdvance = true
        rule.mainClock.advanceTimeBy(300)
        assertFalse("The page has b for itself", reader.isByComposeOn(node("b")))
        theMenuGoes()
        reader.goTo(node("b"))
        waitForTheReaderOn("b")
    }

    /**
     * From another row to the logger, say, whose message comes over this page once that has closed. There's none on the page yet, as when the
     * page had lost it.
     */
    @Test
    fun nobodyIsTakenBackFromWhereTheyWentSince() {
        itsOnBWithAGone()
        said = null
        rule.waitUntil("The message has gone", 5_000) { !isThere("toast") }
        reader.goTo(node("c"))
        aMenuComesAndGoes()
        rule.runOnUiThread { val _ = scroll.dispatchRawDelta(300f) }
        nobodyIsTakenToBBy("d")
    }

    /** They were there before the message was. */
    @Test
    fun whatOpensBeforeTheMessageEndsTheWay() {
        goOnFromA()
        aMenuComesAndGoes()
        rows = rows - "a"
        nobodyIsTakenToBBy("a")
    }

    /** They've swiped on before the message is there, and what they went to goes as well. */
    @Test
    fun noMessageTakesBackWhoeverHasSwipedOnBeforeIt() {
        goOnFromA()
        reader.goTo(node("c"))
        rule.mainClock.advanceTimeBy(300)
        rows = listOf("b")
        nobodyIsTakenToBBy("a")
    }

    /** Its delete was taken back, and they've gone back to it as a message about something else comes. */
    @Test
    fun nobodyIsTakenFromTheDeletedOneOnceItsBack() {
        itsOnBWithAGone()
        rule.letADoubleTapPass()
        reader.goTo(rule.onNodeWithText("Undo"))
        rule.onNodeWithText("Undo").performClick()
        rule.waitUntil("It's back, and the message has gone", 5_000) { isThere("a") && !isThere("toast") }
        nobodyIsTakenFromAByAMessage()
    }

    /** Nor when it never went, as its delete failed. */
    @Test
    fun nobodyIsTakenFromTheDeletedOneThatNeverWent() {
        goOnFromA()
        nobodyIsTakenFromAByAMessage()
    }

    /** The row it's on is asked for its menu just as a message comes up. */
    @Test
    fun aMessageLeavesTheWayBackFromAMenuAlone() {
        itsOnBWithAGone()
        rule.runOnUiThread { focus.opens("b") }
        say("d")
        rule.waitForIdle()
        aMenuComesAndGoes()
        waitForTheReaderOn("b")
    }

    /** The row that the menu was for is still there as that goes. It isn't said again on the way to the next. */
    @Test
    fun aDeleteInAMenuEndsTheWayBackFromIt() {
        itsOnBWithAGone()
        rule.runOnUiThread { focus.opens("b") }
        assertEquals("The menu is said", 1, reader.countsWhereItComes { aMenuComes() })
        val times =
            reader.countsWhereItComes {
                rule.runOnUiThread { focus.leave("b", rows) }
                theMenuGoes()
                waitForTheReaderOn("c")
            }
        assertEquals("Only the next is said", 1, times)
    }

    /** The row it's being brought back to is deleted too, before it's drawn. The one after that is in sight already, and has it at once. */
    @Test
    fun theNextDeleteEndsTheWayOfTheLast() {
        goOnFromA()
        rule.mainClock.autoAdvance = false
        say("a")
        frames { isThere("toast") }
        rows = listOf("c")
        rule.mainClock.advanceTimeBy(200)
        rule.runOnUiThread { focus.leave("b", listOf("b", "c")) }
        rows = listOf("b", "c")
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        waitForTheReaderOn("c")
        rule.mainClock.advanceTimeBy(1_000)
        assertTrue("It's on c still", reader.isOn(node("c")))
    }

    /** So it does while there's no message yet, and the page has yet to draw the first one's next. */
    @Test
    fun theNextDeleteEndsAWayWithNoMessageYet() {
        rows = listOf("a", "c")
        rule.waitForIdle()
        reader.goTo(node("c"))
        rule.mainClock.autoAdvance = false
        rule.runOnUiThread { focus.leave("c", listOf("a", "b", "c")) }
        rule.mainClock.advanceTimeBy(80)
        rule.runOnUiThread { focus.leave("b", listOf("a", "b", "c")) }
        rows = listOf("a", "b", "c")
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        rule.mainClock.advanceTimeBy(1_000)
        waitForTheReaderOn("c")
    }

    /** Two fingers swipe a row away with the focus on another. */
    @Test
    fun thePageStaysWhereItIsForWhoeverIsElsewhere() {
        reader.goTo(node("c"))
        rule.runOnUiThread { focus.leave("a", rows) }
        assertEquals(emptyList<String?>(), brought)
        reader.goTo(node("a"))
        rule.runOnUiThread { focus.leave("a", rows) }
        assertEquals(listOf("b"), brought)
    }

    /** What's been logged or moved is no row that has gone from here, and what the focus was on is there still. It needn't have a name. */
    @Test
    fun aMessageThatsAboutNoRowSendsItBackToWhereItWas() {
        for ((at, was) in listOf("c", "other").withIndex()) {
            reader.goTo(node(was))
            say(row = null)
            rule.waitUntil("The message is up", 5_000) { isThere("toast.dismiss") }
            rule.waitForIdle()
            rule.letADoubleTapPass()
            reader.goTo(node("toast.dismiss"))
            rule.onNodeWithTag("toast.dismiss").performClick()
            rule.waitUntil("It has gone", 5_000) { !isThere("toast") }
            waitForTheReaderOn(was)
            assertEquals("The page has a row to bring, by its name", "c", brought.first())
            assertEquals(at + 1, brought.size)
        }
    }

    /** At the page's foot, with the clock running. */
    private fun bringToTheFoot(tag: String) {
        val foot = node("page").fetchSemanticsNode().boundsInRoot.bottom
        val row = node(tag).fetchSemanticsNode()
        rule.runOnUiThread { val _ = scroll.dispatchRawDelta(row.positionInRoot.y + row.size.height - foot) }
        rule.waitForIdle()
    }

    /** That one takes nothing from the page, and comes over what the focus is on. */
    @Test
    fun whatItWasOnIsClearOfAMessageThatsAboutNoRow() {
        bringToTheFoot("c")
        reader.goTo(node("c"))
        say(row = null)
        rule.waitUntil("The message is up", 5_000) { isThere("toast") }
        isInSightWithTheReader("c")
    }

    private fun aMessageOverAllOfThePageHasTheFocusFor(
        row: String?,
        next: String,
    ) {
        say(
            row,
            words = "Deleted something with a name that takes more than one line, or two of them, beside the buttons",
        )
        waitForTheReaderOn("toast.message")
        rule.letADoubleTapPass()
        reader.goTo(node("toast.dismiss"))
        rule.onNodeWithTag("toast.dismiss").performClick()
        rule.waitUntil("It has gone", 5_000) { !isThere("toast") }
        waitForTheReaderOn(next)
    }

    /** A long name at twice the text can have all of a low page. Nothing under that can have the focus, and it isn't on nothing meanwhile. */
    @Test
    fun aMessageOverAllOfThePageHasTheFocusItself() {
        height = 80.dp
        rule.waitForIdle()
        bringToTheFoot("c")
        reader.goTo(node("c"))
        aMessageOverAllOfThePageHasTheFocusFor(row = null, next = "c")
    }

    @Test
    fun soHasOneAboutARowThatHasGone() {
        height = 80.dp
        rule.waitForIdle()
        goOnFromA()
        rows = rows - "a"
        aMessageOverAllOfThePageHasTheFocusFor(row = "a", next = "b")
    }

    /** The next one comes as Undo has the focus: from there it goes back to where it was before the first. */
    @Test
    fun soDoesTheOneThatTakesItsPlace() {
        reader.goTo(node("c"))
        say(row = null)
        rule.waitUntil("The message is up", 5_000) { isThere("toast.dismiss") }
        rule.waitForIdle()
        reader.goTo(node("toast.dismiss"))
        val first = said
        say(row = null)
        rule.waitUntil("The next is up", 5_000) { said !== first && isThere("toast.dismiss") }
        rule.waitForIdle()
        rule.letADoubleTapPass()
        reader.goTo(node("toast.dismiss"))
        rule.onNodeWithTag("toast.dismiss").performClick()
        rule.waitUntil("It has gone", 5_000) { !isThere("toast") }
        waitForTheReaderOn("c")
    }
}
