package dev.svindland.stadig.lift

import android.animation.ValueAnimator
import android.content.Intent
import android.os.Build
import android.view.ViewConfiguration
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.isFocused
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.performTouchInput
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import kotlin.math.roundToInt

/**
 * The session's dock on a device, over the real Swift: the app launched as the debug arguments say, at a point in a started
 * session, and what a person taps in the logger, the rest, the mobility question and the end. Everything a number says is
 * Swift's; these look at what is shown and at what logging does to the session.
 */
class DockTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    @get:Rule
    val sizes = WindowSizes()

    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context = instrumentation.targetContext
    private var scenario: ActivityScenario<MainActivity>? = null

    @After
    fun close() {
        scenario?.close()
    }

    private fun launch(vararg args: String) {
        val intent =
            Intent(
                context,
                MainActivity::class.java,
            ).putExtra("args", arrayOf("-uiTesting", "-skipOnboarding", "-startSession", *args))
        scenario = ActivityScenario.launch(intent)
    }

    private fun at(
        point: String,
        vararg more: String,
    ) {
        launch("-sessionAt", point, *more)
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    // The first call loads the Swift libraries: a slow emulator takes a while.
    private fun waitFor(
        tag: String,
        timeout: Long = 30_000,
    ) = rule.waitUntil(timeoutMillis = timeout) { exists(tag) }

    private fun waitGone(
        tag: String,
        timeout: Long = 10_000,
    ) = rule.waitUntil(timeoutMillis = timeout) { !exists(tag) }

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

    private fun click(tag: String) {
        waitFor(tag)
        rule.letADoubleTapPass()
        rule.onNodeWithTag(tag).performClick()
    }

    /** Swift takes a tap in the first half second of a cardio stage, or of the sauna, as the second tap of the one before, and ignores it. */
    private fun passTheDoubleTap() = Thread.sleep(700)

    /** A clock's face, "1:23", in seconds. */
    private fun seconds(clock: String): Int {
        assertTrue("The clock reads $clock", Regex("""^\d+:\d\d$""").matches(clock))
        val (minutes, rest) = clock.split(':')
        return minutes.toInt() * 60 + rest.toInt()
    }

    /** The number at the start of a load's words, in either decimal mark. */
    private fun figure(text: String): Double =
        Regex("""^[+]?\d+(?:[.,]\d+)?""")
            .find(text.trim())!!
            .value
            .replace(',', '.')
            .toDouble()

    @Test
    fun aRatingStartsTheRest() {
        at("set")
        click("logger.ratingOrange")
        waitFor("rest.clock")
        assertTrue("The countdown reads ${words("rest.clock")}", Regex("""^\d+:\d\d$""").matches(words("rest.clock")))
        // The eyebrow is set in capitals.
        assertEquals("REST · SET 1 LOGGED", words("rest.eyebrow"))
    }

    @Test
    fun aRatingIsAnnouncedPolitely() {
        at("set")
        click("logger.ratingOrange")
        waitFor("session.announcement")
        val node = rule.onNodeWithTag("session.announcement").fetchSemanticsNode()
        assertEquals(LiveRegionMode.Polite, node.config.getOrNull(SemanticsProperties.LiveRegion))
        val said =
            node.config
                .getOrNull(
                    SemanticsProperties.ContentDescription,
                )?.joinToString()
                .orEmpty()
                .replace("​", "")
        assertTrue("It says something", said.isNotBlank())
    }

    @Test
    fun missedAsksHowMany() {
        at("set")
        click("logger.ratingRed")
        waitFor("logger.missedSheet")
        // Missed at the target asks how many it got: the choices Swift offers, which are below the target.
        val offered = rule.onAllNodes(startsWith("logger.missed.")).fetchSemanticsNodes()
        assertTrue("The sheet offers reps", offered.isNotEmpty())
        val reps =
            offered
                .first()
                .config[SemanticsProperties.TestTag]
                .removePrefix("logger.missed.")
                .toInt()
        assertEquals("$reps reps".replace("1 reps", "1 rep"), words("logger.missed.$reps"))
        click("logger.missed.$reps")
        waitFor("rest.clock")
        waitFor("session.loggedSet")
        val row = words("session.loggedSet")
        assertTrue("The set logged shows $reps: $row", Regex("""(× $reps\b|\b$reps reps)""").containsMatchIn(row))
    }

    /** The question goes as the set is logged, and the rest's buttons come up where its rows were. */
    @Test
    fun theSecondTapOnHowManyIsntForTheRest() {
        at("rest")
        waitFor("rest.skip")
        val skip = rule.onNodeWithTag("rest.skip").fetchSemanticsNode().boundsInWindow
        scenario?.close()
        at("set")
        click("logger.ratingRed")
        waitFor("logger.missedSheet")
        rule.waitForIdle()
        val rows = rule.onAllNodes(startsWith("logger.missed.")).fetchSemanticsNodes()
        val row = rows.first { skip.center.y in it.boundsInWindow.top..it.boundsInWindow.bottom }
        val across = (skip.center.x - row.boundsInWindow.left) / row.boundsInWindow.width
        val tag = row.config[SemanticsProperties.TestTag]
        rule.doubleTapInPlace(tag, within = "session.screen", at = Offset(across, 0.5f)) {
            exists("rest.skip") && !exists("logger.missedSheet")
        }
        assertTrue("The rest goes on", exists("rest.clock"))
    }

    /** After a warm-up the next set's numbers come up where Skip was, and it would be logged with one the person never set. */
    @Test
    fun theSecondTapOnSkipIsntForTheNextSetsNumbers() {
        val toTheRest = {
            at("lift")
            click("logger.done")
            waitFor("rest.skip")
        }
        assertNothingUnder("rest.skip", toTheRest, "logger.panel") { rule.drawn("logger.panel") }
    }

    /** The rest comes up where the ratings were, with its own buttons and a way to the drill's page. */
    @Test
    fun theSecondTapOnARatingIsntForTheRest() {
        val toTheSet = {
            at("set")
            waitFor("logger.ratingOrange")
        }
        assertNothingUnder("logger.ratingOrange", toTheSet, "rest.panel") { rule.drawn("rest.length") }
    }

    /**
     * What's in [next] is the same whether [button] was tapped once or twice, wherever the finger was on it: which of the next controls are
     * there goes by the phone, so each that is gets the second tap once.
     */
    private fun assertNothingUnder(
        button: String,
        getThere: () -> Unit,
        next: String,
        shows: () -> String,
    ) {
        getThere()
        rule.waitForIdle()
        val place = rule.onNodeWithTag(button).fetchSemanticsNode().boundsInWindow
        click(button)
        waitFor(next)
        rule.waitForIdle()
        val once = shows()
        val under =
            rule
                .onAllNodes(hasClickAction() and hasAnyAncestor(hasTestTag("session.dock")))
                .fetchSemanticsNodes()
                .mapNotNull { node ->
                    val shared = node.boundsInWindow.intersect(place)
                    val name = node.config.getOrNull(SemanticsProperties.TestTag) ?: node.config.toString()
                    val at = shared.center - place.topLeft
                    if (shared.isEmpty) null else name to Offset(at.x / place.width, at.y / place.height)
                }
        assertTrue("Nothing in $next is where $button was", under.isNotEmpty())
        for ((name, at) in under) {
            scenario?.close()
            getThere()
            rule.waitForIdle()
            rule.doubleTapInPlace(button, within = "session.screen", at = at) { exists(next) }
            assertTrue("The second tap was $name's", exists(next))
            assertEquals("The second tap was $name's", once, shows())
            assertEquals("The second tap was $name's", 0, rule.onAllNodes(isFocused()).fetchSemanticsNodes().size)
        }
    }

    private fun startsWith(prefix: String) =
        SemanticsMatcher("has a test tag starting with $prefix") {
            it.config.getOrNull(SemanticsProperties.TestTag)?.startsWith(prefix) == true
        }

    @Test
    fun stepsMoveTheLoad() {
        at("set")
        waitFor("logger.load.entry")
        val before = figure(rule.drawn("logger.load.entry"))
        click("logger.load.plus")
        rule.waitUntil(timeoutMillis = 10_000) { figure(rule.drawn("logger.load.entry")) != before }
        assertTrue("The next load is more than $before", figure(rule.drawn("logger.load.entry")) > before)
    }

    @Test
    fun aCommaLoadUnderNorwegianLogsThatLoad() {
        // The device's own number format, as a Norwegian's keyboard and screen have it.
        at("set", "-locale", "nb-NO")
        waitFor("logger.load.entry")
        // The unit is the one the screen's own facts carry: whatever the seeded person lifts in.
        val unit = rule.drawn("logger.load.entry").substringAfter(' ')
        click("logger.load.entry")
        rule.onNodeWithTag("logger.load.entry").performTextReplacement("82,5")
        rule.onNodeWithTag("logger.load.entry").performImeAction()
        rule.waitUntil(timeoutMillis = 10_000) {
            exists("logger.load.entry") &&
                rule.drawn("logger.load.entry").startsWith("82,5")
        }
        assertEquals("82,5 $unit", rule.drawn("logger.load.entry"))
        click("logger.ratingOrange")
        waitFor("session.loggedSet")
        assertTrue(
            "The set logged shows 82,5: ${words("session.loggedSet")}",
            words("session.loggedSet").contains("82,5"),
        )
    }

    @Test
    fun aTypedLoadIsKeptWhenARatingIsTappedWithoutDone() {
        at("set", "-locale", "nb-NO")
        waitFor("logger.load.entry")
        click("logger.load.entry")
        rule.onNodeWithTag("logger.load.entry").performTextReplacement("82,5")
        rule.waitForTheKeyboard(checkNotNull(scenario), "logger.ratingOrange")
        // On a low screen the keyboard leaves the dock no room for the ratings, and they're scrolled to.
        rule.onNodeWithTag("logger.ratingOrange").performScrollTo()
        // No keyboard Done: the tap on a rating is the only thing that ends the typing.
        click("logger.ratingOrange")
        waitFor("session.loggedSet")
        assertTrue(
            "The set was logged at the typed load: ${words("session.loggedSet")}",
            words("session.loggedSet").contains("82,5"),
        )
    }

    /** On a phone as most are, 411 by 923 dp, nobody scrolls to them: they're in sight, whole, as the load is typed. */
    @Test
    fun theRatingsAreInSightOverTheKeyboardOnAnOrdinaryPhone() {
        sizes.resize(411, 923)
        at("set")
        waitFor("logger.load.entry")
        click("logger.load.entry")
        rule.waitForTheKeyboard(checkNotNull(scenario), "logger.load.entry")
        val cut = cut("over the keyboard", "logger.load.entry", *RATINGS)
        assertEquals("What doesn't show whole", emptyList<String>(), cut)
    }

    /**
     * Nobody should have to guess that there's a third answer. With large text on a small phone it's the numbers over them that scroll, and
     * the first of those shows whole too. 320 by 700 dp is about what an ordinary phone has left at its largest display size.
     */
    @Test
    fun everyAnswerShowsBeforeAnybodyScrolls() {
        val cut = mutableListOf<String>()
        // A set in parts fills a small phone at any text.
        sizes.resize(320, 640)
        launchAgain("rest-pause")
        waitFor("logger.ratingRed")
        cut += cut("Rest-pause", "logger.load.entry", *RATINGS)
        for ((window, scale) in listOf(
            (320 to 640) to 1.3f,
            (320 to 640) to 1.4f,
            (320 to 700) to 1.5f,
            (320 to 700) to 2f,
            (360 to 800) to 2f,
        )) {
            sizes.resize(window.first, window.second)
            withText(scale) {
                launchAgain("set")
                waitFor("logger.ratingRed")
                cut += cut("$window at $scale", "logger.load.entry", *RATINGS)
                atHowDidItGo()
                val first = if (exists("cardio.intensity.entry")) "cardio.intensity.entry" else "cardio.amount.entry"
                cut += cut("$window at $scale", first, *CARDIO_RATINGS)
            }
        }
        assertEquals("What doesn't show whole", emptyList<String>(), cut)
    }

    /** Over the keyboard on a low window the answers give way: the number being typed is what has to show, and a mark says there's more. */
    @Test
    fun theNumberBeingTypedShowsWholeOverTheKeyboard() {
        val cut = mutableListOf<String>()
        for ((window, scale) in listOf(
            (320 to 640) to 1f,
            (411 to 640) to 1f,
            (320 to 700) to 2f,
            (360 to 800) to 1.5f,
        )) {
            sizes.resize(window.first, window.second)
            withText(scale) {
                for (field in listOf("logger.load.entry", "logger.reps.entry")) {
                    launchAgain("set")
                    waitFor(field)
                    // The reps can be under the edge, over the answers.
                    rule.onNodeWithTag(field).performScrollTo()
                    click(field)
                    rule.waitForTheKeyboard(checkNotNull(scenario), field)
                    cut += cut("$window at $scale", field)
                    val answers = cut("", *RATINGS)
                    if (answers.isNotEmpty() && !aMarkSaysTheresMore()) {
                        cut += "$window at $scale: no mark, and not in sight:$answers"
                    }
                }
            }
        }
        assertEquals("What doesn't show whole", emptyList<String>(), cut)
    }

    /**
     * What scrolls in the dock can change as the keyboard comes, and the field has to be found where it is after that. With animations off, as
     * a person can set them, it's there at once.
     */
    @Test
    fun aNumberFurtherDownIsInSightAsItsTyped() {
        val cut = smallWithAnimationsOnAndOffThenOrdinary { where, number, _ -> cut(where, "$number.entry") }
        assertEquals("What doesn't show whole", emptyList<String>(), cut)
    }

    /** The keyboard goes with the tap that was held, and what scrolls can change again: the number shows, and why it was refused. */
    @Test
    fun aRefusedNumberIsInSightOnceTheKeyboardHasGone() {
        val cut =
            smallWithAnimationsOnAndOffThenOrdinary { where, number, answer ->
                rule.onNodeWithTag("$number.entry").performTextReplacement("1e2")
                rule.onNodeWithTag(answer).performSemanticsAction(SemanticsActions.OnClick)
                waitFor("$number.error")
                rule.waitUntil("The keyboard goes", timeoutMillis = 10_000) {
                    keyboardHeight(checkNotNull(scenario)) == 0
                }
                rule.waitToStandStill("$number.entry")
                cut(where, "$number.entry", "$number.error")
            }
        assertEquals("What doesn't show whole", emptyList<String>(), cut)
    }

    /**
     * What [looked] finds with a set's reps and a cardio piece's amount open over the keyboard, on a small phone with large text, where they
     * are far down, and on an ordinary one. It's told the number's tag and an answer's.
     */
    private fun smallWithAnimationsOnAndOffThenOrdinary(
        looked: (where: String, number: String, answer: String) -> List<String>,
    ): List<String> {
        val cut = mutableListOf<String>()
        val numbers = listOf("logger.reps" to RATINGS[0], "cardio.amount" to CARDIO_RATINGS[1])
        for ((window, text, animated) in listOf(
            Triple(320 to 700, 2f, true),
            Triple(320 to 700, 2f, false),
            Triple(411 to 891, 1f, true),
        )) {
            sizes.resize(window.first, window.second)
            withText(text) {
                withAnimations(animated) {
                    for ((number, answer) in numbers) {
                        if (number == "cardio.amount") atHowDidItGo() else launchAgain("set")
                        passTheDoubleTap()
                        waitFor("$number.entry")
                        rule.waitUntil("Animations are as set", timeoutMillis = 10_000) {
                            ValueAnimator.areAnimatorsEnabled() == animated
                        }
                        rule.onNodeWithTag("$number.entry").performScrollTo()
                        click("$number.entry")
                        rule.waitForTheKeyboard(checkNotNull(scenario), "$number.entry")
                        cut += looked("$number, $window at $text, animations $animated", number, answer)
                    }
                }
            }
        }
        return cut
    }

    /**
     * + puts a refused number right, and a second tap goes right after the first. What's under the finger by then is the same button, not an
     * answer or another number.
     */
    @Test
    fun aRefusedNumberPutRightStaysUnderTheFinger() {
        val gone = mutableListOf<String>()
        for ((window, text, number) in listOf(
            Triple(360 to 800, 1.3f, "cardio.time"),
            Triple(360 to 800, 1f, "logger.part.1.load"),
            Triple(320 to 700, 2f, "logger.reps"),
        )) {
            sizes.resize(window.first, window.second)
            withText(text) {
                val answer = refuse(number)
                val before = place("$number.plus")
                rule.onNodeWithTag("$number.plus").performClick()
                waitGone("$number.error")
                rule.waitToStandStill("$number.entry")
                val after = place("$number.plus")
                if (before != after) gone += "$number, $window at $text: + was at $before and is at $after"
                // And nothing is logged with the next tap there, whatever it's on.
                rule.onRoot().performTouchInput { click(before.center) }
                rule.waitForIdle()
                Thread.sleep(500)
                if (!exists(answer)) gone += "$number, $window at $text: it's logged"
            }
        }
        assertEquals("What a second tap meets", emptyList<String>(), gone)
    }

    /** Types what [number] can't be and taps an answer over it, as Swift holds it, the keyboard gone again. The answer's tag. */
    private fun refuse(number: String): String {
        val answer = if (number.startsWith("cardio")) CARDIO_RATINGS[1] else RATINGS[1]
        when {
            number == "cardio.time" -> {
                launchAgain("cardioBaseline")
                click("logger.done")
            }

            number.startsWith("logger.part") -> {
                launchAgain("drop-set")
                click(number.removeSuffix("load") + "weight")
            }

            else -> {
                launchAgain("set")
            }
        }
        waitFor("$number.entry")
        passTheDoubleTap()
        rule.onNodeWithTag("$number.entry").performScrollTo()
        click("$number.entry")
        rule.waitForTheKeyboard(checkNotNull(scenario), "$number.entry")
        rule.onNodeWithTag("$number.entry").performTextReplacement("1e2")
        rule.onNodeWithTag(answer).performSemanticsAction(SemanticsActions.OnClick)
        waitFor("$number.error")
        waitForNoKeyboard()
        rule.waitToStandStill("$number.entry")
        // Swift takes a tap right after the one it held as its second.
        passTheDoubleTap()
        rule.letADoubleTapPass()
        return answer
    }

    private fun waitForNoKeyboard() =
        rule.waitUntil("The keyboard goes", timeoutMillis = 10_000) { keyboardHeight(checkNotNull(scenario)) == 0 }

    private fun place(tag: String): Rect = rule.onNodeWithTag(tag).fetchSemanticsNode().boundsInRoot

    /** Done on the keyboard: it goes, the answers have their place back, and what was typed over them is still there to read. */
    @Test
    fun aNumberTypedIsStillInSightOnceTheKeyboardHasGone() {
        val cut =
            smallWithAnimationsOnAndOffThenOrdinary { where, number, _ ->
                rule.onNodeWithTag("$number.entry").performImeAction()
                waitForNoKeyboard()
                rule.waitToStandStill("$number.entry")
                cut(where, "$number.entry")
            }
        assertEquals("What doesn't show whole", emptyList<String>(), cut)
    }

    /** The usual way to log a set: a number, Done and an answer at once. Where all of it shows nothing jumps, and the tap counts. */
    @Test
    fun anAnswerIsTakenTheMomentTheKeyboardHasGone() {
        sizes.resize(411, 891)
        // The keyboard goes in one step then, and the tap can't come sooner.
        withAnimations(false) {
            launchAgain("set")
            waitFor("logger.load.entry")
            rule.waitUntil("Animations are off", timeoutMillis = 10_000) { !ValueAnimator.areAnimatorsEnabled() }
            click("logger.load.entry")
            rule.waitForTheKeyboard(checkNotNull(scenario), "logger.load.entry")
            rule.onNodeWithTag("logger.load.entry").performTextReplacement("100")
            rule.mainClock.autoAdvance = false
            rule.onNodeWithTag("logger.load.entry").performImeAction()
            rule.waitUntil("The keyboard goes", timeoutMillis = 10_000) {
                rule.mainClock.advanceTimeByFrame()
                keyboardHeight(checkNotNull(scenario)) == 0
            }
            tapForSomeFrames(RATINGS[0])
            waitFor("rest.clock")
            waitFor("session.loggedSet")
            assertEquals("Logged once", 1, rule.onAllNodesWithTag("session.loggedSet").fetchSemanticsNodes().size)
            assertTrue(words("session.loggedSet"), words("session.loggedSet").contains("100"))
        }
    }

    /** A finger's tap on [tag] while the test's clock is held: some frames go by between down and up. The clock runs again after it. */
    private fun tapForSomeFrames(tag: String) {
        rule.onNodeWithTag(tag).performTouchInput { down(center) }
        repeat(4) { rule.mainClock.advanceTimeByFrame() }
        rule.onNodeWithTag(tag).performTouchInput { up() }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
    }

    /** On an ordinary phone too the numbers can scroll by themselves, under answers that hardly move as they come to. */
    @Test
    fun anAnswerThatWasThereIsTakenWithADropsWeightOpen() =
        assertTakenAsTheKeyboardGoes("drop-set", "logger.part.1.load", text = 1f)

    @Test
    fun anAnswerThatWasThereIsTakenWithBurstsInLargerText() =
        assertTakenAsTheKeyboardGoes("rest-pause", "logger.load", text = 1.3f)

    /** At 360 by 800: a weight is typed in [number], and Just right tapped as the numbers come to scroll by themselves. */
    private fun assertTakenAsTheKeyboardGoes(
        point: String,
        number: String,
        text: Float,
    ) {
        // What only this set's dock has, and where it says the weight.
        val own = if (point == "drop-set") "logger.part.1.weight" else "logger.addBurst"
        val typed = if (point == "drop-set") own else "$number.entry"
        sizes.resize(360, 800)
        withText(text) {
            for (animated in listOf(true, false)) {
                withAnimations(animated) {
                    launchAgain(point)
                    if (point == "drop-set") click(own)
                    passTheDoubleTap()
                    rule.waitUntil("Animations are as set", timeoutMillis = 10_000) {
                        ValueAnimator.areAnimatorsEnabled() == animated
                    }
                    type("$number.entry", "40")
                    theNumbersScrollAfter("$number.entry") { rule.onNodeWithTag("$number.entry").performImeAction() }
                    tapForSomeFrames(RATINGS[0])
                    waitFor("rest.clock")
                    // Once: it's the last set of its exercise, and a second tap's would be the next one's. Taking one back opens this very set.
                    passTheDoubleTap()
                    click("rest.undo")
                    waitFor(own)
                    assertTrue("Animations $animated: ${rule.drawn(typed)}", "40" in rule.drawn(typed))
                }
            }
        }
    }

    /**
     * The first cardio piece asks for more, and its answers go down as the keyboard does. A tap where the same one was counts. Where another
     * was it's the second of two, until the time those take has gone.
     */
    @Test
    fun anAnswerIsTakenForWhatWasUnderTheFinger() {
        sizes.resize(360, 800)
        withText(1.3f) {
            for (same in listOf(false, true)) {
                launchAgain("cardioBaseline")
                click("logger.done")
                passTheDoubleTap()
                type("cardio.amount.entry", "20")
                // By hand: where it goes in one step the keyboard was under the finger, and a tap there counts.
                val letGo = lowerTheKeyboard(checkNotNull(scenario))
                rule.waitToStandStill("cardio.amount.entry")
                val were = CARDIO_RATINGS.map(::place)
                theNumbersScrollAfter("cardio.amount.entry", letGo)
                val are = CARDIO_RATINGS.map(::place)
                val shared =
                    were.indices.firstNotNullOfOrNull { was ->
                        are.indices
                            .filter { (it == was) == same }
                            .map { were[was].intersect(are[it]) }
                            .firstOrNull { it.width > 4 && it.height > 4 }
                    }
                val finger = checkNotNull(shared) { "On the same one $same: $were, then $are" }.center
                tapForSomeFrames(finger)
                if (!same) {
                    Thread.sleep(500)
                    assertTrue("It's answered at $finger: $were, then $are", exists(CARDIO_RATINGS[1]))
                    rule.letADoubleTapPass()
                    rule.onRoot().performTouchInput { click(finger) }
                }
                waitGone(CARDIO_RATINGS[1])
            }
        }
    }

    /** [goes] takes the keyboard of [entry] away. Until the numbers scroll by themselves again, with the test's clock held from then on. */
    private fun theNumbersScrollAfter(
        entry: String,
        goes: () -> Unit,
    ) {
        rule.mainClock.autoAdvance = false
        goes()
        rule.waitUntil("The numbers scroll by themselves again", timeoutMillis = 10_000) {
            rule.mainClock.advanceTimeByFrame()
            scrolling(entry).config[SemanticsProperties.VerticalScrollAxisRange].maxValue() > 0
        }
    }

    private fun tapForSomeFrames(point: Offset) {
        rule.onRoot().performTouchInput { down(point) }
        repeat(4) { rule.mainClock.advanceTimeByFrame() }
        rule.onRoot().performTouchInput { up() }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
    }

    /**
     * The answers come up from under the edge as the keyboard goes, by as far as the dock was from its end. Where Just right was just before
     * is Easy then, and where the reps' + was is Just right: a tap meant for the one would be the other. Where Easy was too it's meant.
     */
    @Test
    fun anAnswerThatComesUpUnderTheFingerTakesNoTap() {
        sizes.resize(320, 700)
        withText(2f) {
            val (justRight, easy) = RATINGS
            for ((was, answer) in listOf(justRight to easy, easy to easy, "logger.reps.plus" to justRight)) {
                launchAgain("set")
                waitFor("logger.reps.entry")
                rule.onNodeWithTag("logger.reps.entry").performScrollTo()
                click("logger.reps.entry")
                rule.waitForTheKeyboard(checkNotNull(scenario), "logger.reps.entry")
                assertNotEquals("An answer is under the edge first", emptyList<String>(), cut("", *RATINGS))
                assertTapGoesBy(was, answer)
            }
        }
    }

    /**
     * What stood where before the keyboard came says nothing once it goes, also where a finger held the dock still meanwhile and it went to
     * what's typed only after. (It has no glide a finger could break off: it follows the keyboard in the keyboard's own frames.)
     */
    @Test
    fun aDockHeldAsTheKeyboardComesLeavesNoOldPlaces() {
        sizes.resize(320, 700)
        withText(2f) {
            launchAgain("set")
            waitFor("logger.reps.entry")
            rule.onNodeWithTag("logger.reps.entry").performScrollTo()
            rule.letADoubleTapPass()
            click("logger.reps.entry")
            val dock = scrolling(RATINGS[0]).boundsInRoot.topCenter + Offset(0f, 4f)
            rule.onRoot().performTouchInput { down(dock) }
            rule.waitUntil("The keyboard comes", timeoutMillis = 10_000) { keyboardHeight(checkNotNull(scenario)) > 0 }
            rule.letADoubleTapPass()
            rule.onRoot().performTouchInput { up() }
            rule.waitForTheKeyboard(checkNotNull(scenario), "logger.reps.entry")
            rule.onNodeWithTag("logger.reps.entry").performTextReplacement("7")
            assertTapGoesBy(RATINGS[0], RATINGS[1])
        }
    }

    /**
     * The reps' keyboard goes, and a tap comes at once where [answer] is now and [was] stood just before: it counts if that's the same one,
     * and else only once a double tap's time has gone.
     */
    private fun assertTapGoesBy(
        was: String,
        answer: String,
    ) {
        // By hand: where it goes in one step the keyboard was under the finger, and a tap there counts.
        val letGo = lowerTheKeyboard(checkNotNull(scenario))
        // Halfway down, wherever opening the number has left it: the answers come up by as far as the dock is from its end.
        val dock = scrolling(RATINGS[0]).config
        val down = dock[SemanticsProperties.VerticalScrollAxisRange].let { it.maxValue() / 2 - it.value() }
        rule.runOnUiThread { check(checkNotNull(dock[SemanticsActions.ScrollBy].action).invoke(0f, down)) }
        rule.waitToStandStill("logger.reps.entry")
        val before = place(was)
        theNumbersScrollAfter("logger.reps.entry", letGo)
        val after = place(answer)
        // The middle of the answer, where it was there itself, or of what it has come over.
        val finger = if (was == answer) after.center else after.intersect(before).center
        val said = "$finger: $was was at $before, $answer is at $after"
        assertTrue(said, finger in before && finger in after)
        tapForSomeFrames(finger)
        if (was != answer) {
            Thread.sleep(500)
            assertFalse("The set is logged, $said", exists("rest.clock"))
            rule.letADoubleTapPass()
            rule.onRoot().performTouchInput { click(finger) }
        }
        waitFor("rest.clock")
    }

    /** A tap on a drop's weight opens its stepper under the last of the rows, and one more burst can begin a row: both where the edge is. */
    @Test
    fun whatATapOpensOrAddsIsInSight() {
        val cut = mutableListOf<String>()
        for ((width, height) in listOf(360 to 800, 320 to 640)) {
            sizes.resize(width, height)
            launchAgain("drop-set")
            waitFor("logger.part.1.weight")
            for (drop in 1..2) {
                rule.onNodeWithTag("logger.part.$drop.weight").performScrollTo()
                click("logger.part.$drop.weight")
                waitFor("logger.part.$drop.load.entry")
                rule.waitToStandStill("logger.part.$drop.load.entry")
                cut += cut("$width by $height", "logger.part.$drop.load.entry", "logger.part.$drop.load.plus")
            }
            launchAgain("rest-pause")
            waitFor("logger.addBurst")
            rule.onNodeWithTag("logger.addBurst").performScrollTo()
            click("logger.addBurst")
            waitFor("logger.part.4")
            rule.waitToStandStill("logger.part.4")
            cut += cut("$width by $height", "logger.part.4")
        }
        assertEquals("What doesn't show whole", emptyList<String>(), cut)
    }

    /** And while a number is typed, which the tap ends: the keyboard goes, and it's what was opened or added that comes back into sight. */
    @Test
    fun whatATapOpensOrAddsIsInSightAlsoAfterTyping() {
        sizes.resize(360, 800)
        launchAgain("drop-set")
        click("logger.part.1.weight")
        type("logger.part.1.load.entry", "12.5")
        click("logger.part.2.weight")
        waitFor("logger.part.2.load.entry")
        waitForNoKeyboard()
        rule.waitToStandStill("logger.part.2.load.entry")
        val cut = cut("360 by 800", "logger.part.2.load.entry", "logger.part.2.load.plus").toMutableList()
        sizes.resize(320, 640)
        launchAgain("rest-pause")
        type("logger.reps.entry", "7")
        rule.onNodeWithTag("logger.addBurst").performScrollTo()
        click("logger.addBurst")
        waitFor("logger.part.4")
        waitForNoKeyboard()
        rule.waitToStandStill("logger.part.4")
        cut += cut("320 by 640", "logger.part.4")
        assertEquals("What doesn't show whole", emptyList<String>(), cut)
    }

    private fun type(
        tag: String,
        text: String,
    ) {
        waitFor(tag)
        rule.onNodeWithTag(tag).performScrollTo()
        click(tag)
        rule.waitForTheKeyboard(checkNotNull(scenario), tag)
        rule.onNodeWithTag(tag).performTextReplacement(text)
    }

    /**
     * The fourth burst is the last there's room for: "Add a burst" goes, and what takes one off comes to where it was. Then the dock scrolls
     * to the fourth, or grows by its row where it shows whole. The second of two taps takes nothing off again, and changes no other number,
     * whether it comes before the row does or after.
     */
    @Test
    fun twoTapsOnTheLastAddABurstAddOne() {
        val wrong = mutableListOf<String>()
        for ((across, between) in listOf(0.9f to 0L, 0.9f to 100L, 0.5f to 100L, 0.1f to 100L)) {
            inEachDock { size ->
                val expected = numbers() + ("logger.part.4" to rule.drawn("logger.part.3"))
                twoTaps("logger.addBurst", across, between) { exists("logger.part.4") }
                if (numbers() != expected) wrong += "$size, $across across after $between: ${numbers()} for $expected"
            }
        }
        assertEquals(emptyList<String>(), wrong)
    }

    /** The other way round, "Add a burst" comes back under the finger, or what stands over the bursts comes down to it. */
    @Test
    fun twoTapsThatTakeTheFourthOffTakeOne() {
        val wrong = mutableListOf<String>()
        inEachDock { size ->
            val expected = numbers()
            addTheFourth()
            twoTaps("logger.removeBurst") { !exists("logger.part.4") }
            if (numbers() != expected) wrong += "$size: ${numbers()} for $expected"
        }
        assertEquals(emptyList<String>(), wrong)
    }

    /** Where the same thing is still under the finger two quick taps are two: the dock's own hold and the page's both let the second through. */
    @Test
    fun twoTapsOnAddABurstAddTwoWhereItStaysPut() {
        // Three bursts to a row, and the dock shows whole.
        sizes.resize(411, 914)
        launchAgain("rest-pause")
        for (burst in listOf(3, 2)) {
            waitFor("logger.removeBurst")
            rule.onNodeWithTag("logger.removeBurst").performScrollTo()
            click("logger.removeBurst")
            waitGone("logger.part.$burst")
            rule.letADoubleTapPass()
        }
        val one = numbers()
        val was = place("logger.addBurst")
        twoTaps("logger.addBurst") { exists("logger.part.2") }
        val more = listOf("logger.part.2", "logger.part.3").associateWith { rule.drawn("logger.part.1") }
        assertEquals("It stays put", was, place("logger.addBurst"))
        assertEquals("One, and the two", one + more, numbers())
    }

    /** Somebody quick who takes one off and means to add it after all: where there was nothing to press before, a tap is never lost. */
    @Test
    fun aQuickTapWhereNothingStoodCounts() =
        inEachDock { size ->
            addTheFourth()
            val before = pressables()
            val finger = place("logger.removeBurst").center
            rule.letADoubleTapPass()
            rule.mainClock.autoAdvance = false
            rule.onRoot().performTouchInput { click(finger) }
            rule.waitUntil("The fourth goes", timeoutMillis = 10_000) {
                rule.mainClock.advanceTimeByFrame()
                !exists("logger.part.4") && exists("logger.addBurst")
            }
            repeat(2) { rule.mainClock.advanceTimeByFrame() }
            val add = place("logger.addBurst")
            val clear = (0 until add.width.toInt()).map { add.centerLeft + Offset(it.toFloat(), 0f) }
            val next = clear.firstOrNull { point -> before.none { point in it.inflate(1f) } }
            assertTrue("$size: all of $add was on something: $before", next != null)
            rule.onRoot().performTouchInput { click(checkNotNull(next)) }
            rule.mainClock.autoAdvance = true
            rule.waitUntil("$size: it's there again, tapped at $next", timeoutMillis = 10_000) {
                exists("logger.part.4")
            }
        }

    /** A rest-pause set whose dock scrolls, and one whose dock shows whole. */
    private fun inEachDock(check: (String) -> Unit) {
        for ((width, height) in listOf(320 to 640, 411 to 914)) {
            sizes.resize(width, height)
            launchAgain("rest-pause")
            waitFor("logger.addBurst")
            rule.onNodeWithTag("logger.addBurst").performScrollTo()
            check("$width by $height")
        }
    }

    private fun addTheFourth() {
        click("logger.addBurst")
        waitFor("logger.part.4")
        rule.waitToStandStill("logger.part.4")
        rule.onNodeWithTag("logger.removeBurst").performScrollTo()
    }

    /** The set's reps and those of its bursts, as the dock has them. */
    private fun numbers(): Map<String, String> =
        (listOf("logger.reps.entry") + (1..4).map { "logger.part.$it" })
            .filter(::exists)
            .associateWith { rule.drawn(it) }

    private fun pressables(): List<Rect> =
        rule
            .onAllNodes(hasClickAction() and hasAnyAncestor(hasTestTag("session.dock")))
            .fetchSemanticsNodes()
            .map { it.boundsInRoot }

    /**
     * Both in one place, the second as soon as the first is [answered] and laid out. The test's clock goes slower than the phone's until
     * then: a double tap's time would be over before a busy emulator's answer, and the page moved. The app answers one after the other, so
     * the second has its answer too once a tap on the weight, which stands clear of the bursts, has changed that.
     */
    private fun twoTaps(
        tag: String,
        across: Float = 0.5f,
        between: Long = 100,
        answered: () -> Boolean,
    ) {
        val asked = mutableListOf<Long>()
        rule.doubleTapInPlace(tag, within = "session.dock", at = Offset(across, 0.5f), between = between) {
            Thread.sleep(100)
            asked += rule.mainClock.currentTime
            answered()
        }
        // With the first frame and the touches themselves.
        val apart = asked.last() - asked.first() + between + 50
        assertTrue("$apart ms is too long for a double tap", apart < ViewConfiguration.getDoubleTapTimeout())
        val load = rule.drawn("logger.load.entry")
        rule.onNodeWithTag("logger.load.plus").performScrollTo()
        click("logger.load.plus")
        rule.waitUntil("Both are answered", timeoutMillis = 10_000) { rule.drawn("logger.load.entry") != load }
    }

    /** What's said to a screen reader stands in the dock too, and a set that just fits has nothing to give it. */
    @Test
    fun whatIsSaidTakesNoRoom() {
        sizes.resize(360, 800)
        launchAgain("rest-pause")
        waitFor("logger.part.3")
        rule.waitForIdle()
        val before = place("session.dock") to place("logger.part.3")
        assertEquals("Nothing is said yet, and it fits", emptyList<String>(), cut("", "logger.part.3"))
        logOneAndTakeItBack()
        assertEquals("The dock is as it was", before, place("session.dock") to place("logger.part.3"))
        assertEquals("What doesn't show whole", emptyList<String>(), cut("", "logger.part.3", *RATINGS))
        assertFalse("There's no more", aMarkSaysTheresMore())
    }

    /** The set in front is the same, and the dock has said something. */
    private fun logOneAndTakeItBack() {
        click(RATINGS[1])
        waitFor("rest.undo")
        passTheDoubleTap()
        click("rest.undo")
        waitFor(RATINGS[1])
        waitFor("session.announcement")
        rule.waitForIdle()
    }

    /**
     * On a phone whose points aren't whole pixels too, 420 to the inch as most of Google's are: a slab one pixel too tall for its place would
     * put a mark of its own over the right one, as long as the dock. 248 rounds the same way, on the least Android that takes no more.
     */
    @Test
    fun theMarkIsAsLongAsWhatShowsAtAnyDensity() {
        for (dpi in if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) listOf(248) else listOf(248, 420)) {
            scenario?.close()
            sizes.resize(360, 731, dpi)
            launchAgain("rest-pause")
            waitFor("logger.part.3")
            logOneAndTakeItBack()
            val scrolls = scrolling("logger.load.entry")
            val more = scrolls.config[SemanticsProperties.VerticalScrollAxisRange].maxValue()
            assertTrue("At $dpi there's more than shows", more > 0)
            val shows = scrolls.boundsInRoot.height
            assertEquals("The mark at $dpi", shows * shows / (shows + more), mark().toFloat(), 2.5f * dpi / 160)
        }
    }

    /** The nearest thing round [tag] that scrolls. */
    private fun scrolling(tag: String): SemanticsNode =
        generateSequence(rule.onNodeWithTag(tag).fetchSemanticsNode().parent) { it.parent }
            .first { it.config.contains(SemanticsProperties.VerticalScrollAxisRange) }

    /**
     * While a number is typed the whole dock scrolls, also where the answers would fit over the keyboard, as here: what scrolls is the same
     * from the keyboard's first step to its last.
     */
    @Test
    fun allOfTheDockScrollsWhileANumberIsTyped() {
        sizes.resize(360, 800)
        withText(1.3f) {
            atHowDidItGo()
            passTheDoubleTap()
            click("cardio.amount.entry")
            rule.waitForTheKeyboard(checkNotNull(scenario), "cardio.amount.entry")
            val numbers = scrolling("cardio.amount.entry").config[SemanticsProperties.VerticalScrollAxisRange]
            assertEquals("The numbers don't by themselves", 0f, numbers.maxValue())
            assertTrue("The dock does", aMarkSaysTheresMore())
            assertEquals("The number shows", emptyList<String>(), cut("", "cardio.amount.entry"))
        }
    }

    /** Where everything shows there's nothing to say. */
    @Test
    fun noMarkStandsBesideADockThatShowsWhole() {
        sizes.resize(411, 891)
        at("set")
        waitFor("logger.ratingRed")
        rule.waitForIdle()
        assertFalse("There's no more", aMarkSaysTheresMore())
    }

    /** Which of these don't show whole, as they are when the page has come to rest: cut off by what scrolls, or under the keyboard. */
    private fun cut(
        where: String,
        vararg tags: String,
    ): List<String> {
        rule.waitForIdle()
        val page = rule.onRoot().fetchSemanticsNode()
        val foot = page.size.height - keyboardHeight(checkNotNull(scenario))
        return tags.mapNotNull { tag ->
            val node = rule.onNodeWithTag(tag).fetchSemanticsNode()
            val shows = (minOf(node.boundsInRoot.bottom, foot.toFloat()) - node.boundsInRoot.top).roundToInt()
            if (shows == node.size.height) null else "$where: $tag shows $shows of ${node.size.height}"
        }
    }

    /** Whether there's a mark, and not one as long as the dock, which would say that this is all. */
    private fun aMarkSaysTheresMore(): Boolean {
        val whole = place("session.dock").height - 32 * context.resources.displayMetrics.density
        return mark() in 1 until (whole * 0.98f).toInt()
    }

    /** How long the mark in the dock's margin on the right is, in pixels: 0 without one, since the margin is bare. */
    private fun mark(): Int {
        val dock = rule.onNodeWithTag("session.dock").captureToImage().toPixelMap()
        val dp = context.resources.displayMetrics.density
        val mark = dock.width - (8.5f * dp).roundToInt()
        val beside = dock.width - (13 * dp).roundToInt()
        // Within the round corners, where the one is outside them before the other.
        val corner = (14 * dp).roundToInt()
        return (corner until dock.height - corner).count { dock[mark, it] != dock[beside, it] }
    }

    @Test
    fun aTypedReadingIsKeptWhenTheSaunaIsStarted() {
        at("heat", "-gymSauna")
        waitFor("heat.thermometer.entry")
        // iOS's hint for the reading (`Thermometer` in SetLogger.swift).
        val hint =
            rule
                .onNodeWithTag("heat.thermometer.entry")
                .fetchSemanticsNode()
                .config[SemanticsActions.OnClick]
                .label
        assertEquals("Type the reading", hint)
        click("heat.thermometer.entry")
        rule.onNodeWithTag("heat.thermometer.entry").performTextReplacement("190")
        rule.waitForTheKeyboard(checkNotNull(scenario), "heat.start")
        click("heat.start")
        waitFor("heat.done")
        rule.waitUntil(timeoutMillis = 10_000) { rule.drawn("heat.thermometer.entry").contains("190") }
        assertTrue("The reading shown is the typed one", rule.drawn("heat.thermometer.entry").contains("190"))
    }

    @Test
    fun theStepsOfAPartSayWhichPartTheyMove() {
        at("rest-pause")
        waitFor("logger.part.1")
        assertEquals("Fewer reps, Burst 1", description("logger.part.1.minus"))
        assertEquals("More reps, Burst 1", description("logger.part.1.plus"))
        launchAgain("drop-set")
        waitFor("logger.part.2")
        assertEquals("Fewer reps, Drop 2", description("logger.part.2.minus"))
        assertEquals("More reps, Drop 2", description("logger.part.2.plus"))
    }

    @Test
    fun theLoadAndRepsStackOnAPhoneAndShareARowWhereTheyFit() {
        at("set")
        waitFor("logger.reps.minus")
        val stacked = top("logger.reps.minus") > top("logger.load.minus")
        assertTrue("On the narrow phone one is over the other", stacked)
        // WindowManager holds a forced size to a multiple of the display's own: API 31 allows twice each side (a later release
        // three times the longer one), so ask for twice, which both allow, and set the density that makes it 400 dp wide, where
        // the dock's content (352 dp) is past where the two fit.
        val metrics = context.resources.displayMetrics
        val width = metrics.widthPixels * 2
        val height = metrics.heightPixels * 2
        val density = width * 160 / 400
        try {
            shell("wm size ${width}x$height")
            shell("wm density $density")
            // A fresh page at the new size, not the old one recreated under the rule: what the layout does is what is asked.
            launchAgain("set")
            waitFor("logger.reps.minus")
            assertEquals(
                "The display took the size asked for",
                width,
                rule
                    .onRoot()
                    .fetchSemanticsNode()
                    .size.width,
            )
            rule.waitUntil(timeoutMillis = 20_000) {
                exists("logger.reps.minus") && top("logger.reps.minus") == top("logger.load.minus")
            }
            assertTrue(
                "The reps are beside the load, to its right",
                left("logger.reps.minus") > left("logger.load.plus"),
            )
            // iOS caps the reps at 132 pt.
            val reps = (left("logger.reps.plus") - left("logger.reps.minus")) / context.resources.displayMetrics.density
            assertTrue("The reps stepper is narrow beside the load, $reps dp", reps < 132f)
        } finally {
            shell("wm size reset")
            shell("wm density reset")
        }
    }

    private fun launchAgain(point: String) {
        scenario?.close()
        at(point)
    }

    private fun description(tag: String): String =
        rule
            .onAllNodesWithTag(tag, useUnmergedTree = true)[0]
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.ContentDescription)
            ?.joinToString()
            .orEmpty()

    private fun top(tag: String): Float =
        rule
            .onAllNodesWithTag(tag, useUnmergedTree = true)[0]
            .fetchSemanticsNode()
            .boundsInRoot.top

    private fun left(tag: String): Float =
        rule
            .onAllNodesWithTag(tag, useUnmergedTree = true)[0]
            .fetchSemanticsNode()
            .boundsInRoot.left

    @Test
    fun aRefusedLoadSaysSo() {
        at("set")
        waitFor("logger.load.entry")
        val before = rule.drawn("logger.load.entry")
        click("logger.load.entry")
        rule.onNodeWithTag("logger.load.entry").performTextReplacement("82,5,0")
        rule.onNodeWithTag("logger.load.entry").performImeAction()
        waitFor("logger.load.error")
        assertEquals("The load is as it was", before, rule.drawn("logger.load.entry"))
    }

    @Test
    fun undoInTheRestOpensTheSetAgain() {
        at("rest")
        waitFor("session.loggedSet")
        click("rest.undo")
        // The set is open again in the list, and the rest is the one before it, as iOS's Undo puts it back.
        waitGone("session.loggedSet")
        waitFor("rest.eyebrow")
        assertEquals("REST · WARM-UP LOGGED", words("rest.eyebrow"))
    }

    @Test
    fun skipEndsTheRest() {
        at("rest")
        click("rest.skip")
        waitFor("logger.panel")
        assertFalse("The rest went", exists("rest.panel"))
    }

    @Test
    fun aRecreateMidRestKeepsTheRest() {
        at("rest")
        waitFor("rest.clock")
        val before = seconds(words("rest.clock"))
        scenario!!.recreate()
        waitFor("rest.clock")
        val after = seconds(words("rest.clock"))
        assertTrue("The rest ran on from $before, not back to $after", after <= before && before - after <= 3)
        assertTrue("Undo is still there", exists("rest.undo"))
    }

    @Test
    fun aFoldMidRestKeepsTheRest() {
        val arguments = InstrumentationRegistry.getArguments()
        val size =
            checkNotNull(
                arguments.getString("foldableSize"),
            ) { "The run gives the foldable's size (Scripts/android.sh)" }
        val density = checkNotNull(arguments.getString("foldableDensity")) { "The run gives the foldable's density" }
        at("rest")
        waitFor("rest.clock")
        val before = seconds(words("rest.clock"))
        val width =
            rule
                .onRoot()
                .fetchSemanticsNode()
                .size.width
        try {
            shell("wm size $size")
            shell("wm density $density")
            rule.waitUntil(timeoutMillis = 20_000) {
                exists("rest.clock") && rule
                    .onRoot()
                    .fetchSemanticsNode()
                    .size.width != width
            }
            val after = seconds(words("rest.clock"))
            assertTrue("The rest ran on from $before, not back to $after", after <= before && before - after <= 20)
            assertTrue("Undo is still there", exists("rest.undo"))
        } finally {
            shell("wm size reset")
            shell("wm density reset")
        }
        rule.waitUntil(timeoutMillis = 20_000) {
            exists("rest.clock") &&
                rule
                    .onRoot()
                    .fetchSemanticsNode()
                    .size.width == width
        }
    }

    /** A shell command as the shell runs it, read to its end so it has finished when this returns. */
    private fun shell(command: String): String {
        val output = instrumentation.uiAutomation.executeShellCommand(command)
        val said =
            android.os.ParcelFileDescriptor
                .AutoCloseInputStream(output)
                .use { it.readBytes().decodeToString() }
        assertFalse("$command failed: $said", said.contains("rror"))
        return said
    }

    @Test
    fun theMobilityQuestionDoIt() {
        at("mobility")
        waitFor("session.mobilityDoIt")
        assertTrue("The question is in the engine's words", words("session.mobilityQuestion").isNotBlank())
        click("session.mobilityDoIt")
        waitGone("session.mobilityDoIt")
        assertTrue("The dock moved on to a set", exists("logger.panel"))
    }

    @Test
    fun theMobilityQuestionSkip() {
        at("mobility")
        click("session.mobilitySkip")
        waitGone("session.mobilitySkip")
        assertTrue("The dock is still there", exists("session.dock"))
    }

    @Test
    fun aDropSetShowsItsDrops() {
        at("drop-set")
        waitFor("logger.part.1")
        assertTrue(
            "The first drop's reps are a guess: ${rule.drawn("logger.part.1")}",
            rule.drawn("logger.part.1").contains("about"),
        )
        assertTrue("A drop has its weight to change", exists("logger.part.1.weight"))
    }

    @Test
    fun aRestPauseSetShowsItsBursts() {
        at("rest-pause")
        waitFor("logger.part.1")
        assertTrue("Bursts can be added or taken off", exists("logger.addBurst") || exists("logger.removeBurst"))
        val before = rule.drawn("logger.part.1")
        // On a phone this small it's under the edge, over the answers.
        rule.onNodeWithTag("logger.part.1.plus").performScrollTo()
        click("logger.part.1.plus")
        rule.waitUntil(timeoutMillis = 10_000) { rule.drawn("logger.part.1") != before }
        assertNotEquals(before, rule.drawn("logger.part.1"))
    }

    @Test
    fun theSaunaLogsARating() {
        at("heat", "-gymSauna")
        click("heat.start")
        waitFor("heat.done")
        assertTrue("The countdown runs", exists("heat.clock"))
        passTheDoubleTap()
        click("heat.done")
        waitFor("heat.ratingOrange")
        click("heat.ratingOrange")
        waitGone("heat.ratingOrange")
        assertTrue("The dock moved on", exists("session.dock"))
    }

    /** iOS's link under the warning, while the sauna is there to do; asked how it was, there's nothing left to look up. */
    @Test
    fun theSaunasNumbersHaveTheirSources() {
        at("heat", "-gymSauna")
        waitFor("heat.sources")
        rule.onNodeWithTag("heat.sources").performScrollTo().performClick()
        waitFor("sources.sheet")
        assertEquals("SAUNA AND STEAM", words("sources.topic"))
        click("sources.done")
        waitGone("sources.sheet")
        rule.letADoubleTapPass()
        click("heat.start")
        waitFor("heat.done")
        passTheDoubleTap()
        click("heat.done")
        waitFor("heat.ratingOrange")
        assertFalse("The question has no link", exists("heat.sources"))
    }

    /** What coming back from the browser can be on a phone short of memory: the page is made again, and the list stays as it was. */
    @Test
    fun everySourceIsStillOpenAfterARecreate() {
        at("heat", "-gymSauna")
        waitFor("heat.sources")
        rule.onNodeWithTag("heat.sources").performScrollTo().performClick()
        waitFor("sources.all")
        rule.onNodeWithTag("sources.all").performScrollTo().performClick()
        waitGone("sources.all")
        val topics = rule.onAllNodesWithTag("sources.topic").fetchSemanticsNodes().size
        assertTrue("Every source is more than the sauna's own", topics > 1)
        scenario!!.recreate()
        waitFor("sources.topic")
        rule.waitForIdle()
        assertEquals(topics, rule.onAllNodesWithTag("sources.topic").fetchSemanticsNodes().size)
        assertFalse("Asked for, it isn't offered again", exists("sources.all"))
        click("sources.done")
        waitGone("sources.sheet")
    }

    @Test
    fun cardioThatWasntFinishedAsksHowFarAndLogs() {
        at("cardio")
        click("logger.startTimer")
        waitFor("logger.timer")
        passTheDoubleTap()
        click("logger.done")
        waitFor("cardio.ratingMissed")
        val amount = rule.drawn("cardio.amount.entry")
        passTheDoubleTap()
        click("cardio.ratingMissed")
        waitFor("cardio.logHowFar")
        assertFalse("Only the amount is asked for", exists("cardio.intensity.entry"))
        click("cardio.amount.minus")
        rule.waitUntil(timeoutMillis = 10_000) { rule.drawn("cardio.amount.entry") != amount }
        passTheDoubleTap()
        click("cardio.logHowFar")
        waitGone("cardio.logHowFar")
        assertTrue("The dock moved on", exists("session.dock"))
    }

    /** A number's field opens with the number selected, so what's typed takes its place, as a tap on it promises. */
    @Test
    fun typingOverANumberReplacesIt() {
        at("cardio")
        click("logger.startTimer")
        waitFor("logger.timer")
        passTheDoubleTap()
        click("logger.done")
        waitFor("cardio.amount.entry")
        assertTrue("It holds the amount asked for", figure(rule.drawn("cardio.amount.entry")) > 0)
        typeOver("cardio.amount", "75")
        launchAgain("set")
        waitFor("logger.load.entry")
        typeOver("logger.load", "75")
    }

    /** Opens a number's field, types as a keyboard does (where the cursor is, over what's selected), confirms it and reads it. */
    private fun typeOver(
        stepper: String,
        text: String,
    ) {
        val entry = "$stepper.entry"
        click(entry)
        rule.onNodeWithTag(entry).performTextInput(text)
        rule.onNodeWithTag(entry).performImeAction()
        // Taken, or refused when the old digits are still in it.
        rule.waitUntil(timeoutMillis = 10_000) {
            exists("$stepper.error") || rule.drawn(entry).startsWith(text)
        }
        assertEquals(text.toDouble(), figure(rule.drawn(entry)), 0.0)
    }

    /** On the emulator's own 320 dp, "Didn't finish" beside the other two lost its second word at a text size of 1.4. */
    @Test
    fun theRatingsStackRatherThanLoseAWord() {
        atHowDidItGo()
        assertEquals("Three across at normal text", top("cardio.ratingEasy"), top("cardio.ratingMissed"), 0f)
        withText(1.4f) {
            atHowDidItGo()
            assertTrue("One under another", top("cardio.ratingMissed") > top("cardio.ratingJustRight"))
            assertTrue("One under another", top("cardio.ratingJustRight") > top("cardio.ratingEasy"))
        }
    }

    private fun atHowDidItGo() {
        launchAgain("cardio")
        click("logger.done")
        waitFor("cardio.ratingMissed")
    }

    /** With the system's text at [scale], put back afterwards. */
    private fun withText(
        scale: Float,
        body: () -> Unit,
    ) {
        try {
            setTextSize(scale)
            body()
        } finally {
            setTextSize(1f)
        }
    }

    /** With the system's animations [on] or off, put back afterwards as they were. */
    private fun withAnimations(
        on: Boolean,
        body: () -> Unit,
    ) {
        val before = shell("settings get global animator_duration_scale").trim()
        try {
            shell("settings put global animator_duration_scale ${if (on) 1 else 0}")
            body()
        } finally {
            shell(
                if (before == "null") {
                    "settings delete global animator_duration_scale"
                } else {
                    "settings put global animator_duration_scale $before"
                },
            )
        }
    }

    @Test
    fun cardiosQuestionsAreAnnounced() {
        atHowDidItGo()
        waitToHear("How did it go?")
        passTheDoubleTap()
        click("cardio.ratingMissed")
        waitToHear("How far did you get?")
        click("cardio.back")
        waitToHear("How did it go?")
        passTheDoubleTap()
        click("cardio.ratingJustRight")
        waitToHear("Logged")
    }

    private fun waitToHear(words: String) =
        rule.waitUntil("Says $words", timeoutMillis = 10_000) {
            exists("session.announcement") && description("session.announcement").replace("\u200B", "") == words
        }

    /** What a button does belongs to its action ("double tap to …"): a state would be read as something it's in. */
    @Test
    fun keepGoingSaysWhatItDoes() {
        at("cardio")
        click("logger.startTimer")
        waitFor("logger.timer")
        passTheDoubleTap()
        click("logger.done")
        waitFor("cardio.keepGoing")
        val node = rule.onNodeWithTag("cardio.keepGoing").fetchSemanticsNode().config
        assertEquals("Go back to the clock, which hasn't stopped", node.getOrNull(SemanticsActions.OnClick)?.label)
        assertEquals(null, node.getOrNull(SemanticsProperties.StateDescription))
        assertEquals("Keep going", description("cardio.keepGoing"))
    }

    /** At double text it would push Start and Done off the dock; the iPhone leaves it out there too. */
    @Test
    fun theFirstTimesNoteIsLeftOutAtDoubleText() {
        at("cardioBaseline")
        waitFor("cardio.target")
        assertTrue("What to read off at the end", exists("cardio.note"))
        withText(2f) {
            launchAgain("cardioBaseline")
            waitFor("cardio.target")
            assertFalse("The note is left out", exists("cardio.note"))
        }
    }

    @Test
    fun everySetDoneShowsFinish() {
        launch()
        var skipped = 0
        while (!exists("session.finish")) {
            assertTrue("Skipped $skipped exercises and the end didn't come", skipped++ < 25)
            waitFor("session.dock")
            when {
                exists("session.mobilitySkip") -> {
                    click("session.mobilitySkip")
                }

                exists("session.options") -> {
                    val name = if (exists("session.exerciseName")) words("session.exerciseName") else ""
                    click("session.options")
                    click("session.skipExercise")
                    rule.waitUntil(timeoutMillis = 10_000) {
                        exists("session.finish") || exists("session.mobilitySkip") ||
                            (exists("session.exerciseName") && words("session.exerciseName") != name)
                    }
                }
            }
            rule.waitForIdle()
        }
        assertTrue("Finish is shown", exists("session.finish"))
    }

    private companion object {
        val RATINGS = arrayOf("logger.ratingOrange", "logger.ratingGreen", "logger.ratingRed")
        val CARDIO_RATINGS = arrayOf("cardio.ratingEasy", "cardio.ratingJustRight", "cardio.ratingMissed")
    }
}
