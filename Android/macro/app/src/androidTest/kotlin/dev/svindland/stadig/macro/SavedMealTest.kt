package dev.svindland.stadig.macro

import android.view.KeyEvent
import androidx.activity.ComponentActivity
import androidx.activity.enableEdgeToEdge
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeLeft
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroFoodRow
import dev.svindland.stadig.macro.shared.MacroLogRequest
import dev.svindland.stadig.macro.shared.MacroLoggerRequest
import dev.svindland.stadig.macro.shared.MacroLoggerScreen
import dev.svindland.stadig.macro.shared.MacroMealChange
import dev.svindland.stadig.macro.shared.MacroReceipt
import dev.svindland.stadig.macro.shared.logDay
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import kotlin.math.roundToInt

/** The app's own bridge, which knows what the logger last found, counts what's sent to change a meal, and whose next change a test can fail. */
private class FailingMeals(
    private val real: MacroAppBridge,
) : MacroAppBridge by real {
    val failsAChange = AtomicBoolean(false)
    val changes = AtomicInteger()

    /** What the logger has once all of its words have been searched for. */
    @Volatile var found: MacroLoggerScreen? = null

    override suspend fun logger(
        request: MacroLoggerRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLoggerScreen> {
        val answer = real.logger(request, nowMillis, zoneId)
        if (answer is BridgeResult.Ok && !answer.value.searching) found = answer.value
        return answer
    }

    override suspend fun changeMeal(
        change: MacroMealChange,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> {
        changes.incrementAndGet()
        if (failsAChange.getAndSet(false)) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.changeMeal(change, nowMillis, zoneId)
    }
}

/** Saved meals and the meal so far, in the logger and from the Log tab, over the real Swift core with the sample person's two meals. */
class SavedMealTest {
    private lateinit var bridge: FailingMeals

    @get:Rule(order = 0)
    val app = ModelRule { real -> FailingMeals(real).also { bridge = it } }

    @get:Rule(order = 1)
    val phone = PhoneRule()

    @get:Rule(order = 2)
    val rule = createAndroidComposeRule<ComponentActivity>()

    private val screen by lazy { StateRestorationTester(rule) }

    private fun show(vararg arguments: String) {
        app.seed("-seedSampleData", "-seedPlan", *arguments.filter { it.startsWith("-sample") }.toTypedArray())
        val parsed = LaunchArguments.parse(arguments.toList(), debug = true)
        rule.runOnUiThread { rule.activity.enableEdgeToEdge() }
        screen.setContent { MacroTheme { RootScreen(app.model, parsed, clock = { app.now }) } }
    }

    private fun openLogger() {
        show("-log", "search")
        waitFor("logger.when")
        waitUntil { rule.loggerStandsOnTheKeyboard() }
        waitUntil { bridge.found?.text == "" }
        rule.letADoubleTapPass()
    }

    /** What's likelier stands nearer the field, and with words typed that's up to sixty foods, as on iOS: the meals are further up. */
    private fun pressASavedMeal() {
        assertTrue("There's a meal", lists(""))
        press("logger.savedMeal")
    }

    /** The first saved meal's page. */
    private fun openMeal() {
        openLogger()
        pressASavedMeal()
        waitFor("savedMeal.food")
        rule.letADoubleTapPass()
    }

    private fun nodes(tag: String): List<SemanticsNode> = rule.onAllNodesWithTag(tag).fetchSemanticsNodes()

    private fun waitUntil(
        what: String = "It's as it should be",
        condition: () -> Boolean,
    ) = rule.waitUntil(what, READY_MILLIS, condition)

    private fun waitFor(tag: String) = waitUntil("$tag is there") { nodes(tag).isNotEmpty() }

    private fun waitForNo(tag: String) = waitUntil("$tag has gone") { nodes(tag).isEmpty() }

    private fun waitForWords(words: String) =
        waitUntil("\"$words\" is there") {
            rule.onAllNodes(hasText(words, substring = true)).fetchSemanticsNodes().isNotEmpty()
        }

    private fun said(tag: String): String =
        nodes(tag)
            .single()
            .let { node ->
                node.config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString()
                    ?: node.config
                        .getOrNull(SemanticsProperties.Text)
                        .orEmpty()
                        .joinToString { it.text }
            }.replace('\u202F', ' ')

    private fun foods(day: String? = null): List<MacroFoodRow> =
        runBlocking {
            val answer = app.model.logDay(MacroLogRequest(day, app.model.logVisit)) as BridgeResult.Ok
            answer.value.items.flatMap { it.meal?.foods.orEmpty() }
        }

    private fun press(tag: String) {
        rule.letADoubleTapPass()
        rule.onAllNodesWithTag(tag).onFirst().performClick()
    }

    /** Further down than the sheet is high. */
    private fun pressBelow(tag: String) {
        rule.onNodeWithTag(tag).performScrollTo()
        press(tag)
    }

    /** Two foods logged now, from the logger, which are a meal of their own. */
    private fun logTwo() {
        for ((index, words) in listOf("banana", "chicken").withIndex()) {
            rule.onNodeWithTag("logger.search").performTextInput(words)
            waitUntil { bridge.found?.text == words }
            rule.letADoubleTapPass()
            rule.onNodeWithTag("logger.search").performImeAction()
            waitUntil { foods().size == index + 1 }
        }
        waitFor("logger.meal")
    }

    /** A food that's unticked stays in the meal, and the search is there again for something else. */
    @Test
    fun aMealIsLoggedWithoutOneOfItsFoods() {
        openMeal()
        val before = foods()
        val all = nodes("savedMeal.food").size
        assertTrue("A meal of several", all > 1)
        assertTrue(said("savedMeal.log"), said("savedMeal.log").startsWith("Log $all foods · "))
        press("savedMeal.include")
        waitUntil { said("savedMeal.log").startsWith("Log ${all - 1} of $all · ") }
        press("savedMeal.log")
        waitForNo("savedMeal.food")
        waitFor("toast.undo")
        rule.onNodeWithTag("logger.search").assertIsFocused()
        assertEquals(before.size + all - 1, foods().size)
        press("toast.undo")
        waitUntil { foods() == before }
    }

    /** A tap on a food opens its amount over the meal, which has it so from then on. Nothing is logged by it, and it isn't of a time. */
    @Test
    fun aMealsFoodIsGivenAnotherAmount() {
        openMeal()
        val before = foods()
        val food = saidOf("savedMeal.food")
        assertTrue(food, food.matches(Regex(".* calories, \\d+ g (Protein|Carbs|Fat)")))
        press("savedMeal.food")
        waitFor("amount.summary")
        for (tag in listOf("entryEditor.eaten", "entryEditor.delete", "entryEditor.move")) {
            assertEquals(tag, emptyList<SemanticsNode>(), nodes(tag))
        }
        press("portion.quick")
        waitUntil { nodes("portion.quick").first().config[SemanticsProperties.Selected] }
        press("entryEditor.save")
        waitFor("savedMeal.food")
        waitUntil { saidOf("savedMeal.food") != food }
        assertEquals(before, foods())
        val now = saidOf("savedMeal.food")
        InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
        waitFor("logger.savedMeal")
        press("logger.savedMeal")
        waitFor("savedMeal.food")
        assertEquals(now, saidOf("savedMeal.food"))
    }

    /** The first with this [tag]. */
    private fun saidOf(tag: String): String =
        nodes(tag)
            .first()
            .config
            .getOrNull(SemanticsProperties.Text)
            .orEmpty()
            .joinToString { it.text }

    @Test
    fun aMealWithNothingLeftInItIsntLogged() {
        openMeal()
        val all = nodes("savedMeal.include").size
        for (index in 0 until all) {
            rule.letADoubleTapPass()
            rule.onAllNodesWithTag("savedMeal.include")[index].performScrollTo().performClick()
        }
        waitUntil { said("savedMeal.log").startsWith("Log 0 of $all") }
        rule.onNodeWithTag("savedMeal.log").assertIsNotEnabled()
    }

    /** Deleting asks first. The page is gone with the meal, and the search has it again once that's undone. */
    @Test
    fun aMealIsRenamedAndDeletedAndUndoBringsItBack() {
        openMeal()
        pressBelow("savedMeal.rename")
        waitFor("saveMeal.name")
        rule.onNodeWithTag("saveMeal.name").performTextReplacement("The usual ")
        press("saveMeal.save")
        waitForNo("saveMeal.name")
        waitForWords("The usual")
        pressBelow("savedMeal.delete")
        waitFor("deleteMeal")
        press("deleteMeal.cancel")
        waitForNo("deleteMeal")
        rule.onAllNodesWithTag("savedMeal.food").onFirst().assertExists()
        pressBelow("savedMeal.delete")
        waitFor("deleteMeal")
        press("deleteMeal.delete")
        waitForNo("savedMeal.food")
        waitFor("toast.undo")
        waitUntil { !lists("The usual") }
        assertTrue("The other one stays", lists(""))
        press("toast.undo")
        waitUntil { lists("The usual") }
    }

    /** Whether the search has a saved meal that's called [name], wherever in its list. */
    private fun lists(name: String): Boolean {
        val row = hasTestTag("logger.savedMeal") and hasContentDescription(name, substring = true) and isPlaced
        return try {
            rule.onNodeWithTag("logger.results").performScrollToNode(row)
            true
        } catch (_: AssertionError) {
            false
        }
    }

    /** Rename is at the foot of the page, and what couldn't be done is said at its top. */
    @Upright(across = 320, down = 480)
    @Test
    fun aRenameThatFailsIsSeenFromTheFoot() {
        openMeal()
        bridge.failsAChange.set(true)
        pressBelow("savedMeal.rename")
        waitFor("saveMeal.name")
        assertFalse("The page's top is out of sight", nodes("meal.summary").any { it.isWhole() })
        rule.onNodeWithTag("saveMeal.name").performTextReplacement("The usual ")
        press("saveMeal.save")
        waitForNo("saveMeal.name")
        waitFor("logger.problem")
        waitUntil { nodes("logger.problem").single().isWhole() }
        press("logger.problem.tryAgain")
        waitForWords("The usual")
        waitForNo("logger.problem")
    }

    private fun SemanticsNode.isWhole() = boundsInRoot.height.roundToInt() == size.height

    private fun SemanticsNode.says(words: String) =
        config.getOrNull(SemanticsProperties.Text).orEmpty().any { words in it.text }

    /** What's logged is a meal of its own once there are two, under a name that's asked for. */
    @Test
    fun theMealSoFarIsSaved() {
        openLogger()
        logTwo()
        val opens = "Shows the foods, to change them or save them as a meal"
        assertTrue(nodes("logger.meal").single().says(opens))
        press("logger.meal")
        waitFor("mealSheet.saveMeal")
        press("mealSheet.saveMeal")
        waitFor("saveMeal.name")
        rule.onNodeWithTag("saveMeal.name").performTextInput("Test meal")
        press("saveMeal.save")
        waitFor("mealSheet.saved")
        assertEquals("Saved as Test meal", said("mealSheet.saved"))
        InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
        waitUntil { nodes("logger.meal").any { it.says("Test meal") } }
        rule.onNodeWithTag("logger.search").assertIsFocused()
    }

    /** One that's swiped away is out of the log too, and Undo is there over the meal. */
    @Test
    fun aFoodIsTakenOutOfTheMealSoFar() {
        openLogger()
        logTwo()
        press("logger.meal")
        waitUntil { nodes("mealSheet.entry").size == 2 }
        rule.letADoubleTapPass()
        rule.onAllNodesWithTag("mealSheet.entry").onFirst().performTouchInput { swipeLeft() }
        waitUntil { nodes("mealSheet.entry").size == 1 }
        waitFor("mealSheet.alone")
        assertEquals(1, foods().size)
        press("toast.undo")
        waitUntil { nodes("mealSheet.entry").size == 2 }
        rule.onAllNodesWithTag("mealSheet.entry").onFirst().assertIsDisplayed()
        assertEquals(2, foods().size)
    }

    /**
     * From a card's menu on the Log tab, where a blank name takes the one it's asked with. Until the frame it goes in the dialog can hear
     * another tap, which saves nothing.
     */
    @Test
    fun aCardsMealIsSaved() {
        show("-tab", "log", "-daysAgo", "1", "-sampleNoMeals")
        waitFor("log.entry")
        rule.onNodeWithTag("log.list").performScrollToNode(hasTestTag("log.mealMenu"))
        press("log.mealMenu")
        waitFor("log.saveMeal")
        press("log.saveMeal")
        waitFor("saveMeal.name")
        val save = checkNotNull(nodes("saveMeal.save").single().config[SemanticsActions.OnClick].action)
        rule.letADoubleTapPass()
        rule.runOnUiThread { repeat(2) { val _ = save() } }
        waitForWords("Saved ")
        waitForNo("saveMeal.save")
        assertEquals(1, bridge.changes.get())
        press("log.mealMenu")
        waitFor("log.selectMeal")
        assertEquals("It's one of the saved meals now", emptyList<SemanticsNode>(), nodes("log.saveMeal"))
    }

    @Test
    fun aMealsPageIsThereAfterTheActivityIsMadeAgain() {
        openMeal()
        press("savedMeal.include")
        val left = "of ${nodes("savedMeal.food").size}"
        waitUntil { left in said("savedMeal.log") }
        screen.emulateSavedInstanceStateRestore()
        waitFor("savedMeal.food")
        waitUntil { left in said("savedMeal.log") }
    }

    /** The tap was on a sheet that has gone with its activity, and the words it was found by are in another's field by now. */
    @Test
    fun aMealThatsInOnceTheActivityIsMadeAgainTakesItsWordsWithIt() {
        openLogger()
        rule.onNodeWithTag("logger.search").performTextInput("oat")
        waitUntil { bridge.found?.text == "oat" }
        assertEquals(
            "One has oats in it",
            1,
            checkNotNull(bridge.found)
                .groups
                .last()
                .rows.size,
        )
        pressASavedMeal()
        waitFor("savedMeal.food")
        val before = foods().size
        bridge.failsAChange.set(true)
        press("savedMeal.log")
        waitFor("logger.problem")
        screen.emulateSavedInstanceStateRestore()
        waitFor("logger.problem")
        press("logger.problem.tryAgain")
        waitForNo("savedMeal.food")
        assertTrue("It's in", foods().size > before)
        waitUntil { nodes("logger.search").single().typed() == "" }
    }

    private fun SemanticsNode.typed() = config.getOrNull(SemanticsProperties.EditableText)?.text

    @TwiceTheText
    @Test
    fun nothingIsCutAtTwiceTheText() {
        openMeal()
        rule.assertNothingIsCut(atLeast = 10, sheet = "logger")
        pressBelow("savedMeal.rename")
        waitFor("saveMeal.name")
        rule.assertNothingIsCut(atLeast = 3, sheet = "saveMeal")
    }
}
