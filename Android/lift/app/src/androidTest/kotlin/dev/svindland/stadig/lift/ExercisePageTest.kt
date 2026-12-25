package dev.svindland.stadig.lift

import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.navigation3.runtime.NavKey
import androidx.test.espresso.Espresso
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.lift.exercise.ExerciseKey
import dev.svindland.stadig.lift.exercise.GuideDrawings
import dev.svindland.stadig.lift.shared.AppStatus
import dev.svindland.stadig.lift.shared.ExerciseScreen
import dev.svindland.stadig.lift.shared.InjuredPartView
import dev.svindland.stadig.lift.shared.InjuryDraftView
import dev.svindland.stadig.lift.shared.LifeModeRequest
import dev.svindland.stadig.lift.shared.LiftAppBridge
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.PlanAnswer
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.time.Instant
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicLong

/**
 * An exercise's page on a device, over the real Swift and the sample lifter at noon on Wednesday 16 December 2026 in Oslo: what it
 * shows of a lift, a drill and one never done, what its buttons change, and the pages a substitute opens. The words and the numbers are
 * Swift's and ExerciseText's, which have tests of their own.
 */
class ExercisePageTest {
    @get:Rule
    val rule = createComposeRule()

    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    /** Each call is a second after the last, so a newer write is newer. */
    private val clock = AtomicLong(Instant.parse("2026-12-16T11:00:00Z").toEpochMilli())
    private val bridge = Answers(RealLiftAppBridge("", inMemory = true))
    private val model =
        LiftAppModel(
            bridge,
            { clock.addAndGet(1_000) },
            MutableStateFlow("Europe/Oslo"),
            {},
            scope,
            RestAlarm.None,
            { true },
        )
    private val host = ExerciseHost(model)
    private var browser: Browser? = null

    /** The real bridge, which keeps the answers it's given and can't read an exercise while it's told so. */
    private class Answers(
        private val real: LiftAppBridge,
    ) : LiftAppBridge by real {
        val given = CopyOnWriteArrayList<PlanAnswer>()

        @Volatile
        var failing = false

        /** What a page is made into: the sample lifter has no best set with drops. */
        @Volatile
        var made: (ExerciseScreen) -> ExerciseScreen = { it }

        override suspend fun exercise(
            exerciseId: String,
            nowMillis: Long,
            zoneId: String,
        ): BridgeResult<ExerciseScreen> {
            if (failing) return BridgeResult.Failed(BridgeProblem.Storage)
            val answer = real.exercise(exerciseId, nowMillis, zoneId)
            return if (answer is BridgeResult.Ok) BridgeResult.Ok(made(answer.value)) else answer
        }

        override suspend fun planAnswer(
            answer: PlanAnswer,
            nowMillis: Long,
            zoneId: String,
        ): BridgeResult<AppStatus> {
            given += answer
            return real.planAnswer(answer, nowMillis, zoneId)
        }
    }

    @After
    fun letGo() {
        browser?.let(instrumentation::removeMonitor)
        model.close()
        scope.cancel()
    }

    private fun seed(vararg more: String) {
        val arguments = LaunchArguments.parse(listOf("-seedSampleData", *more), debug = true)
        runBlocking { model.debugSession(checkNotNull(arguments.debugSession)) }
    }

    /** The page of [id] over a day of the plan, as [host] has it. */
    private fun open(
        id: String,
        width: Dp? = null,
        fontScale: Float? = null,
    ) {
        seed()
        rule.setContent { host.Pages(TodayKey, ExerciseKey(id), width = width, fontScale = fontScale) }
        waitFor("library.name")
    }

    /** What Swift has of [id] now. */
    private fun screen(id: String): ExerciseScreen =
        (runBlocking { model.exercise(id) } as BridgeResult.Ok<ExerciseScreen>).value

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    // The first call loads the Swift libraries: a slow emulator takes a while.
    private fun waitFor(
        tag: String,
        there: Boolean = true,
    ) = rule.waitUntil("$tag ${if (there) "shows" else "goes"}", 30_000) { exists(tag) == there }

