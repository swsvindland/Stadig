package dev.svindland.stadig.macro

import android.os.SystemClock
import android.view.KeyEvent
import androidx.activity.ComponentActivity
import androidx.activity.enableEdgeToEdge
import androidx.compose.ui.platform.ViewRootForTest
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextInput
import androidx.core.view.WindowInsetsCompat
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroFoodRow
import dev.svindland.stadig.macro.shared.MacroFoodsRequest
import dev.svindland.stadig.macro.shared.MacroLogDay
import dev.svindland.stadig.macro.shared.MacroLogRequest
import dev.svindland.stadig.macro.shared.MacroMealCard
import dev.svindland.stadig.macro.shared.MacroReceipt
import dev.svindland.stadig.macro.shared.logDay
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

/** The app's own bridge, whose deletes a test can hold. */
private class HeldDeletes(
    private val real: MacroAppBridge,
) : MacroAppBridge by real {
    @Volatile var hold: CompletableDeferred<Unit>? = null

    override suspend fun deleteFoods(
        request: MacroFoodsRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> {
        hold?.await()
        return real.deleteFoods(request, nowMillis, zoneId)
    }
}

/**
 * Where a screen reader's focus is on the Log and in the logger once what it was on has gone, over the real Swift core with the sample person:
 * Android gives it to the first thing there is.
 */
class ReadersLogTest {
    private lateinit var bridge: HeldDeletes

    @get:Rule(order = 0)
    val app = ModelRule { real -> HeldDeletes(real).also { bridge = it } }

    @get:Rule(order = 1)
    val phone = PhoneRule()

    @get:Rule(order = 2)
    val reader = ReaderRule()

    @get:Rule(order = 3)
    val rule = createAndroidComposeRule<ComponentActivity>()

    /** The app on the Tuesday of its log, or with other [arguments]. */
    private fun open(
        vararg arguments: String = arrayOf("-tab", "log", "-daysAgo", "1"),
        waitFor: String = "log.entry",
    ) {
        app.seed("-seedSampleData", "-seedPlan")
        val parsed = LaunchArguments.parse(arguments.toList(), debug = true)
        rule.runOnUiThread { rule.activity.enableEdgeToEdge() }
        rule.setContent {
            reader.Listens()
            MacroTheme { RootScreen(app.model, parsed, clock = { app.now }) }
        }
        waitFor(waitFor)
        reader.turn(true)
        rule.letADoubleTapPass()
    }

    private fun nodes(tag: String): List<SemanticsNode> = rule.onAllNodesWithTag(tag).fetchSemanticsNodes()

    private fun waitUntil(
        what: String,
        condition: () -> Boolean,
    ) = rule.waitUntil(what, READY_MILLIS, condition)

    private fun waitFor(tag: String) = waitUntil("$tag is there") { nodes(tag).isNotEmpty() }

    private fun waitForNo(tag: String) = waitUntil("$tag has gone") { nodes(tag).isEmpty() }

    private fun foods(day: String = TUESDAY): List<MacroFoodRow> = day(day).items.flatMap { it.meal?.foods.orEmpty() }

    private fun day(day: String): MacroLogDay =
        runBlocking { (app.model.logDay(MacroLogRequest(day, app.model.logVisit)) as BridgeResult.Ok).value }

    private fun MacroFoodRow.isIt() = hasTestTag("log.entry") and hasText("$fullName, $caption", substring = true)

    private fun row(food: MacroFoodRow): SemanticsNodeInteraction = rule.onAllNodes(food.isIt()).onFirst()

    private fun scrollTo(what: SemanticsMatcher): SemanticsNodeInteraction {
        rule.onNodeWithTag("log.list").performScrollToNode(what)
        rule.waitForIdle()
        return rule.onAllNodes(what).onFirst()
    }

    private fun waitForTheReaderOn(food: MacroFoodRow) =
        waitUntil("It's on ${food.fullName}, ${food.caption}") { isTheReaderOnTheFirst(food.isIt()) }

    private fun waitForTheReaderOn(tag: String) = waitUntil("It's on $tag") { isTheReaderOnTheFirst(hasTestTag(tag)) }

    /** Of one look at the page: a message that comes or goes moves the list, and between two looks a row can have left it for a while. */
    private fun isTheReaderOnTheFirst(what: SemanticsMatcher): Boolean =
        rule
            .onAllNodes(what)
            .fetchSemanticsNodes()
            .firstOrNull()
            ?.let(reader::isOn) == true

    private fun SemanticsNodeInteraction.actions(): List<CustomAccessibilityAction> =
        fetchSemanticsNode().config[SemanticsActions.CustomActions]

    /** Goes to it and does [label], as from TalkBack's menu of a row's actions. */
    private fun SemanticsNodeInteraction.act(label: String) {
        reader.goTo(this)
        val action = actions().single { it.label == label }
        rule.runOnUiThread { assertTrue(action.action()) }
    }

    /** Goes to it and presses it, as a double tap does with the reader on. */
    private fun SemanticsNodeInteraction.press() {
        rule.letADoubleTapPass()
        reader.goTo(this)
        performSemanticsAction(SemanticsActions.OnClick)
    }

    private fun press(tag: String) {
        waitFor(tag)
        rule.onAllNodesWithTag(tag).onFirst().press()
    }

    /** The buttons beside the title reach higher than it, and would be read between the day over the title and the title. */
    @Test
    fun theTitleIsReadBeforeTheButtonsBesideIt() {
        open()
        val words = reader.wordsFrom(rule.onNodeWithTag("log.date"), 4)
        assertEquals(listOf("Tue, Dec 15", "Log", "Today", "Choose a day"), words)
    }

    // MARK: A food deleted

    /** Undo is a long way off then, after the whole of the page, and is an action of the rows by what it takes back. */
    @Test
    fun afterADeleteItsOnTheNextFoodWhichHasTheUndo() {
        open()
        val (first, second) = foods()
        val row = scrollTo(first.isIt())
        assertEquals(listOf("Select", "Delete", "Again"), row.actions().map { it.label })
        row.act("Delete")
        waitForTheReaderOn(second)
        waitFor("toast.undo")
        waitUntil("It's gone") { foods().none { it.id == first.id } }
        waitForTheReaderOn(second)
        assertEquals("Undo deleting ${first.fullName}", row(second).actions().last().label)
        // Later than Compose holds a change back from the phone, as a person is.
        rule.mainClock.advanceTimeBy(1_000)
        row(second).act("Undo deleting ${first.fullName}")
        waitUntil("It's back") { foods().any { it.id == first.id } }
        waitForNo("toast.undo")
        rule.waitForIdle()
        waitForTheReaderOn(second)
        assertEquals(3, row(second).actions().size)
    }

    @Test
    fun afterTheLastOneItsOnTheOneBefore() {
        open()
        val foods = foods()
        scrollTo(foods.last().isIt()).act("Delete")
        waitForTheReaderOn(foods[foods.lastIndex - 1])
        waitFor("toast.undo")
        waitForTheReaderOn(foods[foods.lastIndex - 1])
    }

    /** What was logged is no row's own to take back: "Undo" on one of them would be of that food. */
    @Test
    fun noRowTakesBackWhatWasLogged() {
        open()
        val food = foods().first()
        scrollTo(food.isIt()).act("Again")
        waitFor("toast.undo")
        assertEquals(listOf("Select", "Delete", "Again"), row(food).actions().map { it.label })
    }

    @Test
    fun undoAndDismissTakeItBackToTheFood() {
        open()
        val (first, second, third) = foods()
        for ((button, food, next) in listOf(
            Triple("toast.dismiss", first, second),
            Triple("toast.undo", second, third),
        )) {
            scrollTo(food.isIt()).act("Delete")
            press(button)
            waitForNo(button)
            waitForTheReaderOn(next)
        }
    }

    /** What was logged again is a row of another day's, and the message is about none here. */
    @Test
    fun afterWhatWasLoggedAgainItsBackOnTheFood() {
        open()
        val food = foods().first()
        for (button in listOf("toast.dismiss", "toast.undo")) {
            reader.goTo(scrollTo(food.isIt()))
            row(food).act("Again")
            waitFor(button)
            rule.waitForIdle()
            scrollTo(hasText("Complete days teach", substring = true))
            waitUntil("It's far up") { rule.onAllNodes(food.isIt()).fetchSemanticsNodes().isEmpty() }
            press(button)
            waitForNo(button)
            waitForTheReaderOn(food)
        }
    }

    /** The message comes after all of the page. By there the food is far up, and no longer drawn. */
    @Test
    fun fromThePagesEndItsBackOnTheFood() {
        open()
        val (first, second) = foods()
        scrollTo(first.isIt()).act("Delete")
        waitFor("toast.dismiss")
        scrollTo(hasText("Complete days teach", substring = true))
        waitUntil("It's far up") { rule.onAllNodes(second.isIt()).fetchSemanticsNodes().isEmpty() }
        press("toast.dismiss")
        waitForNo("toast.dismiss")
        waitForTheReaderOn(second)
    }

    /** A keyboard, or a hand that helps, can press the button while the person is reading something else. */
    @Test
    fun aPressLeavesWhoeverHasGoneOnWhereTheyAre() {
        open()
        val (first, second) = foods()
        scrollTo(first.isIt()).act("Delete")
        waitForTheReaderOn(second)
        waitFor("toast.dismiss")
        val elsewhere = rule.onNodeWithTag("log.date")
        reader.goTo(elsewhere)
        rule.letADoubleTapPass()
        rule.onNodeWithTag("toast.dismiss").performClick()
        waitForNo("toast.dismiss")
        rule.waitForIdle()
        assertTrue(reader.isOn(elsewhere))
    }

    /** Its next is another meal's, with the hours between them: on a phone that isn't always drawn. */
    @Test
    fun aMealRemovedByItsMenuLeavesItOnTheNextMeal() {
        open()
        val meals = day(TUESDAY).items.mapNotNull { it.meal }
        val (meal, next) = meals
        scrollTo(hasContentDescription("${meal.title} options")).press()
        press("log.hourMenu.remove")
        waitForTheReaderOn(next.foods.first())
        waitUntil("It's gone") { foods().size == meals.sumOf { it.foods.size } - meal.foods.size }
        press("toast.undo")
        waitForNo("toast.undo")
        waitForTheReaderOn(next.foods.first())
    }

    /** Has a meal removed by its [menu], with Swift's answer still to come. Until then it's on the page, and that button has the focus. */
    private fun removeSlowly(menu: SemanticsNodeInteraction): CompletableDeferred<Unit> {
        val hold = CompletableDeferred<Unit>().also { bridge.hold = it }
        menu.press()
        waitFor("log.hourMenu.remove")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("log.hourMenu.remove").performSemanticsAction(SemanticsActions.OnClick)
        return hold
    }

    @Test
    fun theNextMealIsBroughtInSightAtOnce() {
        open()
        val (meal, next) = day(TUESDAY).items.mapNotNull { it.meal }
        val hold = removeSlowly(scrollTo(hasContentDescription("${meal.title} options")))
        waitForTheReaderOn(next.foods.first())
        assertTrue("It's in the log still", foods().any { it.id == meal.foods.first().id })
        hold.complete(Unit)
        waitFor("toast.undo")
        waitUntil("It's gone") { foods().first().id == next.foods.first().id }
        rule.waitForIdle()
        waitForTheReaderOn(next.foods.first())
    }

    /** The one before the last is in sight as it is, and so is the button that it leaves. */
    @Test
    fun theLastMealsButtonIsLeftAtOnce() {
        open()
        val (before, meal) = day(TUESDAY).items.mapNotNull { it.meal }.takeLast(2)
        scrollTo(meal.foods.first().isIt())
        val hold = removeSlowly(rule.onAllNodesWithTag("log.mealMenu").onLast())
        waitForTheReaderOn(before.foods.last())
        assertTrue("It's in the log still", foods().any { it.id == meal.foods.first().id })
        hold.complete(Unit)
        waitFor("toast.undo")
        waitForTheReaderOn(before.foods.last())
    }

    /** The bar goes with them, and the button that was pressed. */
    @Test
    fun whatsPickedOutAndDeletedLeavesItOnTheNextOne() {
        open()
        val foods = foods()
        scrollTo(foods[1].isIt()).act("Select")
        waitFor("selection.bar")
        row(foods[0]).act("Select")
        press("selection.delete")
        waitForTheReaderOn(foods[2])
        waitForNo("selection.bar")
        waitFor("toast.undo")
        waitForTheReaderOn(foods[2])
        press("toast.dismiss")
        waitForNo("toast.dismiss")
        waitForTheReaderOn(foods[2])
    }

    /** Swift has said that it's gone by the time its sheet is down. */
    @Test
    fun aFoodDeletedFromItsAmountLeavesItOnTheNextOne() {
        open()
        val (first, second) = foods()
        scrollTo(first.isIt()).press()
        press("entryEditor.delete")
        waitForNo("amount.panel")
        waitForTheReaderOn(second)
    }

    @Test
    fun anAmountThatsClosedLeavesItOnItsFood() {
        open()
        val food = foods().first()
        scrollTo(food.isIt()).press()
        press("entryEditor.cancel")
        waitForNo("amount.panel")
        waitForTheReaderOn(food)
    }

    /** A day with nothing left in it has no row to go to. Its line is over it, and says what there is to eat again. */
    @Test
    fun withTheLastOfTheDayGoneItsOnTheDaysLine() = theLastOfTheDayGoes()

    /** The line goes with the day then, and is out of sight over the hours before the last food. */
    @Test
    @TwiceTheText
    fun soItIsAtTwiceTheText() = theLastOfTheDayGoes()

    /** On its side it does so too. */
    @Test
    @OnItsSide(731, 411)
    fun soItIsOnItsSide() = theLastOfTheDayGoes()

    private fun theLastOfTheDayGoes() {
        open(waitFor = "log.left")
        val foods = foods()

        fun waitForTheReaderAfter(at: Int) =
            foods.getOrNull(at + 1)?.let { waitForTheReaderOn(it) } ?: waitForTheReaderOn("log.left")
        val _ = scrollTo(foods.first().isIt())
        for ((at, food) in foods.withIndex()) {
            row(food).act("Delete")
            waitFor("toast.dismiss")
            waitUntil("It has gone") { foods().none { it.id == food.id } }
            // At twice the text what's said of a long name has all of the list on a low phone, and nothing in it can have the focus then.
            if (theMessageHasAllOfTheList()) waitForTheReaderOn("toast.message") else waitForTheReaderAfter(at)
            press("toast.dismiss")
            waitForNo("toast")
            waitForTheReaderAfter(at)
        }
    }

    private fun theMessageHasAllOfTheList() =
        nodes("toast").single().boundsInRoot.top <= nodes("log.list").single().boundsInRoot.top

    // MARK: Room for the message

    /** It stays until it's answered, and what it covers can't be read. */
    @Test
    fun allOfTheLogCanBeReadWithTheMessageOverIt() {
        open()
        scrollTo(foods().first().isIt()).act("Delete")
        waitFor("toast.undo")
        rule.waitForIdle()
        val last = scrollTo(hasText("Complete days teach", substring = true))
        while (reader.goesOn(rule.onNodeWithTag("log.list").fetchSemanticsNode())) rule.waitForIdle()
        val end = last.fetchSemanticsNode().let { it.positionInRoot.y + it.size.height }
        val message =
            rule
                .onNodeWithTag("toast")
                .fetchSemanticsNode()
                .positionInRoot.y
        assertTrue("It ends at $end, and the message is at $message", end <= message)
    }

    // MARK: The logger

    private fun title(sheet: String): String? =
        nodes(sheet)
            .single()
            .config
            .getOrNull(SemanticsProperties.PaneTitle)

    /** What's said as a page comes up: the first thing on each is Cancel or Back, and what it's of comes after that. */
    @Test
    fun eachPageOfTheLoggerSaysWhatItIs() {
        open("-log", "search", waitFor = "logger.savedMeal")
        openTheMealSoFar()
        waitUntil("The meal so far") { title("logger") == "Logging · this meal" }
        rule.letADoubleTapPass()
        InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
        waitFor("logger.results")
        assertEquals("Its field says what the search is", null, title("logger"))
        press("logger.pickTime")
        waitUntil("The time") { title("logger") == "Eaten at" }
        press("timePicker.cancel")
        waitUntil("The search") { title("logger") == null }
        press("logger.quickAdd")
        waitUntil("Quick add") { title("logger") == "Quick add" }
        press("quickAdd.cancel")
        waitFor("logger.results")
        goBackTo("logger.savedMeal").press()
        waitFor("savedMeal.food")
        val meal = checkNotNull(title("logger"))
        assertTrue(meal, rule.onAllNodes(hasText(meal)).fetchSemanticsNodes().isNotEmpty())
        press("savedMeal.food")
        waitFor("portion.unit")
        val food = checkNotNull(title("logger"))
        assertTrue("$food isn't $meal", food != meal)
        assertTrue(food, rule.onAllNodes(hasText(food)).fetchSemanticsNodes().isNotEmpty())
    }

    /**
     * Types [words], and waits for what Return logs, which can be the only row there's room for over the last food's Undo, and for all the rest:
     * the person's own foods are listed first. The line that comes with the last of them is in the list then, in sight or not.
     */
    private fun type(words: String) {
        waitUntil("The last words have gone") {
            nodes("logger.search")
                .single()
                .config[SemanticsProperties.EditableText]
                .text
                .isEmpty()
        }
        rule.onNodeWithTag("logger.search").performTextInput(words)
        waitUntil("All of $words is found") {
            val rows = nodes("logger.results").single().config[SemanticsProperties.IndexForKey]
            rows("packaged") >= 0 &&
                nodes("logger.food").any { food ->
                    val said =
                        food.config
                            .getOrNull(SemanticsProperties.ContentDescription)
                            ?.joinToString()
                            .orEmpty()
                    "Return logs it" in said && said.contains(words, ignoreCase = true)
                }
        }
        rule.letADoubleTapPass()
    }

    /** On a small phone the next food is over the sheet's top then. The reader goes on past the first thing in sight, and comes to it. */
    @Test
    fun theNextFoodIsReachedOverTheLastOnesUndo() {
        open("-log", "search", waitFor = "logger.savedMeal")
        val before = foods(TODAY).size
        type("banana")
        rule.onNodeWithTag("logger.search").performImeAction()
        waitFor("toast.undo")
        type("chicken")
        goBackTo("logger.addFood").press()
        waitUntil("It's logged") { foods(TODAY).size == before + 2 }
    }

    /** It goes back a page at a time, and the last is seldom a whole one. What's left of that one isn't for the sheet. */
    @Test
    fun atTheEndOfTheSearchTheSheetStaysWhereItIs() {
        open("-log", "search", waitFor = "logger.savedMeal")
        type("chicken")
        val before = nodes("logger").single().boundsInWindow.top
        var pages = 0
        while (reader.goesBack(rule.onNodeWithTag("logger.results").fetchSemanticsNode())) {
            rule.waitForIdle()
            pages++
            assertEquals("After $pages", before, nodes("logger").single().boundsInWindow.top, 0.5f)
        }
        assertTrue("There's more than one", pages > 1)
    }

    /** The first [tag] of the search's rows that the reader comes to, going back from the field. The Undo and the keyboard can be over the others. */
    private fun goBackTo(tag: String): SemanticsNodeInteraction {
        // Back from another page it's on its way up, and takes the room of what was in sight before.
        waitUntil("The search stands on the keyboard") { rule.loggerStandsOnTheKeyboard() }
        var found = nodes(tag).firstOrNull(reader::comesTo)
        while (found == null) {
            val rows = rule.onNodeWithTag("logger.results").fetchSemanticsNode()
            assertTrue("There's more of them", reader.goesBack(rows))
            rule.waitForIdle()
            found = nodes(tag).firstOrNull(reader::comesTo)
        }
        // That very row: the list can hold others that it doesn't show, and how many of those come before it changes.
        val row = found.id
        return rule.onNode(SemanticsMatcher("$tag, the row that was found") { it.id == row })
    }

    private fun hourOf(millis: Long) = "log.add.${Instant.ofEpochMilli(millis).atZone(ZoneId.systemDefault()).hour}"

    private fun openTheLoggerAt(hour: String) {
        scrollTo(hasTestTag(hour)).press()
        waitFor("logger.savedMeal")
    }

    private fun closeTheLogger() {
        press("logger.done")
        waitForNo("logger")
    }

    /** Logged to Tuesday from the logger that's open. */
    private fun log(words: String) {
        type(words)
        rule.onNodeWithTag("logger.search").performImeAction()
        waitUntil("It says so") {
            val said = hasTestTag("toast.message") and hasText(words, substring = true, ignoreCase = true)
            rule.onAllNodes(said).fetchSemanticsNodes().isNotEmpty()
        }
    }

    /** The meal of Tuesday's with a food that isn't one of these. */
    private fun mealWithMoreThan(before: List<MacroFoodRow>): MacroMealCard {
        val known = before.map { it.id }
        return day(TUESDAY).items.firstNotNullOf { item ->
            item.meal?.takeIf { meal -> meal.foods.any { it.id !in known } }
        }
    }

    /** How far down the day's list is. */
    private fun down() =
        rule
            .onNodeWithTag("log.list")
            .fetchSemanticsNode()
            .config[SemanticsProperties.VerticalScrollAxisRange]
            .value()

    private fun waitForTheReaderOnTheHeadOf(meal: MacroMealCard) {
        // By its time too: a day has more than one snack.
        val time = Instant.ofEpochMilli(meal.startMillis).atZone(ZoneId.systemDefault())
        val words = "${meal.title}, ${DateTimeFormatter.ofPattern("h:mm").format(time)}"
        val head = hasTestTag("log.meal") and hasText(words, substring = true)
        waitUntil("It's on $words") {
            rule
                .onAllNodes(head)
                .fetchSemanticsNodes()
                .singleOrNull()
                ?.let(reader::isOn) == true
        }
    }

    /** An hour goes once there's a meal at it, and is there again when that's taken back. */
    @Test
    fun fromTheLoggerItsBackOnTheHourOrOnTheMealThatsThereNow() {
        open()
        val time = day(TUESDAY).items.firstNotNullOf { it.hours?.offered?.firstOrNull() }
        val hour = hourOf(time)
        openTheLoggerAt(hour)
        closeTheLogger()
        waitForTheReaderOn(hour)
        openTheLoggerAt(hour)
        val (before, down) = foods() to down()
        log("banana")
        closeTheLogger()
        val meal = mealWithMoreThan(before)
        assertEquals("It's at the hour", time, meal.startMillis)
        waitForNo(hour)
        waitForTheReaderOnTheHeadOf(meal)
        // What the message covers of the logger, over its keyboard, it doesn't cover here.
        assertEquals("The page hasn't moved", down, down(), 0f)
        press("toast.undo")
        waitForTheReaderOn(hour)
    }

    /** The time can be another by then, with the hour there still and the food in a meal further down than what's drawn. */
    @Test
    fun fromTheLoggerItsOnTheMealThatHasTheFoodWheneverThatIs() {
        open()
        val time = day(TUESDAY).items.firstNotNullOf { it.hours?.offered?.firstOrNull() }
        val hour = hourOf(time)
        openTheLoggerAt(hour)
        press("logger.pickTime")
        waitFor("timePicker.usual")
        rule.letADoubleTapPass()
        rule.onAllNodesWithTag("timePicker.usual").onLast().press()
        waitFor("logger.search")
        val before = foods()
        log("banana")
        // Taken back before the logger is closed, so the one before it is the last.
        log("chicken")
        press("toast.undo")
        waitUntil("It's taken back") { foods().size == before.size + 1 }
        closeTheLogger()
        val meal = mealWithMoreThan(before)
        assertTrue("It isn't at the hour", meal.startMillis > time)
        waitForTheReaderOnTheHeadOf(meal)
        scrollTo(hasTestTag(hour)).assertIsDisplayed()
    }

    /** Two foods logged now, and the page of what they are together. */
    private fun openTheMealSoFar() {
        for (words in listOf("banana", "chicken")) {
            val before = foods(TODAY).size
            type(words)
            rule.onNodeWithTag("logger.search").performImeAction()
            waitUntil("It's logged") { foods(TODAY).size == before + 1 }
        }
        press("logger.meal")
        waitUntil("Both are there") { nodes("mealSheet.entry").size == 2 }
        rule.letADoubleTapPass()
    }

    @Test
    fun aFoodDeletedFromTheMealSoFarLeavesItOnTheNextOne() {
        open("-log", "search", waitFor = "logger.savedMeal")
        openTheMealSoFar()
        // Logged in the same moment here, either can be the first.
        val before = foods(TODAY)
        rule.onAllNodesWithTag("mealSheet.entry").onFirst().act("Delete")
        waitUntil("It's gone") { nodes("mealSheet.entry").size == 1 }
        val gone = before.single { food -> foods(TODAY).none { it.id == food.id } }
        waitFor("toast.undo")
        waitForTheReaderOn("mealSheet.entry")
        val undo =
            rule
                .onNodeWithTag("mealSheet.entry")
                .actions()
                .last()
                .label
        assertTrue(undo, undo.startsWith("Undo deleting ${gone.name}"))
        rule.onNodeWithTag("mealSheet.entry").act(undo)
        waitUntil("It's back") { nodes("mealSheet.entry").size == 2 }
        rule.waitForIdle()
        waitUntil("It's where it was") { reader.isOn(rule.onAllNodesWithTag("mealSheet.entry").onLast()) }
    }

    @Test
    fun aFoodTakenOutOfAMealLeavesItOnTheNextOne() {
        open("-log", "search", waitFor = "logger.savedMeal")
        press("logger.savedMeal")
        waitFor("savedMeal.food")
        val rows = {
            nodes("savedMeal.food").map {
                it.config[SemanticsProperties.Text].joinToString { text ->
                    text.text
                }
            }
        }
        val before = rows()
        assertTrue("$before", before.size >= 2)
        rule.onAllNodesWithTag("savedMeal.food").onFirst().act("Remove from Meal")
        waitUntil("It's out") { rows() == before.drop(1) }
        waitForTheReaderOn("savedMeal.food")
    }

    private companion object {
        const val TUESDAY = "2026-12-15"
        const val TODAY = "2026-12-16"
    }

    // MARK: For the try only

    /**
     * [theLastOfTheDayGoes], with what each of its waits saw of the row it's for: when it was in the list and when it wasn't, and whether it left
     * between two looks. Red when one left, or always.
     */
    private fun forTheTryTheLastGoes(always: Boolean = false) {
        open(waitFor = "log.left")
        val foods = foods()
        val met = mutableListOf<String>()
        var left = 0

        fun waitOn(
            what: String,
            isIt: SemanticsMatcher,
        ) {
            val from = SystemClock.uptimeMillis()
            val way = mutableListOf<String>()
            var wasThere: Boolean? = null
            var looks = 0

            fun look(): SemanticsNode? {
                val row = rule.onAllNodes(isIt).fetchSemanticsNodes().firstOrNull()
                val isThere = row != null
                if (isThere != wasThere) {
                    way += "${if (isThere) "there" else "away"} at ${SystemClock.uptimeMillis() - from} ms, look $looks"
                    if (wasThere == true) left++
                    wasThere = isThere
                }
                looks++
                return row
            }
            val came =
                runCatching {
                    waitUntil("It's on $what") {
                        val isOn = look()?.let(reader::isOn) == true
                        // As the test did it, which looked again once it knew where the reader is.
                        look() != null && isOn
                    }
                }
            way +=
                "${if (came.isSuccess) "on it" else "NEVER on it"} at ${SystemClock.uptimeMillis() - from} ms, look $looks"
            met += "${what.take(16)}: ${way.joinToString(", ")}"
            if (came.isFailure) throw AssertionError("READ left $left | ${met.joinToString(" | ")}")
        }

        fun waitAfter(at: Int) =
            foods.getOrNull(at + 1)?.let { waitOn(it.fullName, it.isIt()) }
                ?: waitOn("log.left", hasTestTag("log.left"))
        val _ = scrollTo(foods.first().isIt())
        for ((at, food) in foods.withIndex()) {
            row(food).act("Delete")
            waitFor("toast.dismiss")
            waitUntil("It has gone") { foods().none { it.id == food.id } }
            if (theMessageHasAllOfTheList()) waitOn("toast.message", hasTestTag("toast.message")) else waitAfter(at)
            press("toast.dismiss")
            waitForNo("toast")
            waitAfter(at)
        }
        if (always || left > 0) throw AssertionError("READ left $left | ${met.joinToString(" | ")}")
    }

    private fun theMeals(): String =
        nodes("logger.savedMeal").joinToString(prefix = "[", postfix = "]") {
            "#${it.id} y${it.positionInRoot.y.toInt()}${if (it.layoutInfo.isPlaced) "" else " NOT PLACED"}${if (reader
                    .comesTo(
                        it,
                    )
            ) {
                " READ"
            } else {
                ""
            }}"
        }

    private fun theKeyboard(): Int =
        rule.atTheFootOf((nodes("logger").first().root as ViewRootForTest).view.rootView, WindowInsetsCompat.Type.ime())

    /**
     * [eachPageOfTheLoggerSaysWhatItIs] as far as the saved meal it goes back to, by its place among them as the test had it: the keyboard and
     * the meals after Cancel, as one is found, and at each frame of a double tap's time after. Red when they change after it's found, or always.
     */
    private fun forTheTryTheMeals(always: Boolean = false) {
        open("-log", "search", waitFor = "logger.savedMeal")
        openTheMealSoFar()
        waitUntil("The meal so far") { title("logger") == "Logging · this meal" }
        rule.letADoubleTapPass()
        InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
        waitFor("logger.results")
        press("logger.pickTime")
        waitUntil("The time") { title("logger") == "Eaten at" }
        press("timePicker.cancel")
        waitUntil("The search") { title("logger") == null }
        press("logger.quickAdd")
        waitUntil("Quick add") { title("logger") == "Quick add" }
        press("quickAdd.cancel")
        waitFor("logger.results")
        val from = SystemClock.uptimeMillis()
        val said = mutableListOf("CANCELLED keyboard ${theKeyboard()} ${theMeals()}")

        fun note(what: String) {
            said += "$what +${SystemClock.uptimeMillis() - from} ms keyboard ${theKeyboard()} ${theMeals()}"
        }
        var pages = 0
        while (nodes("logger.savedMeal").none(reader::comesTo)) {
            val rows = rule.onNodeWithTag("logger.results").fetchSemanticsNode()
            if (!reader.goesBack(rows)) throw AssertionError("READ no more after $pages | ${said.joinToString(" | ")}")
            rule.waitForIdle()
            note("PAGE ${++pages}")
        }
        val at = nodes("logger.savedMeal").indexOfFirst(reader::comesTo)
        val found = nodes("logger.savedMeal")[at].id
        note("FOUND #$found, number $at")
        var last = theMeals()
        var changes = 0

        fun compare(what: String) {
            val now = theMeals()
            if (now != last) {
                last = now
                changes++
                note(what)
            }
        }
        rule.mainClock.autoAdvance = false
        repeat(30) {
            rule.mainClock.advanceTimeByFrame()
            compare("FRAME $it")
        }
        rule.mainClock.autoAdvance = true
        repeat(20) {
            SystemClock.sleep(50)
            compare("LATER $it")
        }
        val byPlace = runCatching { rule.onAllNodesWithTag("logger.savedMeal")[at].fetchSemanticsNode().id }
        val itself = nodes("logger.savedMeal").any { it.id == found }
        said +=
            "THEN number $at is ${byPlace.getOrNull()?.let {
                "#$it"
            } ?: "NOBODY"}, #$found is ${if (itself) "there" else "GONE"}"
        if (always || changes > 0 || byPlace.getOrNull() != found ||
            !itself
        ) {
            throw AssertionError("READ ${said.joinToString(" | ")}")
        }
    }

    @Test
    @TwiceTheText
    fun forTheTryTwice0() = forTheTryTheLastGoes(always = true)

    @Test
    @TwiceTheText
    fun forTheTryTwice1() = forTheTryTheLastGoes()

    @Test
    @TwiceTheText
    fun forTheTryTwice2() = forTheTryTheLastGoes()

    @Test
    @TwiceTheText
    fun forTheTryTwice3() = forTheTryTheLastGoes()

    @Test
    @TwiceTheText
    fun forTheTryTwice4() = forTheTryTheLastGoes()

    @Test
    @TwiceTheText
    fun forTheTryTwice5() = forTheTryTheLastGoes()

    @Test
    @TwiceTheText
    fun forTheTryTwice6() = forTheTryTheLastGoes()

    @Test
    @TwiceTheText
    fun forTheTryTwiceMended1() = theLastOfTheDayGoes()

    @Test
    @TwiceTheText
    fun forTheTryTwiceMended2() = theLastOfTheDayGoes()

    @Test
    @TwiceTheText
    fun forTheTryTwiceMended3() = theLastOfTheDayGoes()

    @Test
    @TwiceTheText
    fun forTheTryTwiceMended4() = theLastOfTheDayGoes()

    @Test
    fun forTheTryMeals0() = forTheTryTheMeals(always = true)

    @Test
    fun forTheTryMeals1() = forTheTryTheMeals()

    @Test
    fun forTheTryMeals2() = forTheTryTheMeals()

    @Test
    fun forTheTryMeals3() = forTheTryTheMeals()

    @Test
    fun forTheTryMeals4() = forTheTryTheMeals()

    @Test
    fun forTheTryMeals5() = forTheTryTheMeals()

    @Test
    fun forTheTryMeals6() = forTheTryTheMeals()

    @Test
    fun forTheTryMealsMended1() = eachPageOfTheLoggerSaysWhatItIs()

    @Test
    fun forTheTryMealsMended2() = eachPageOfTheLoggerSaysWhatItIs()

    @Test
    fun forTheTryMealsMended3() = eachPageOfTheLoggerSaysWhatItIs()

    @Test
    fun forTheTryMealsMended4() = eachPageOfTheLoggerSaysWhatItIs()
}
