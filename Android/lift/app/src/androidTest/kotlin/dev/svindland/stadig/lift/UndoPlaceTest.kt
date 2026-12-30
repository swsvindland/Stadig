package dev.svindland.stadig.lift

import android.os.SystemClock
import android.view.View
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasAnyDescendant
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.isRoot
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.core.graphics.Insets
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.test.core.app.ActivityScenario
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkDestination
import dev.svindland.stadig.design.InkNavigation
import dev.svindland.stadig.design.RootPage
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.TabPage
import dev.svindland.stadig.design.UndoMessage
import dev.svindland.stadig.design.UndoPlace
import dev.svindland.stadig.design.resolve
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import dev.svindland.stadig.design.R as DesignR

/**
 * The snackbar where a page has something of its own at the foot, and where a sheet is over the page: Stadig Macro's composer and its
 * logger, made up here. The page and the sheet are each a header and a row that can be pressed anywhere, with a field under them, on
 * the narrowest phone's 320 dp whatever the device is.
 */
class UndoPlaceTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private var scenario: ActivityScenario<ComponentActivity>? = null

    /** What the app keeps of the last thing done; the same words each time, so each is told by its number. */
    private var newest by mutableStateOf<Int?>(null)
    private val told = mutableListOf<String>()

    private var twice by mutableStateOf(false)
    private var footPads by mutableStateOf(false)
    private var logger by mutableStateOf(false)
    private var amount by mutableStateOf(false)
    private var amountPage by mutableStateOf(false)
    private var menu by mutableStateOf(false)
    private var low by mutableStateOf(false)

    /** The keyboard's height, in pixels. */
    private var keyboard = 0

    /** Which of the windows are in front, as each says itself. */
    private val inFront = mutableMapOf<String, Boolean>()

    @After
    fun close() {
        scenario?.close()
    }

    private fun px(dp: Int) = with(rule.density) { dp.dp.roundToPx() }

    private fun host() {
        val launched = ActivityScenario.launch(ComponentActivity::class.java).also { scenario = it }
        launched.onActivity { activity ->
            activity.enableEdgeToEdge()
            val content = activity.findViewById<View>(android.R.id.content)
            ViewCompat.setOnApplyWindowInsetsListener(content) { _, insets ->
                WindowInsetsCompat
                    .Builder(insets)
                    .setInsets(WindowInsetsCompat.Type.navigationBars(), Insets.of(0, 0, 0, px(BAR)))
                    .setInsets(WindowInsetsCompat.Type.ime(), Insets.of(0, 0, 0, keyboard))
                    .build()
            }
            activity.setContent { StadigTheme(accent = Ink.macro) { App() } }
            ViewCompat.requestApplyInsets(content)
        }
        rule.waitUntil(timeoutMillis = 10_000) { inFront["page"] == true }
        rule.waitForIdle()
    }

    @Composable
    private fun App() {
        val message =
            newest?.let { id ->
                UndoMessage(
                    id,
                    "Logged Greek yogurt, plain, nonfat · 165 kcal",
                    "Undo",
                    "Dismiss",
                    onUndo = { told += "undo $id" },
                    onGone = {
                        told += "gone $id"
                        if (newest == id) newest = null
                    },
                )
            }
        AtItsTextSize {
            RootPage(problem = null, message, Modifier.requiredWidth(WIDTH.dp).testTag("page")) {
                InkNavigation(TABS, selected = 0, onSelect = { told += "tab" }, atRoot = true, covered = false) {
                    TabPage { Page("page", if (footPads) Modifier else Modifier.safeDrawingPadding()) }
                    DropdownMenu(
                        menu,
                        onDismissRequest = { menu = false },
                    ) { Box(Modifier.testTag("menu").height(40.dp)) }
                }
                if (logger) Logger()
            }
        }
    }

    @Composable
    private fun AtItsTextSize(content: @Composable () -> Unit) {
        val base = LocalDensity.current
        val shown = Density(base.density, if (twice) 2f else base.fontScale)
        CompositionLocalProvider(LocalDensity provides shown, content = content)
    }

    /**
     * A header, the rows, and the field under them; it's the foot that keeps clear of the bars and the keyboard if the page doesn't. When
     * it's [low] the rows have less room than the snackbar takes, and the header the rest.
     */
    @Composable
    private fun Page(
        name: String,
        modifier: Modifier,
    ) {
        val front = LocalWindowInfo.current.isWindowFocused
        SideEffect { inFront[name] = front }
        Column(modifier.fillMaxSize()) {
            Box(
                Modifier
                    .then(if (low) Modifier.weight(1f) else Modifier.height(HEADER.dp))
                    .fillMaxWidth()
                    .testTag("$name.header")
                    .clickable { told += "$name's header" },
            )
            UndoPlace(if (low) Modifier.height(LOW.dp) else Modifier.weight(1f)) {
                Box(Modifier.fillMaxSize().testTag("$name.rows").clickable { told += name })
            }
            Box(
                Modifier
                    .background(Ink.surface.resolve())
                    .then(if (footPads) Modifier.navigationBarsPadding().imePadding() else Modifier)
                    .testTag("$name.field")
                    .fillMaxWidth()
                    .height(FIELD.dp),
            )
        }
    }

    /** The logger, full height, with an amount over it: another sheet, or another page of the same one. */
    @OptIn(ExperimentalMaterial3Api::class)
    @Composable
    private fun Logger() {
        ModalBottomSheet(
            onDismissRequest = { logger = false },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        ) {
            AtItsTextSize {
                if (amountPage) {
                    Box(Modifier.fillMaxSize().testTag("amountPage"))
                } else if (low) {
                    UndoPlace { Page("logger", Modifier.requiredWidth(WIDTH.dp).testTag("logger")) }
                } else {
                    Page("logger", Modifier.requiredWidth(WIDTH.dp).testTag("logger"))
                }
            }
            if (amount) {
                ModalBottomSheet(onDismissRequest = { amount = false }) {
                    val front = LocalWindowInfo.current.isWindowFocused
                    SideEffect { inFront["amount"] = front }
                    Box(Modifier.fillMaxWidth().height(200.dp).testTag("amount"))
                }
            }
        }
    }

    private fun set(change: () -> Unit) {
        rule.runOnUiThread(change)
        rule.waitForIdle()
    }

    private fun open(sheet: String) {
        set { if (sheet == "logger") logger = true else amount = true }
        rule.waitUntil(timeoutMillis = 10_000) { inFront[sheet] == true && inFront.count { it.value } == 1 }
        rule.waitForIdle()
    }

    /** Takes the top sheet away, and waits until [under] is in front again. */
    private fun closeTo(under: String) {
        set { if (under == "logger") amount = false else logger = false }
        rule.waitUntil(timeoutMillis = 10_000) { inFront[under] == true }
        rule.waitForIdle()
    }

    /** Has the keyboard [height] pixels tall. */
    private fun type(height: Int) {
        keyboard = height
        scenario?.onActivity { ViewCompat.requestApplyInsets(it.findViewById(android.R.id.content)) }
        rule.waitForIdle()
    }

    /** Says that something was logged, and waits until the snackbar is up in [place]. */
    private fun log(
        id: Int,
        place: String,
    ) {
        set { newest = id }
        assertShownIn(place)
    }

    private fun assertShownIn(place: String) {
        val there = hasTestTag("toast") and hasAnyAncestor(hasTestTag(place))
        val end = SystemClock.uptimeMillis() + 5_000
        while (rule.onAllNodes(there).fetchSemanticsNodes().isEmpty() && SystemClock.uptimeMillis() < end) {
            rule.mainClock.advanceTimeByFrame()
        }
        assertEquals("In the $place", 1, rule.onAllNodes(there).fetchSemanticsNodes().size)
        assertEquals("Anywhere", 1, shown())
        rule.waitForIdle()
    }

    private fun shown() = rule.onAllNodesWithTag("toast").fetchSemanticsNodes().size

    private fun node(tag: String): SemanticsNode = rule.onNodeWithTag(tag).fetchSemanticsNode()

    private fun bounds(tag: String) = node(tag).boundsInRoot

    /** The page's window, in pixels: on most phones it isn't a whole number of dp. */
    private fun rootHeight(): Int =
        rule
            .onNode(isRoot() and hasAnyDescendant(hasTestTag("page")))
            .fetchSemanticsNode()
            .size.height

    /** Up for eight seconds more, and gone three after that: all of its ten, from now. */
    private fun assertHasItsFullTime(id: Int) {
        rule.mainClock.advanceTimeBy(8_000)
        assertEquals("After 8 s", 1, shown())
        assertEquals(emptyList<String>(), told)
        rule.mainClock.advanceTimeBy(3_000)
        assertEquals("After 11 s", 0, shown())
        assertEquals(listOf("gone $id"), told)
    }

    /** On the field with the keyboard down and up, whoever it is that keeps clear of them: the page as a whole, or its foot. */
    @Test
    fun itStandsOnTheFieldAtThePagesFoot() {
        host()
        log(1, "page")
        for (foot in listOf(false, true)) {
            set { footPads = foot }
            for (height in listOf(0, px(KEYBOARD), 0)) {
                type(height)
                val field = bounds("page.field")
                val whose = "keyboard at $height, the foot pads: $foot, the field at $field"
                assertEquals(whose, field.top, bounds("toast").bottom, 1f)
                assertTrue(whose, field.bottom <= rootHeight() - maxOf(height, px(BAR)))
            }
        }
    }

    @Test
    fun soItDoesAtTwiceTheText() {
        twice = true
        host()
        log(1, "page")
        for (height in listOf(0, px(KEYBOARD))) {
            type(height)
            assertEquals("With the keyboard at $height", bounds("page.field").top, bounds("toast").bottom, 1f)
            rule.assertUncut("toast.message")
            rule.assertUncut("toast.undo")
        }
    }

    /** A phone on its side with the keyboard up: it goes up over what's above, all of it, and leaves the field alone. */
    @Test
    fun withNoRoomOverTheFieldItIsWholeAllTheSame() {
        host()
        log(1, "page")
        type(rootHeight() - px(HEADER + 100))
        val rows = bounds("page.rows")
        assertTrue("There's room for it: $rows", rows.height < bounds("toast.undo").height)
        assertEquals(bounds("page.field").top, bounds("toast").bottom, 1f)
        rule.assertUncut("toast.message")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("toast.undo").performTouchInput { click(Offset(centerX, 4.dp.toPx())) }
        rule.waitForIdle()
        assertEquals(listOf("undo 1", "gone 1"), told)
    }

    @Test
    fun inASheetItStandsOnTheSheetsField() {
        host()
        open("logger")
        log(1, "logger")
        assertEquals(bounds("logger.field").top, bounds("toast").bottom, 1f)
        rule.letADoubleTapPass()
        rule.onNodeWithTag("toast.undo").performClick()
        rule.waitForIdle()
        assertEquals(listOf("undo 1", "gone 1"), told)
        set { twice = true }
        log(2, "logger")
        assertEquals(bounds("logger.field").top, bounds("toast").bottom, 1f)
        assertInside("toast", bounds("toast"), bounds("logger"))
        rule.assertTextsUncut("toast.message")
        rule.assertTextsUncut("toast.undo")
    }

    @Test
    fun inASheetItHasItsTime() {
        host()
        open("logger")
        log(1, "logger")
        assertHasItsFullTime(1)
    }

    /** What was up on the page is up in the sheet that opens over it, and on the page again when that goes. */
    @Test
    fun itGoesWithWhatIsInFront() {
        host()
        log(1, "page")
        rule.mainClock.advanceTimeBy(8_000)
        open("logger")
        assertShownIn("logger")
        rule.mainClock.advanceTimeBy(8_000)
        closeTo("page")
        assertShownIn("page")
        assertHasItsFullTime(1)
    }

    /** Logged from a sheet over the logger: nobody has seen it until that has gone. */
    @Test
    fun whatIsSaidBehindASheetWaitsForIt() {
        host()
        open("logger")
        open("amount")
        set { newest = 1 }
        rule.mainClock.advanceTimeBy(60_000)
        assertEquals("Said where nobody sees it", 0, shown())
        assertEquals(emptyList<String>(), told)
        closeTo("logger")
        assertShownIn("logger")
        assertHasItsFullTime(1)
    }

    @Test
    fun coveredHalfwayItHasItsFullTimeAgain() {
        host()
        open("logger")
        log(1, "logger")
        rule.mainClock.advanceTimeBy(8_000)
        open("amount")
        rule.mainClock.advanceTimeBy(60_000)
        assertEquals(emptyList<String>(), told)
        closeTo("logger")
        assertShownIn("logger")
        assertHasItsFullTime(1)
    }

    /** The same where the amount is a page of the logger's own sheet, in the rows' place. */
    @Test
    fun soItWaitsForAPageOfTheSheetThatHasNoPlaceForIt() {
        host()
        open("logger")
        log(1, "logger")
        rule.mainClock.advanceTimeBy(8_000)
        set { amountPage = true }
        rule.mainClock.advanceTimeBy(60_000)
        assertEquals(0, shown())
        assertEquals(emptyList<String>(), told)
        set { amountPage = false }
        assertShownIn("logger")
        assertHasItsFullTime(1)
    }

    /** A menu is a window over the page too. It leaves the snackbar in sight, so it stays, and doesn't come up a second time. */
    @Test
    fun underAMenuItStaysWhereItIs() {
        host()
        log(1, "page")
        val before = node("toast").id
        rule.mainClock.advanceTimeBy(8_000)
        set { menu = true }
        rule.waitUntil(timeoutMillis = 10_000) { inFront["page"] == false }
        rule.mainClock.advanceTimeBy(60_000)
        assertEquals("The same one", before, node("toast").id)
        set { menu = false }
        rule.waitUntil(timeoutMillis = 10_000) { inFront["page"] == true }
        rule.waitForIdle()
        assertEquals("The same one", before, node("toast").id)
        assertHasItsFullTime(1)
    }

    /** Frame by frame, as sheets come and go: a message is never up in two places. */
    @Test
    fun itIsNeverUpTwice() {
        host()
        log(1, "page")
        rule.mainClock.autoAdvance = false
        val most = mutableListOf<Int>()

        fun until(
            what: String,
            there: () -> Boolean,
        ) {
            val end = SystemClock.uptimeMillis() + 10_000
            var seen = 0
            while (!there()) {
                assertTrue(what, SystemClock.uptimeMillis() < end)
                rule.mainClock.advanceTimeByFrame()
                seen = maxOf(seen, rule.onAllNodesWithTag("toast.message").fetchSemanticsNodes().size)
            }
            most += seen
        }

        fun up(place: String) =
            rule
                .onAllNodes(
                    hasTestTag("toast") and hasAnyAncestor(hasTestTag(place)),
                ).fetchSemanticsNodes()
                .isNotEmpty()

        rule.runOnUiThread { logger = true }
        until("In the logger") { up("logger") }
        rule.runOnUiThread { logger = false }
        until("On the page again") { up("page") }
        assertEquals("The most there were at once", listOf(1, 1), most)
    }

    /** Undo, and again at once, a little under its top edge. What's there is [under], which that presses only once it's no second tap. */
    private fun assertASecondTapPressesOnlyUndo(
        place: String,
        under: String,
        says: String,
    ) {
        for (apart in listOf(50L, 200L)) {
            told.clear()
            log(1, place)
            rule.letADoubleTapPass()
            val at = bounds("toast.undo").topCenter + Offset(0f, px(4).toFloat())
            assertTrue("$under at ${bounds(under)} is under $at", bounds(under).contains(at))
            val window = rule.onNode(isRoot() and hasAnyDescendant(hasTestTag(place)))
            window.performTouchInput {
                click(at)
                advanceEventTime(apart)
                click(at)
            }
            rule.waitForIdle()
            assertEquals("With $apart ms between", listOf("undo 1", "gone 1"), told)
            rule.letADoubleTapPass()
            assertEquals("It went", 0, shown())
            window.performTouchInput { click(at) }
            rule.waitForIdle()
            assertEquals("It's only passing over that one", listOf("undo 1", "gone 1", says), told)
        }
    }

    @Test
    fun aSecondTapOnUndoInASheetDoesntPressWhatIsUnderIt() {
        host()
        open("logger")
        assertASecondTapPressesOnlyUndo("logger", under = "logger.rows", says = "logger")
    }

    /** Where it goes up over what's above its place, that takes no second tap either. */
    @Test
    fun aSecondTapOnUndoDoesntPressWhatIsAboveALowPlace() {
        low = true
        host()
        assertASecondTapPressesOnlyUndo("page", under = "page.header", says = "page's header")
    }

    /** A sheet has no root around it: a place around all of it does the same. */
    @Test
    fun norInASheetThatIsAPlaceAsAWhole() {
        low = true
        host()
        open("logger")
        assertASecondTapPressesOnlyUndo("logger", under = "logger.header", says = "logger's header")
    }

    /** All in dp. */
    private companion object {
        const val WIDTH = 320
        const val LOW = 30
        const val BAR = 48
        const val KEYBOARD = 260
        const val FIELD = 54
        const val HEADER = 100

        val TABS =
            listOf(
                InkDestination("Today", DesignR.drawable.ic_book, "tab.today"),
                InkDestination("Log", DesignR.drawable.ic_pencil, "tab.log"),
            )
    }
}