    private fun words(
        tag: String,
        index: Int = 0,
    ): String = rule.rowWords(tag, index).words.joinToString(" ")

    /** Until the page of [name] is the only one: while one slides away there are two. */
    private fun waitForPage(name: String) =
        rule.waitUntil("$name's page shows", 15_000) {
            rule.onAllNodesWithTag("library.name").fetchSemanticsNodes().size == 1 && words("library.name") == name
        }

    private fun tap(tag: String) {
        rule.letADoubleTapPass()
        val node = rule.onAllNodesWithTag(tag)[0]
        if (isScrolled(node.fetchSemanticsNode())) node.performScrollTo()
        node.performClick()
    }

    private fun onTop(): NavKey = rule.runOnIdle { host.stack.last() }

    @Test
    fun aDrillShowsItsStepsAndTheCredit() {
        open("wall-slides")
        val drill = screen("wall-slides")
        assertEquals(2, drill.steps.size)
        drill.steps.forEachIndexed { index, step ->
            assertEquals("Step ${index + 1} of 2. ${step.text}", words("library.step", index))
            // The drawing says nothing more to a reader, and the number and the sentence are drawn beside it.
            assertEquals("${index + 1} ${step.text}", rule.drawn("library.step", index))
        }
        val credit = words("settings.drawingCredit")
        for (name in listOf("Workout Guide", "Bryl Lim", "Everkinetic", "CC BY-SA 4.0", "Stadig's changes to them")) {
            assertTrue("$name is in: $credit", credit.contains(name))
        }
        assertFalse("A stretch has no estimate", exists("library.estimate"))
        assertFalse("It isn't told how to do it twice", exists("library.cue"))
    }

    /** A drawing that can't be read is left out: the sentence beside it says the same. */
    @Test
    fun aDrawingThatCantBeReadIsLeftOut() {
        assertNull(runBlocking { GuideDrawings.path("broken", instrumentation.context.assets) })
        assertNull(runBlocking { GuideDrawings.path("missing", instrumentation.context.assets) })
    }

    /** What the licence asks for is behind the links, so each is one to a finger and to a reader. */
    @Test
    fun theCreditsLinksOpen() {
        val browser = Browser().also(instrumentation::addMonitor)
        this.browser = browser
        open("cat-cow")
        rule.onNodeWithTag("settings.drawingCredit").performScrollTo()
        val text = creditText()
        val links = text.getLinkAnnotations(0, text.length)
        assertEquals(LINKS, links.map { (it.item as LinkAnnotation.Url).url })
        assertEquals(
            listOf("Workout Guide", "Bryl Lim", "Everkinetic", "CC BY-SA 4.0", "Stadig's changes to them"),
            links.map { text.substring(it.start, it.end) },
        )
        rule.runOnUiThread {
            for (link in links) follow(link.item as LinkAnnotation.Url)
        }
        // Tapped at once, only the first opens: the others could be the second half of a double tap.
        rule.waitForIdle()
        assertEquals(LINKS.take(1), browser.asked.map { it.dataString })
        // A phone with no browser is told where it is.
        Thread.sleep(700)
        browser.refusal = SecurityException("Not exported")
        rule.runOnUiThread { follow(links[3].item as LinkAnnotation.Url) }
        waitFor("sources.noApp")
        assertTrue(words("sources.noApp").contains(LINKS[3]))
    }

    private fun follow(link: LinkAnnotation.Url) {
        checkNotNull(link.linkInteractionListener).onClick(link)
    }

    private fun creditText(): AnnotatedString {
        val laidOut = mutableListOf<TextLayoutResult>()
        val credit = rule.onNodeWithTag("settings.drawingCredit").fetchSemanticsNode().config
        assertTrue(checkNotNull(credit[SemanticsActions.GetTextLayoutResult].action)(laidOut))
        return laidOut.single().layoutInput.text
    }

