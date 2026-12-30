package dev.svindland.stadig.macro.shared

import androidx.lifecycle.SavedStateHandle
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** The meal that's open, over a fake bridge: when it asks Swift for it, and what each change sends. */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroMealViewModelTest {
    private val fake = FakeMacroAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()
    private val saved = SavedStateHandle()
    private lateinit var model: MacroAppModel

    @BeforeTest
    fun setMain() {
        Dispatchers.setMain(dispatcher)
        repeat(9) { fake.settleAnswers += BridgeResult.Ok(LogFixtures.STATUS) }
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun meals(vararg answers: MacroMealScreen): MacroMealViewModel {
        fake.statusAnswers += BridgeResult.Ok(LogFixtures.STATUS)
        fake.mealAnswers += answers.map { BridgeResult.Ok(it) }
        model = MacroAppModel(fake, { 7L }, MutableStateFlow("Europe/Oslo"), {}, CoroutineScope(dispatcher))
        return MacroMealViewModel(model, saved)
    }

    private fun TestScope.show(viewModel: MacroMealViewModel): Job =
        backgroundScope.launch(dispatcher) { viewModel.state.collect {} }

    private val asked get() = fake.mealCalls.map { it.first }
    private val sent get() = fake.writes.map { it.first as MacroMealChange }
    private val turkey = checkNotNull(MealFixtures.SAVED.meal).foods[0]
    private val bread = checkNotNull(MealFixtures.SAVED.meal).foods[1]
    private val sandwich = checkNotNull(MealFixtures.REQUEST.saved)

    /** Its status is the one there is, so that no write has the meal asked for again. */
    private fun receipt(
        kind: String,
        canRetry: Boolean? = null,
    ) = BridgeResult.Ok(LogFixtures.DELETED.copy(kind = kind, canRetry = canRetry))

    @Test
    fun itAsksOnlyWhileItsOpenAndSeen() =
        runTest {
            val viewModel = meals(MealFixtures.SAVED, MealFixtures.SO_FAR)
            viewModel.open(sandwich, day = null, pickedMillis = null)
            assertEquals(emptyList(), asked)
            val _ = show(viewModel)
            assertEquals(listOf(MacroMealRequest(sandwich, null, null, emptyList())), asked)
            assertEquals(MealFixtures.SAVED.meal, viewModel.state.value.meal)
            viewModel.close()
            assertEquals(MacroMealState(), viewModel.state.value)
            viewModel.open(null, "2026-12-13", 5)
            assertEquals(MacroMealRequest(null, "2026-12-13", 5, emptyList()), asked.last())
            assertEquals(MealFixtures.SO_FAR.meal, viewModel.state.value.meal)
        }

    /** The logger's time is another, and a food is left out and in again: each is another meal to read, and what's shown stays meanwhile. */
    @Test
    fun whatsLeftOutAndTheTimeAreAskedFor() =
        runTest {
            val viewModel = meals(*Array(5) { MealFixtures.SAVED })
            val _ = show(viewModel)
            viewModel.open(sandwich, null, null)
            val hold = CompletableDeferred<Unit>()
            fake.mealHold = hold
            viewModel.toggle(bread)
            assertEquals(MealFixtures.SAVED.meal, viewModel.state.value.meal)
            viewModel.toggle(turkey)
            viewModel.toggle(bread)
            assertEquals(
                listOf(listOf(), listOf(bread), listOf(bread, turkey), listOf(turkey)).map { foods ->
                    foods.map { it.food.id }
                },
                asked.map { it.skipping },
            )
            viewModel.at("2026-12-13", 5)
            assertEquals(MacroMealRequest(sandwich, "2026-12-13", 5, listOf(turkey.food.id)), asked.last())
            hold.complete(Unit)
        }

    @Test
    fun aMealThatsGoneIsReadAsNone() =
        runTest {
            val viewModel = meals(MacroMealScreen(null))
            val _ = show(viewModel)
            assertFalse(viewModel.state.value.read)
            viewModel.open(sandwich, null, null)
            assertTrue(viewModel.state.value.read)
            assertNull(viewModel.state.value.meal)
        }

    /** Closed as the answer comes in, before the read hears of it. What's opened next would have that meal on its page. */
    @Test
    fun aReadThatLandsAfterItsMealWasClosedIsDropped() =
        runTest(dispatcher) {
            Dispatchers.setMain(StandardTestDispatcher(testScheduler))
            val viewModel = meals(MealFixtures.SAVED, MealFixtures.SO_FAR)
            val _ = show(viewModel)
            for ((index, meal) in listOf(sandwich, null).withIndex()) {
                viewModel.open(meal, null, null)
                val hold = CompletableDeferred<Unit>().also { fake.mealHold = it }
                runCurrent()
                assertEquals(index + 1, asked.size)
                hold.complete(Unit)
                viewModel.close()
                runCurrent()
                assertEquals(MacroMealState(), viewModel.state.value)
            }
        }

    @Test
    fun aReadThatFailedLeavesWhatWasThere() =
        runTest {
            val viewModel = meals(MealFixtures.SAVED)
            fake.mealAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            fake.mealAnswers += BridgeResult.Ok(MealFixtures.SO_FAR)
            val _ = show(viewModel)
            viewModel.open(sandwich, null, null)
            viewModel.toggle(bread)
            assertEquals(BridgeProblem.Storage, viewModel.state.value.problem)
            assertEquals(MealFixtures.SAVED.meal, viewModel.state.value.meal)
            viewModel.retry()
            assertNull(viewModel.state.value.problem)
            assertEquals(MealFixtures.SO_FAR.meal, viewModel.state.value.meal)
        }

    /** The system ended the activity: the meal, what's left out of it and the name being asked for are there again. */
    @Test
    fun whatsOpenSurvivesTheSystem() =
        runTest {
            val before = meals(MealFixtures.SAVED, MealFixtures.SAVED)
            val seen = show(before)
            before.open(sandwich, "2026-12-13", 5)
            before.toggle(bread)
            before.askName()
            seen.cancel()
            val after = meals(MealFixtures.SAVED)
            val _ = show(after)
            assertEquals(MacroMealRequest(sandwich, "2026-12-13", 5, listOf(bread.food.id)), asked.last())
            assertTrue(after.state.value.naming)
            assertEquals(sandwich, after.state.value.saved)
        }

    @Test
    fun aMealIsLoggedWithoutWhatsLeftOutAndAtItsTime() =
        runTest {
            val viewModel = meals(MealFixtures.SAVED, MealFixtures.SAVED)
            val _ = show(viewModel)
            viewModel.open(sandwich, "2026-12-13", 5)
            viewModel.toggle(bread)
            fake.receipts += BridgeResult.Failed(BridgeProblem.Storage)
            viewModel.log()
            assertTrue(viewModel.state.value.open, "It isn't in")
            val hold = CompletableDeferred<Unit>()
            fake.writeHold = hold
            fake.receipts += receipt(MacroReceipts.LOGGED_MEAL)
            viewModel.log()
            viewModel.log()
            assertTrue(viewModel.state.value.open)
            hold.complete(Unit)
            assertEquals(MacroMealState(done = true), viewModel.state.value)
            viewModel.log()
            assertEquals(2, sent.size, "The second tap found the first on its way, and the third no meal")
            viewModel.took()
            assertEquals(MacroMealState(), viewModel.state.value)
            val log = sent.last()
            assertEquals(
                MacroMealChange(
                    log.action,
                    MacroMealChanges.LOG,
                    sandwich,
                    null,
                    listOf(bread.food.id),
                    null,
                    "2026-12-13",
                    5,
                    null,
                ),
                log,
            )
            assertNotEquals(sent[0].action, log.action)
        }

    @Test
    fun aMealThatsGoneStaysOpenWhenItsLogged() =
        runTest {
            val viewModel = meals(MealFixtures.SAVED)
            val _ = show(viewModel)
            viewModel.open(sandwich, null, null)
            fake.receipts += receipt(MacroReceipts.TOO_LATE, canRetry = false)
            viewModel.log()
            assertTrue(viewModel.state.value.open)
            assertFalse(viewModel.state.value.done)
        }

    /**
     * Of a page that's open by the time a Log or a Delete is in only the one it was tapped on has anything to do with it: another meal's, or
     * the same one's opened again, stays, and so do the words typed since.
     */
    @Test
    fun aChangeThatsInAfterItsPageClosedLeavesWhatsOpenAlone() =
        runTest {
            val viewModel = meals(*Array(4) { MealFixtures.SAVED })
            val _ = show(viewModel)
            for (change in listOf(viewModel::log, viewModel::delete)) {
                viewModel.open(sandwich, null, null)
                val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
                fake.receipts += receipt(MacroReceipts.LOGGED_MEAL)
                change()
                viewModel.close()
                viewModel.open(sandwich, null, null)
                hold.complete(Unit)
                assertTrue(viewModel.state.value.open)
                assertFalse(viewModel.state.value.done)
                viewModel.close()
            }
        }

    /** The root's Try again gets it in, and with the page left as it was another tap on Log would log the meal twice. */
    @Test
    fun aLogThatsInByTryingItAgainIsDoneToo() =
        runTest {
            val viewModel = meals(MealFixtures.SAVED, MealFixtures.SAVED)
            val _ = show(viewModel)
            for (closes in listOf(false, true)) {
                viewModel.open(sandwich, null, null)
                fake.receipts += listOf(BridgeResult.Failed(BridgeProblem.Storage), receipt(MacroReceipts.LOGGED_MEAL))
                viewModel.log()
                if (closes) viewModel.close()
                checkNotNull(model.problem.value?.again)()
                assertNull(model.problem.value)
                val done = MacroMealState(done = !closes)
                assertEquals(done, viewModel.state.value, "Only while it's the page that was tapped on")
            }
        }

    /**
     * The store refused it, or the answer was lost. What's named again is that meal, also once the activity has been made again: with another
     * record there would be two of it, and the first would still be said to have failed. Once it's in, by whichever way, these foods can be
     * saved as another.
     */
    @Test
    fun aMealSavedAgainAfterItFailedIsTheSameMeal() =
        runTest {
            val fails =
                listOf(BridgeResult.Failed(BridgeProblem.Storage), receipt(MacroReceipts.NOT_SAVED, canRetry = true))
            for ((index, failure) in fails.withIndex()) {
                val before = meals(MealFixtures.SO_FAR)
                val seen = show(before)
                before.open(null, null, null)
                fake.receipts += failure
                before.askName()
                before.name("Lunch")
                assertEquals(
                    "Lunch",
                    model.problem.value
                        ?.tap
                        ?.name,
                )
                seen.cancel()

                val same = model
                val after = if (index == 0) before else MacroMealViewModel(same, saved)
                fake.mealAnswers += List(2) { BridgeResult.Ok(MealFixtures.SO_FAR) }
                val _ = show(after)
                fake.receipts += receipt(MacroReceipts.MEAL_SAVED)
                after.askName()
                after.name("Dinner")
                assertNull(same.problem.value, "It's put right")
                fake.receipts += receipt(MacroReceipts.MEAL_SAVED)
                after.askName()
                after.name("Supper")
                val records = sent.takeLast(3).map { it.record }
                assertEquals(records[0], records[1])
                assertNotEquals(records[1], records[2], "The first is in")
                after.close()
            }
        }

    /** The first failed, and is still to be tried again: that one has the first foods. */
    @Test
    fun otherFoodsAreAnotherMeal() =
        runTest {
            val meal = checkNotNull(MealFixtures.SO_FAR.meal)
            val turned = MacroMealScreen(meal.copy(foods = meal.foods.reversed()))
            val fewer = MacroMealScreen(meal.copy(foods = meal.foods.drop(1)))
            val viewModel = meals(MealFixtures.SO_FAR, fewer, turned)
            val _ = show(viewModel)
            viewModel.open(null, null, null)
            repeat(3) {
                fake.receipts += BridgeResult.Failed(BridgeProblem.Storage)
                viewModel.askName()
                viewModel.name("Lunch")
                if (it < 2) viewModel.retry()
            }
            val (first, other, again) = sent.map { it.record }
            assertNotEquals(first, other)
            assertEquals(first, again, "The same foods, in whichever order")
        }

    /** A Save that the root's Try again got in has made its meal too. */
    @Test
    fun aMealThatsInByTryingItAgainIsntSavedOver() =
        runTest {
            val viewModel = meals(MealFixtures.SO_FAR)
            val _ = show(viewModel)
            viewModel.open(null, null, null)
            fake.receipts += listOf(BridgeResult.Failed(BridgeProblem.Storage), receipt(MacroReceipts.MEAL_SAVED))
            viewModel.askName()
            viewModel.name("Lunch")
            checkNotNull(model.problem.value?.again)()
            fake.receipts += receipt(MacroReceipts.MEAL_SAVED)
            viewModel.askName()
            viewModel.name("Dinner")
            assertEquals(sent[0].record, sent[1].record)
            assertNotEquals(sent[1].record, sent[2].record)
        }

    /**
     * The Save was in and its answer lost, and an amount was changed since: they're that meal, or a new one. The new one would be written over
     * the first with the record that's kept for a Save that didn't get in.
     */
    @Test
    fun aMealThatsInWithoutAnAnswerIsntSavedOver() =
        runTest {
            val meal = checkNotNull(MealFixtures.SO_FAR.meal)
            val viewModel = meals(MacroMealScreen(meal.copy(save = MacroMealSave(MacroMealStates.NEW, null, null, ""))))
            val _ = show(viewModel)
            viewModel.open(null, null, null)
            fake.receipts += receipt(MacroReceipts.NOT_SAVED, canRetry = true)
            viewModel.askName()
            viewModel.name("Lunch")
            val first = checkNotNull(sent.single().record)
            val changed = MacroMealSave(MacroMealStates.CHANGED, first.uppercase(), "Lunch", "")
            fake.mealAnswers += BridgeResult.Ok(MacroMealScreen(meal.copy(save = changed)))
            viewModel.retry()
            fake.receipts += receipt(MacroReceipts.MEAL_SAVED)
            viewModel.askName()
            viewModel.name("A bigger lunch")
            assertNotEquals(first, sent.last().record)
        }

    /** A blank name takes the one it was asked with, and it's by that one that it's said when it fails. */
    @Test
    fun aBlankNameIsSaidByTheSuggestedOne() =
        runTest {
            val viewModel = meals(MealFixtures.SO_FAR)
            val _ = show(viewModel)
            viewModel.open(null, null, null)
            fake.receipts += BridgeResult.Failed(BridgeProblem.Storage)
            viewModel.askName()
            viewModel.name("  ")
            val suggested = checkNotNull(MealFixtures.SO_FAR.meal?.save).suggestedName
            assertEquals(MacroTap(MacroDoing.SAVE, suggested), model.problem.value?.tap)
            assertEquals("  ", sent.single().name, "Swift gives it the name itself")
        }

    /** It's given once: a tap that the dialog hears on its way out saves nothing. */
    @Test
    fun aNameSavesOneMealOrRenamesIt() =
        runTest {
            val viewModel = meals(MealFixtures.SO_FAR, MealFixtures.SAVED)
            val _ = show(viewModel)
            viewModel.open(null, null, null)
            viewModel.askName()
            assertTrue(viewModel.state.value.naming)
            fake.receipts += receipt(MacroReceipts.MEAL_SAVED)
            viewModel.name(" Lunch ")
            assertFalse(viewModel.state.value.naming)
            viewModel.name(" Lunch ")
            val made = sent.single()
            assertEquals(listOf(MacroMealChanges.SAVE, null, " Lunch "), listOf(made.kind, made.meal, made.name))
            assertEquals(listOf(turkey, bread).map { it.food.id }, made.foods)
            assertEquals(36, made.record?.length)

            viewModel.close()
            viewModel.open(sandwich, null, null)
            viewModel.askName()
            fake.receipts += receipt(MacroReceipts.SAVED)
            viewModel.name("Lunch")
            val renamed = sent.last()
            assertEquals(
                listOf(MacroMealChanges.RENAME, sandwich, "Lunch"),
                listOf(renamed.kind, renamed.meal, renamed.name),
            )
            assertEquals(listOf(null, emptyList<String>()), listOf(renamed.record, renamed.foods))
        }

    @Test
    fun theOtherChanges() =
        runTest {
            val viewModel = meals(MealFixtures.SO_FAR, MealFixtures.SAVED)
            val _ = show(viewModel)
            viewModel.open(null, null, null)
            fake.receipts +=
                listOf(MacroReceipts.MEAL_UPDATED, MacroReceipts.SAVED, MacroReceipts.MEAL_DELETED).map { receipt(it) }
            viewModel.update()
            viewModel.close()
            viewModel.open(sandwich, null, null)
            viewModel.remove(bread)
            viewModel.delete()
            assertEquals(MacroMealState(done = true), viewModel.state.value)
            assertEquals(
                listOf(
                    listOf(MacroMealChanges.UPDATE, sandwich, listOf(turkey, bread).map { it.food.id }),
                    listOf(MacroMealChanges.REMOVE, sandwich, listOf(bread.food.id)),
                    listOf(MacroMealChanges.DELETE, sandwich, emptyList<String>()),
                ),
                sent.map { listOf(it.kind, it.meal, it.foods) },
            )
        }

    /** One of the meal so far is out of the log with it. Its row is gone from the swipe on, and is there again for what failed or was undone. */
    @Test
    fun aFoodIsTakenOutOfTheMealSoFar() =
        runTest {
            val without = checkNotNull(MealFixtures.SO_FAR.meal).let { it.copy(foods = it.foods.drop(1)) }
            val viewModel =
                meals(MealFixtures.SO_FAR, MealFixtures.SO_FAR, MacroMealScreen(without), MealFixtures.SO_FAR)
            val _ = show(viewModel)
            viewModel.open(null, null, null)
            val hold = CompletableDeferred<Unit>()
            fake.writeHold = hold
            fake.receipts += receipt(MacroReceipts.DELETED, canRetry = true)
            viewModel.remove(turkey)
            assertEquals(turkey.food.id, viewModel.state.value.going)
            var goes = false
            viewModel.remove(bread) { goes = true }
            assertFalse(goes, "Nothing else is taken while that's out, and no focus goes on from it")
            assertEquals(
                turkey.food.id,
                viewModel.state.value.going,
                "It's the first that's out, and its row would be back",
            )
            viewModel.retry()
            assertEquals(turkey.food.id, viewModel.state.value.going, "The meal is read with it still in")
            hold.complete(Unit)
            assertNull(viewModel.state.value.going)
            assertEquals(1, fake.writes.size)
            assertEquals(listOf(turkey.food.id), (fake.writes.single().first as MacroFoodsRequest).ids)

            fake.receipts += receipt(MacroReceipts.DELETED)
            viewModel.remove(turkey) { goes = true }
            assertTrue(goes)
            assertEquals(turkey.food.id, viewModel.state.value.going, "Until the meal is read without it")
            viewModel.retry()
            assertEquals(without, viewModel.state.value.meal)
            assertNull(viewModel.state.value.going)
            viewModel.retry()
            assertNull(viewModel.state.value.going, "Undo has brought it back")
        }
}
