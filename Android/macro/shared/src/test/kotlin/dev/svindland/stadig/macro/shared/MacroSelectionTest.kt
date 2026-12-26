package dev.svindland.stadig.macro.shared

import androidx.lifecycle.SavedStateHandle
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.first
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
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull

/** The foods picked out on the Log tab: which they are, and what a + or a target asks for with them. Today is Monday, 14 December. */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroSelectionTest {
    private val fake = FakeMacroAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()
    private val saved = SavedStateHandle()

    private val meal = LogFixtures.TODAY.items.firstNotNullOf { it.meal }
    private val breakfast = meal.foods.map { it.id }
    private val dinner =
        LogFixtures.TODAY.items
            .mapNotNull { it.meal }
            .last()
            .foods
            .single()

    @BeforeTest
    fun setMain() {
        Dispatchers.setMain(dispatcher)
        fake.statusAnswers += BridgeResult.Ok(LogFixtures.STATUS)
        repeat(9) { fake.settleAnswers += BridgeResult.Ok(LogFixtures.STATUS) }
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private val model by lazy {
        MacroAppModel(fake, { 7L }, MutableStateFlow("Europe/Oslo"), {}, CoroutineScope(dispatcher))
    }

    /** The page on screen, with today on it and then the [later] days. */
    private fun TestScope.log(vararg later: MacroLogDay): MacroLogViewModel {
        fake.dayAnswers += (listOf(LogFixtures.TODAY) + later).map { BridgeResult.Ok(it) }
        return MacroLogViewModel(model, saved).also { log ->
            backgroundScope.launch(dispatcher) { log.state.collect {} }
        }
    }

    private val MacroLogViewModel.selection get() = state.value.selection
    private val MacroLogViewModel.picked get() = selection.ids

    private val sent get() = fake.writes.map { it.first }

    private fun place(
        ids: List<String>,
        intent: String,
        now: Boolean = false,
        toMillis: Long? = null,
        days: List<String> = emptyList(),
    ) = MacroPlaceRequest("", ids, intent, now, toMillis, days)

    private fun placed() = sent.filterIsInstance<MacroPlaceRequest>().map { it.copy(action = "") }

    /** Its status is the one there is, so that it has no day asked for. */
    private fun receipt(
        kind: String,
        left: List<String>? = null,
        canRetry: Boolean? = null,
    ) = BridgeResult.Ok(
        LogFixtures.DELETED.copy(kind = kind, left = left, canRetry = canRetry, status = LogFixtures.STATUS),
    )

    // Which they are

    @Test
    fun aPartlySelectedMealSelectsTheRest() =
        runTest {
            val log = log()
            log.toggle(meal.foods[0])
            assertEquals(setOf(breakfast[0]), log.picked)
            log.toggle(meal)
            assertEquals(breakfast.toSet(), log.picked)
            log.toggle(dinner)
            log.toggle(meal)
            assertEquals(setOf(dinner.id), log.picked, "a whole one lets go of its own")
            log.toggle(dinner)
            assertEquals(MacroSelection(), log.selection)
        }

    @Test
    fun aFoodPickedFromItsAmountIsTheOnlyOne() =
        runTest {
            val log = log()
            log.toggle(meal)
            log.pick(dinner.id, MacroPlaceIntents.COPY)
            assertEquals(MacroSelection(setOf(dinner.id), MacroPlaceIntents.COPY), log.selection)
        }

    /** Another day is how a food is taken there. */
    @Test
    fun theSelectionStaysOnAnotherDay() =
        runTest {
            val log = log(LogFixtures.YESTERDAY.copy(items = emptyList()))
            log.toggle(meal)
            log.show(LogFixtures.YESTERDAY.day)
            assertEquals(
                LogFixtures.YESTERDAY.day,
                log.state.value.screen
                    ?.day,
            )
            assertEquals(breakfast.toSet(), log.picked)
        }

    @Test
    fun leavingTheTabClearsTheSelection() =
        runTest {
            val log = log()
            log.toggle(meal)
            log.switchIntent()
            log.leave()
            assertEquals(MacroSelection(), log.selection)
        }

    @Test
    fun theSelectionSurvivesARecreate() =
        runTest {
            val log = log()
            log.toggle(meal)
            log.switchIntent()
            val again = MacroLogViewModel(model, saved)
            assertEquals(MacroSelection(breakfast.toSet(), MacroPlaceIntents.COPY), again.selection)
        }

    /** By its swipe, or by something the page only hears of with the next day. */
    @Test
    fun aFoodDeletedMeanwhileLeavesIt() =
        runTest {
            val without =
                LogFixtures.TODAY.copy(
                    items =
                        LogFixtures.TODAY.items.map { item ->
                            item.copy(
                                meal =
                                    item.meal?.let {
                                        it.copy(
                                            foods =
                                                it.foods.filter { food ->
                                                    food.id !=
                                                        breakfast[1]
                                                },
                                        )
                                    },
                            )
                        },
                )
            val log = log(without)
            log.toggle(meal)
            log.toggle(dinner)
            fake.receipts += receipt(MacroReceipts.DELETED)
            log.delete(dinner)
            assertEquals(breakfast.toSet(), log.picked)
            fake.statusAnswers += BridgeResult.Ok(LogFixtures.STATUS.copy(revision = LogFixtures.STATUS.revision + 1))
            model.refresh()
            assertEquals(setOf(breakfast[0]), log.picked)
            assertEquals(setOf(breakfast[0]), MacroLogViewModel(model, saved).picked)
        }

    /** Its sheet can have given it a time on another day, which is saved before it's picked out. */
    @Test
    fun aFoodFromItsAmountStaysPickedOutOnItsNewDay() =
        runTest {
            val without =
                LogFixtures.TODAY.copy(
                    items =
                        LogFixtures.TODAY.items.filter {
                            it.meal?.foods?.first() !=
                                dinner
                        },
                )
            val log = log(without)
            log.pick(dinner.id, MacroPlaceIntents.MOVE)
            fake.statusAnswers += BridgeResult.Ok(LogFixtures.STATUS.copy(revision = LogFixtures.STATUS.revision + 1))
            model.refresh()
            assertEquals(without, log.state.value.screen)
            assertEquals(setOf(dinner.id), log.picked)
        }

    /** Let go of, it's as any other food: gone from the day it was picked on by hand, it isn't counted any more. */
    @Test
    fun aFoodFromItsAmountThatWasLetGoOfIsLikeAnyOther() =
        runTest {
            val others = LogFixtures.TODAY.items.filter { dinner !in it.meal?.foods.orEmpty() }
            val log = log(LogFixtures.TODAY.copy(items = others))
            log.pick(dinner.id, MacroPlaceIntents.MOVE)
            log.clearSelection()
            log.toggle(dinner)
            assertEquals(setOf(dinner.id), log.picked)
            fake.statusAnswers += BridgeResult.Ok(LogFixtures.STATUS.copy(revision = LogFixtures.STATUS.revision + 1))
            model.refresh()
            assertEquals(
                others,
                log.state.value.screen
                    ?.items,
            )
            assertEquals(emptySet(), log.picked)
        }

    /** The next food is picked out to be copied too: the bar has only gone because there was nothing to take. */
    @Test
    fun aCopyStaysACopyWhenTheLastFoodIsLetGoOf() =
        runTest {
            val log = log()
            log.toggle(dinner)
            log.switchIntent()
            log.toggle(dinner)
            assertEquals(MacroSelection(intent = MacroPlaceIntents.COPY), log.selection)
            log.toggle(meal)
            assertEquals(MacroSelection(breakfast.toSet(), MacroPlaceIntents.COPY), log.selection)
        }

    // Where they go

    @Test
    fun whereItsTakenIsWhatItSends() =
        runTest {
            val log = log()
            log.toggle(meal)
            log.switchIntent()
            repeat(5) { fake.receipts += receipt(MacroReceipts.COPIED) }
            log.placeNow()
            log.placeToday()
            log.placeTomorrow()
            log.placeAt(12L)
            log.placeOn(listOf("2026-12-15", "2026-12-16"))
            assertEquals(
                listOf(
                    place(breakfast, MacroPlaceIntents.COPY, now = true),
                    place(breakfast, MacroPlaceIntents.COPY, days = listOf("2026-12-14")),
                    place(breakfast, MacroPlaceIntents.COPY, days = listOf("2026-12-15")),
                    place(breakfast, MacroPlaceIntents.COPY, toMillis = 12L),
                    place(breakfast, MacroPlaceIntents.COPY, days = listOf("2026-12-15", "2026-12-16")),
                ),
                placed(),
            )
            assertEquals(5, sent.map { (it as MacroPlaceRequest).action }.toSet().size)
        }

    @Test
    fun aMoveEndsTheSelectionACopyKeepsIt() =
        runTest {
            val log = log()
            log.toggle(meal)
            log.switchIntent()
            fake.receipts += receipt(MacroReceipts.COPIED)
            log.placeNow()
            assertEquals(MacroSelection(breakfast.toSet(), MacroPlaceIntents.COPY), log.selection)
            log.switchIntent()
            fake.receipts += receipt(MacroReceipts.MOVED)
            log.placeNow()
            assertEquals(MacroSelection(), log.selection)
            log.placeNow()
            assertEquals(2, sent.size, "there's nothing to take anywhere")
        }

    /** What was picked out while it was on its way stays. */
    @Test
    fun whatAMoveLeftStaysPickedOut() =
        runTest {
            val log = log()
            log.toggle(meal)
            val out = CompletableDeferred<Unit>().also { fake.writeHold = it }
            fake.receipts += receipt(MacroReceipts.MOVED, left = listOf(breakfast[1]))
            log.placeNow()
            log.toggle(dinner)
            out.complete(Unit)
            assertEquals(setOf(breakfast[1], dinner.id), log.picked)
        }

    /** The second of two taps, with the first still out. */
    @Test
    fun oneIsOutAtATime() =
        runTest {
            val log = log()
            log.toggle(meal)
            log.switchIntent()
            val out = CompletableDeferred<Unit>().also { fake.writeHold = it }
            repeat(2) { fake.receipts += receipt(MacroReceipts.COPIED) }
            log.placeNow()
            log.placeNow()
            assertEquals(1, sent.size)
            out.complete(Unit)
            log.placeNow()
            assertEquals(2, sent.size)
        }

    /** By which the page knows the second of two taps, however quickly the first was answered: a copy changes nothing else there. */
    @Test
    fun eachIsCountedAsItsTapped() =
        runTest {
            val log = log()
            log.toggle(meal)
            log.switchIntent()
            val out = CompletableDeferred<Unit>().also { fake.writeHold = it }
            fake.receipts += receipt(MacroReceipts.COPIED)
            log.placeNow()
            assertEquals(1, log.state.value.placed, "Before there's an answer")
            log.placeNow()
            out.complete(Unit)
            assertEquals(1, log.state.value.placed, "The second tap was none")
            fake.receipts += BridgeResult.Failed(BridgeProblem.Storage)
            log.placeNow()
            assertEquals(2, log.state.value.placed)
        }

    @Test
    fun aMoveThatFailedKeepsItUntilItsTriedAgain() =
        runTest {
            val log = log()
            log.toggle(meal)
            fake.receipts += BridgeResult.Failed(BridgeProblem.Storage)
            log.placeNow()
            assertEquals(breakfast.toSet(), log.picked)
            fake.receipts += receipt(MacroReceipts.NOT_SAVED, canRetry = true)
            log.placeNow()
            assertEquals(breakfast.toSet(), log.picked)
            fake.receipts += receipt(MacroReceipts.MOVED)
            assertNotNull(assertNotNull(model.problem.first()).again)()
            assertEquals(MacroSelection(), log.selection)
        }

    @Test
    fun foodThatsGoneIsNoLongerPickedOut() =
        runTest {
            val log = log()
            log.toggle(meal)
            log.switchIntent()
            fake.receipts += receipt(MacroReceipts.TOO_LATE, canRetry = false)
            log.placeNow()
            assertEquals(MacroSelection(), log.selection)
        }

    @Test
    fun deletingItIsOneDelete() =
        runTest {
            val log = log()
            log.toggle(meal)
            fake.receipts += receipt(MacroReceipts.DELETED)
            log.deleteSelection()
            assertEquals(breakfast, (sent.single() as MacroFoodsRequest).ids)
            assertEquals(MacroSelection(), log.selection)
            log.deleteSelection()
            assertEquals(1, sent.size)
            assertNotEquals("", (sent.single() as MacroFoodsRequest).action)
        }
}