    /** The five drills that have them, as Swift names them, out of the app's own files. */
    @Test
    fun everyStepsDrawingIsInTheApp() {
        seed()
        val assets = instrumentation.targetContext.assets
        val steps =
            listOf("wall-slides", "cat-cow", "couch-stretch", "hip-90-90-switches", "worlds-greatest-stretch")
                .flatMap { screen(it).steps }
                .map { it.drawing }
        assertEquals(12, steps.size)
        val packed = assets.list("guides").orEmpty().map { it.removeSuffix(".svg") }
        assertEquals("None is packed that no step shows", steps.toSet(), packed.toSet())
        for (name in steps) {
            val size = checkNotNull(GuideDrawings.size(name, assets)) { name }
            val drawn = checkNotNull(runBlocking { GuideDrawings.path(name, assets) }) { name }.getBounds()
            assertTrue(
                "$name's $drawn fills little of $size",
                drawn.width > size.width / 2 && drawn.height > size.height / 2,
            )
            assertTrue(
                "$name's $drawn is outside $size",
                drawn.left >= -1 && drawn.top >= -1 && drawn.right <= size.width + 1 && drawn.bottom <= size.height + 1,
            )
        }
        assertEquals("A name with no file is no drawing", null, GuideDrawings.size("wall-slides-9", assets))
    }

    @Test
    fun aLiftShowsItsEstimateAndBestSets() {
        open(SQUAT)
        val lift = screen(SQUAT)
        val estimate = checkNotNull(lift.estimate)
        assertEquals(lift.name, words("library.name"))
        assertEquals(checkNotNull(lift.cue), words("library.cue"))
        assertTrue(
            rule
                .onNodeWithTag("library.name")
                .fetchSemanticsNode()
                .config
                .contains(SemanticsProperties.Heading),
        )
        assertEquals("Muscles worked. ${lift.muscles.joinToString(", ") { it.label }}", words("library.muscles"))
        assertTrue(
            "The number is said whole: ${words("library.amount")}",
            words("library.amount").startsWith("Estimated one-rep max "),
        )
        assertEquals("%.0f kg".format(estimate.amount), rule.drawn("library.amount"))
        assertEquals("${lift.name} estimated one-rep max over time. ${estimate.sentence}", words("library.line"))
        val score = checkNotNull(estimate.score)
        assertEquals(
            "Score ${score.score} · ${score.level} ${score.points} to ${score.nextLevel}",
            words("library.score"),
        )
        assertEquals("BEGINNER NOVICE INTERMED. ADVANCED ELITE", rule.drawn("library.levels"))
        assertEquals("The names under the ruler are for the eye", "", words("library.levels"))
        assertTrue(exists("library.sources"))
        val best = checkNotNull(lift.best)
        assertEquals(best.sets.size, rule.onAllNodesWithTag("library.bestSet").fetchSemanticsNodes().size)
        assertTrue(words("library.bestSet").contains("kg"))
        assertFalse(
            "A lift has no steps drawn, so nobody to thank",
            exists("library.steps") || exists("settings.drawingCredit"),
        )
        assertFalse(exists("library.notDone"))
    }

    @Test
    fun aNewLiftSaysNotDoneYet() {
        open(NEVER_DONE)
        assertFalse(screen(NEVER_DONE).done)
        assertEquals(
            "Not done yet. Once it's in a session, its sets and estimated one-rep max show here.",
            rule.drawn("library.notDone"),
        )
        assertFalse(exists("library.estimate") || exists("library.bestSets"))
        assertTrue("What it is is known all the same", exists("library.facts"))
    }

