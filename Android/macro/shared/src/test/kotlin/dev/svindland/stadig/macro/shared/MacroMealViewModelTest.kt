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
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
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
        val model = MacroAppModel(fake, { 7L }, MutableStateFlow("Europe/Oslo"), {}, CoroutineScope(dispatcher))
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
            var closed = 0
            fake.receipts += BridgeResult.Failed(BridgeProblem.Storage)
            viewModel.log { closed += 1 }
            assertEquals(0, closed, "It isn't in")
            val hold = CompletableDeferred<Unit>()
            fake.writeHold = hold
            fake.receipts += receipt(MacroReceipts.LOGGED_MEAL)
            viewModel.log { closed += 1 }
            viewModel.log { closed += 1 }
            hold.complete(Unit)
            assertEquals(1, closed)
            assertEquals(2, sent.size, "The second tap found the first on its way")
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
            viewModel.log { error("It wasn't logged") }
        }

    /** The meal has the id made as its name was asked for, so that Save tapped again after a lost answer is the same meal. */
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
            var closed = false
            viewModel.delete { closed = true }
            assertTrue(closed)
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
            val viewModel = meals(MealFixtures.SO_FAR, MacroMealScreen(without), MealFixtures.SO_FAR)
            val _ = show(viewModel)
            viewModel.open(null, null, null)
            val hold = CompletableDeferred<Unit>()
            fake.writeHold = hold
            fake.receipts += receipt(MacroReceipts.DELETED, canRetry = true)
            viewModel.remove(turkey)
            assertEquals(turkey.food.id, viewModel.state.value.going)
            viewModel.remove(bread)
            hold.complete(Unit)
            assertNull(viewModel.state.value.going)
            assertEquals(1, fake.writes.size)
            assertEquals(listOf(turkey.food.id), (fake.writes.single().first as MacroFoodsRequest).ids)

            fake.receipts += receipt(MacroReceipts.DELETED)
            viewModel.remove(turkey)
            assertEquals(turkey.food.id, viewModel.state.value.going, "Until the meal is read without it")
            viewModel.retry()
            assertEquals(without, viewModel.state.value.meal)
            assertNull(viewModel.state.value.going)
            viewModel.retry()
            assertNull(viewModel.state.value.going, "Undo has brought it back")
        }
}