    /** The one becomes the other where it stands, so the second tap of a double one would take back the first. */
    @Test
    fun setAsideThenAllowBack() {
        open(SQUAT)
        rule.doubleTapInPlace("library.setAside", within = "host") { exists("library.allowBack") }
        assertEquals(listOf("setAside"), bridge.given.map { it.action })
        assertTrue(checkNotNull(screen(SQUAT).standing).aside)
        assertTrue(
            "It says so, first of all",
            rule.drawn("library.standing").contains("Set aside: new blocks never use it"),
        )
        val standing =
            rule
                .onNodeWithTag("library.standing")
                .fetchSemanticsNode()
                .positionInRoot.y
        assertTrue(
            "Over the numbers",
            standing <
                rule
                    .onNodeWithTag("library.estimate")
                    .fetchSemanticsNode()
                    .positionInRoot.y,
        )
        tap("library.allowBack")
        waitFor("library.setAside")
        assertEquals(listOf("setAside", "allowBack"), bridge.given.map { it.action })
        assertFalse(screen(SQUAT).standing?.aside == true)
    }

    /** A knee that hurts, saved as its sheet saves it. */
    private fun hurtAKnee() =
        runBlocking {
            suspend fun send(request: LifeModeRequest) = (model.lifeMode(request) as BridgeResult.Ok).value
            val new =
                LifeModeRequest("show", null, "injury", draft = null, moved = null, change = null, query = null)
            val knee =
                InjuryDraftView(
                    listOf(InjuredPartView("knee", "left")),
                    severity = "severe",
                    note = "",
                    changes = emptyList(),
                )
            val saved = send(new.copy(action = "save", draft = send(new).draft.copy(injury = knee)))
            assertNotNull(saved.done)
        }

    /** With an injury the card is first already, and only gets a line more: Set aside turns into Allow back under the finger all the same. */
    @Test
    fun setAsideTwiceWithAnInjuryIsOnce() {
        seed()
        hurtAKnee()
        rule.setContent { host.Pages(TodayKey, ExerciseKey(SQUAT)) }
        waitFor("library.injury")
        rule.doubleTapInPlace("library.setAside", within = "host") { exists("library.allowBack") }
        assertEquals(listOf("setAside"), bridge.given.map { it.action })
        assertTrue(exists("library.allowBack"))
    }

    /** Set aside, the card gets a line over the injury's, whose button moves down under a finger that meant something else. */
    @Test
    fun anInjurysButtonThatHasJustMovedTakesNoTap() {
        seed()
        hurtAKnee()
        rule.setContent { host.Pages(TodayKey, ExerciseKey(SQUAT)) }
        waitFor("library.injuryOverride")
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("library.setAside").performSemanticsAction(SemanticsActions.OnClick)
        rule.waitUntil("it's set aside", 15_000) {
            rule.mainClock.advanceTimeByFrame()
            exists("library.allowBack")
        }
        rule.onNodeWithTag("library.injuryOverride").performClick()
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertEquals("Nothing is allowed", listOf("setAside"), given())
        tap("library.injuryOverride")
        rule.waitUntil("a tap a moment later allows it", 15_000) { given() == listOf("setAside", "allow") }
    }

    /**
     * A page that's closed fades out over the one that comes back, and a tap by then is meant for that one: the session's menu is where
     * Set aside is.
     */
    @Test
    fun aPageOnItsWayOutChangesNothing() {
        seed("-startSession")
        hurtAKnee()
        rule.setContent { host.Pages(TodayKey, SessionKey, ExerciseKey(SQUAT)) }
        waitFor("library.injuryOverride")
        rule.letADoubleTapPass()
        val places = listOf("library.setAside", "library.injuryOverride").map(::middle)
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("library.close").performClick()
        rule.mainClock.advanceTimeBy(FADING)
        assertEquals(listOf(TodayKey, SessionKey), host.stack.toList())
        assertTrue("The page is still fading", exists("library.setAside") && exists("library.injuryOverride"))
        for (place in places) {
            rule.onNodeWithTag("host").performTouchInput { click(place) }
            rule.mainClock.advanceTimeByFrame()
        }
        rule.mainClock.autoAdvance = true
        rule.waitUntil("the page goes", 15_000) { !exists("library.detail") }
        // Both would have been sent by now, one after the other.
        runBlocking { model.exercise(SQUAT) }
        rule.waitForIdle()
        assertEquals(emptyList<String>(), given())
    }

    /** Nor does a link in its credit put the browser over the session. */
    @Test
    fun aPageOnItsWayOutOpensNoBrowser() {
        val browser = Browser().also(instrumentation::addMonitor)
        this.browser = browser
        seed("-startSession")
        rule.setContent { host.Pages(TodayKey, SessionKey, ExerciseKey("cat-cow")) }
        waitFor("settings.drawingCredit")
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("library.close").performClick()
        rule.mainClock.advanceTimeBy(FADING)
        val link = creditText().let { it.getLinkAnnotations(0, it.length).first().item as LinkAnnotation.Url }
        rule.runOnUiThread { follow(link) }
        rule.mainClock.autoAdvance = true
        rule.waitUntil("the page goes", 15_000) { !exists("library.detail") }
        assertEquals(emptyList<String>(), browser.asked.map { it.dataString })
    }

    /** Where the middle of [tag] is in the host, which fills the window. */
    private fun middle(tag: String): Offset {
        val corner =
            rule
                .onNodeWithTag("host")
                .fetchSemanticsNode()
                .boundsInWindow.topLeft
        return rule
            .onNodeWithTag(tag)
            .fetchSemanticsNode()
            .boundsInWindow.center - corner
    }

    /** What the page has asked Swift to change, in order. */
    private fun given() = bridge.given.map { it.action }

    /** Set aside, the card on where it stands goes to the top, and what was under it comes under a finger that meant something else. */
    @Test
    fun whatHasJustMovedTakesNoTap() {
        open(SQUAT)
        rule.onNodeWithTag("library.facts").performScrollTo()
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("library.setAside").performSemanticsAction(SemanticsActions.OnClick)
        rule.waitUntil("it's set aside", 15_000) {
            rule.mainClock.advanceTimeByFrame()
            exists("library.allowBack")
        }
        rule.onAllNodesWithTag("library.substitute")[0].assertIsDisplayed().performClick()
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertEquals("Nothing opened", listOf(TodayKey, ExerciseKey(SQUAT)), host.stack.toList())
        rule.letADoubleTapPass()
        rule.onAllNodesWithTag("library.substitute")[0].performClick()
        rule.waitUntil("a tap a moment later opens it", 15_000) { host.stack.size == 3 }
    }

    @Test
    fun anInjuryCanBeOverruled() {
        seed()
        hurtAKnee()
        assertEquals(listOf(true), screen(SQUAT).standing?.injuries?.map { it.out })
        rule.setContent { host.Pages(TodayKey, ExerciseKey(SQUAT)) }
        waitFor("library.injuryOverride")
        assertEquals("Ruled out for now by your injury (Left knee, severe).", rule.drawn("library.injury"))
        assertEquals("Allow It Anyway", words("library.injuryOverride"))
        val allowed = "Allowed despite your injury (Left knee, severe)."
        // "Rule It Out" comes under the finger, and the second tap mustn't.
        rule.doubleTapInPlace("library.injuryOverride", within = "host") { rule.drawn("library.injury") == allowed }
        assertEquals(allowed, rule.drawn("library.injury"))
        assertEquals("Rule It Out", words("library.injuryOverride"))
        assertEquals(listOf("allow"), bridge.given.map { it.action })
        tap("library.injuryOverride")
        rule.waitUntil(15_000) { words("library.injuryOverride") == "Allow It Anyway" }
        assertEquals(listOf("allow", "ruleOut"), bridge.given.map { it.action })
    }

    @Test
    fun aSubstituteOpensAndBackReturns() {
        open(SQUAT)
        val first = screen(SQUAT).substitutes.first()
        assertEquals("${first.name}. ${first.kindLine}", words("library.substitute"))
        rule.onAllNodesWithTag("library.substitute")[0].assertHeightIsAtLeast(48.dp)
        assertFalse("Pushed from a day, it goes back", exists("library.close"))
        rule.letADoubleTapPass()
        rule.onNodeWithTag("library.substitutes").performScrollTo()
        val scrolled =
            rule
                .onNodeWithTag("library.substitutes")
                .fetchSemanticsNode()
                .positionInRoot.y
        // Twice: one opens, and the second tap lands on neither page.
        rule.doubleTapInPlace("library.substitute", within = "host", index = 0) { host.stack.size == 3 }
        waitForPage(first.name)
        assertEquals(listOf(TodayKey, ExerciseKey(SQUAT), ExerciseKey(first.exerciseID)), host.stack.toList())
        tap("library.back")
        waitForPage(screen(SQUAT).name)
        assertEquals(ExerciseKey(SQUAT), onTop())
        assertEquals(
            "Where it was left",
            scrolled,
            rule
                .onNodeWithTag("library.substitutes")
                .fetchSemanticsNode()
                .positionInRoot.y,
            1f,
        )
        // Back, as the phone does it.
        rule.letADoubleTapPass()
        Espresso.pressBack()
        waitFor("under")
        assertEquals(TodayKey, onTop())
    }

    /** Two that stand in for each other can be opened from one another for ever: Back leaves the one that's shown, not the first like it. */
    @Test
    fun theSameExerciseTwiceGoesBackOnce() {
        seed()
        val other =
            screen(SQUAT).substitutes.first { alike ->
                screen(alike.exerciseID).substitutes.map { it.exerciseID }.contains(SQUAT)
            }
        val pages = listOf(TodayKey, ExerciseKey(SQUAT), ExerciseKey(other.exerciseID), ExerciseKey(SQUAT))
        rule.setContent { host.Pages(*pages.toTypedArray()) }
        waitFor("library.back")
        // A double tap goes back once: the next page's Back is in the same place.
        rule.doubleTapInPlace("library.back", within = "host") { host.stack.size == 3 }
        waitForPage(other.name)
        assertEquals(pages.dropLast(1), host.stack.toList())
        // The first page of it is still whole under that: one of its own, whatever went with the last.
        tap("library.back")
        waitForPage(screen(SQUAT).name)
        assertEquals(pages.dropLast(2), host.stack.toList())
        tap("library.setAside")
        waitFor("library.allowBack")
        assertEquals(listOf("setAside"), given())
    }

    @Test
    fun aPageThatCantBeReadSaysSo() {
        seed()
        bridge.failing = true
        rule.setContent { host.Pages(TodayKey, ExerciseKey(SQUAT)) }
        waitFor("library.problem")
        assertEquals("Couldn't load this exercise.", words("library.problem"))
        assertTrue("There's a way out", exists("library.back"))
        assertFalse(exists("library.setAside") || exists("library.name"))
        bridge.failing = false
        tap("library.retry")
        waitFor("library.name")
        assertFalse(exists("library.problem"))
    }

    @Test
    fun thePageComesBackAfterARecreate() {
        seed()
        val restored = StateRestorationTester(rule)
        restored.setContent { host.Pages(TodayKey, ExerciseKey(SQUAT)) }
        waitFor("library.substitute")
        val first = screen(SQUAT).substitutes.first()
        rule.onNodeWithTag("library.substitutes").performScrollTo()
        rule.letADoubleTapPass()
        rule.onAllNodesWithTag("library.substitute")[0].performClick()
        waitForPage(first.name)
        restored.emulateSavedInstanceStateRestore()
        waitForPage(first.name)
        assertEquals(listOf(TodayKey, ExerciseKey(SQUAT), ExerciseKey(first.exerciseID)), host.stack.toList())
    }

    @Test
    fun atTwiceTheFontALiftIsNotCut() = nothingIsCut(SQUAT, width = null)

    @Test
    fun atTwiceTheFontADrillIsNotCut() = nothingIsCut("worlds-greatest-stretch", width = null)

    @Test
    fun atTwiceTheFontALiftIsNotCutOnANarrowPhone() = nothingIsCut(SQUAT, width = 320.dp)

    @Test
    fun atTwiceTheFontADrillIsNotCutOnANarrowPhone() = nothingIsCut("worlds-greatest-stretch", width = 320.dp)

    /** A date goes under its set wherever there's no room beside it, and keeps clear of the line below at any size of text. */
    @Test
    fun aBestSetsDateKeepsClearOfTheLineUnderIt() {
        bridge.made = ::withDrops
        seed()
        val font = mutableStateOf(1f)
        rule.setContent { host.Pages(TodayKey, ExerciseKey(SQUAT), width = 320.dp, fontScale = font.value) }
        waitFor("library.bestSets")
        var under = 0
        for (scale in listOf(1f, 1.3f, 1.4f, 2f)) {
            font.value = scale
            rule.waitForIdle()
            val rows = rule.onAllNodesWithTag("library.bestSet", useUnmergedTree = true)
            for (index in rows.fetchSemanticsNodes().indices) {
                val row = rows[index].performScrollTo().fetchSemanticsNode()
                val (value, date) = row.children.map(::unclipped)
                if (date.top >= value.bottom) under++
                val clear = unclipped(row).bottom - maxOf(value.bottom, date.bottom)
                assertTrue("At $scale, set $index is $clear dp from the line", clear >= 5f)
            }
        }
        assertTrue("Some dates are under their sets", under > 0)
    }

    /** The page with drop sets for the lift's best. */
    private fun withDrops(screen: ExerciseScreen): ExerciseScreen {
        val best = screen.best ?: return screen
        val sets = best.sets.mapIndexed { index, set -> set.copy(line = DROP_SETS[index % DROP_SETS.size]) }
        return screen.copy(best = best.copy(sets = sets))
    }

    /** Under an injury, so that where it stands is there too, with its button. */
    private fun nothingIsCut(
        id: String,
        width: Dp?,
    ) {
        bridge.made = ::withDrops
        seed()
        hurtAKnee()
        rule.setContent { host.Pages(TodayKey, ExerciseKey(id), width = width, fontScale = 2f) }
        waitFor("library.name")
        rule.waitForIdle()
        for (tag in CARDS) {
            if (!exists(tag)) continue
            // The chips scroll sideways, so bringing one into view doesn't move the page.
            if (tag == "library.substitutes") rule.onNodeWithTag(tag).performScrollTo()
            rule.assertTextsUncut(tag)
        }
        // Only a lift can be set aside.
        assertEquals(screen(id).action != null, exists("library.setAside"))
        if (exists("library.setAside")) rule.assertUncut("library.setAside")
        val lift = id == SQUAT
        if (lift) assertTrue("Two best sets have drops", rule.drawn("library.bestSets").count { it == '→' } >= 4)
        assertEquals(lift, exists("library.estimate"))
        assertEquals(!lift, exists("library.steps"))
    }

    private companion object {
        const val SQUAT = "barbell-back-squat"
        const val NEVER_DONE = "db-squeeze-press"

        /** Into the 700 ms a page takes to fade, and past the time a double tap has. */
        const val FADING = 400L

        val CARDS =
            listOf(
                "library.name",
                "library.muscles",
                "library.steps",
                "settings.drawingCredit",
                "library.standing",
                "library.estimate",
                "library.notDone",
                "library.bestSets",
                "library.substitutes",
                "library.facts",
            )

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
