package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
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
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * The week's food over a fake bridge: when its food is looked for, what a tap logs, and what "Not now" has the page do. When a page asks by
 * being shown is its reader's, which Plan's test holds (MacroPlanViewModelTest).
 */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroWeekFoodViewModelTest {
    private val fake = FakeMacroAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()
    private val store = KeptAway()
    private lateinit var model: MacroAppModel

    /** The store's writes, and those the card that's read now is from after. */
    private var written = 1L
    private var read = 1L

    @BeforeTest
    fun setMain() = Dispatchers.setMain(dispatcher)

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun status(revision: Long) =
        MacroAppStatus(onboarded = true, revision = revision, analysis = 1, today = "2026-12-14", supplements = false)

    private fun receipt(revision: Long) =
        BridgeResult.Ok(LogFixtures.DELETED.copy(kind = MacroReceipts.LOGGED, status = status(revision)))

    /** The card, up: a food is on it once it has been looked for. */
    private fun TestScope.shown(vararg receipts: BridgeResult<MacroReceipt>): MacroWeekFoodViewModel {
        fake.statusOf = { status(written) }
        fake.weekFoodOf = { if (it.search) found() else finding() }
        fake.receipts += receipts
        fake.settleAnswers += List(4) { BridgeResult.Ok(status(revision = 9)) }
        model = MacroAppModel(fake, { 7L }, MutableStateFlow("America/New_York"), {}, CoroutineScope(dispatcher), store)
        return MacroWeekFoodViewModel(model).also { card ->
            backgroundScope.launch(dispatcher) { card.state.collect {} }
        }
    }

    /** The card while its food is looked for, and with it. */
    private fun finding() = NutrientFixtures.FINDING.copy(revision = read)

    private fun found() = NutrientFixtures.LOW.copy(revision = read)

    private fun searches() = fake.weekFoodCalls.map { it.first.search }

    private fun logs() = fake.writes.map { it.first as MacroFixRequest }

    // Looking for the food

    @Test
    fun theCardComesAtOnceAndItsFoodAfterIt() =
        runTest {
            val hold = CompletableDeferred<Unit>().also { fake.searchHold = it }
            val card = shown()
            assertEquals(MacroWeekFoodState(finding(), problem = null), card.state.value)
            assertEquals(listOf(false, true), searches())
            hold.complete(Unit)
            assertEquals(MacroWeekFoodState(found(), problem = null), card.state.value)
        }

    @Test
    fun aFoodThatsKnownIsntLookedFor() =
        runTest {
            val card = shown()
            fake.weekFoodOf = { NutrientFixtures.SWAP }
            fake.weekFoodCalls.clear()
            model.refresh()
            written = 2
            model.refresh()
            assertEquals(NutrientFixtures.SWAP, card.state.value.food)
            assertEquals(listOf(false), searches())
        }

    /** The card stays up without its food, and Try again looks again. */
    @Test
    fun aSearchThatFailedIsTriedAgain() =
        runTest {
            fake.weekFoodAnswers +=
                listOf(BridgeResult.Ok(NutrientFixtures.FINDING), BridgeResult.Failed(BridgeProblem.Storage))
            val card = shown()
            assertEquals(MacroWeekFoodState(NutrientFixtures.FINDING, BridgeProblem.Storage), card.state.value)
            card.retry()
            assertEquals(MacroWeekFoodState(found(), problem = null), card.state.value)
        }

    /** The packaged foods have come, or gone again: the food may be another. Opened as they were, nothing is asked. */
    @Test
    fun otherListsHaveItLookedForAnew() =
        runTest {
            val card = shown()
            for ((other, asks) in listOf(true to listOf(false, true), false to emptyList())) {
                fake.weekFoodCalls.clear()
                fake.catalogAnswers +=
                    BridgeResult.Ok(ScanFixtures.catalogsOpened(foods = true, changed = other))
                val _ = model.openCatalogs()
                assertEquals(asks, searches())
            }
            assertEquals(MacroWeekFoodState(found(), problem = null), card.state.value)
        }

    /** What an older ask found isn't put over a newer card. */
    @Test
    fun aSearchThatsLateIsDropped() =
        runTest {
            val hold = CompletableDeferred<Unit>().also { fake.searchHold = it }
            val card = shown()
            fake.weekFoodOf = { NutrientFixtures.SWAP }
            written = 2
            model.refresh()
            hold.complete(Unit)
            assertEquals(NutrientFixtures.SWAP, card.state.value.food)
        }

    // Logging it

    @Test
    fun aDoubleTapLogsItOnce() =
        runTest {
            val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
            val card = shown(receipt(revision = 2))
            repeat(2) { card.log(NutrientFixtures.SEEDS) }
            assertTrue(card.state.value.holdsFix)
            hold.complete(Unit)
            assertEquals(listOf(NutrientFixtures.SEEDS.id), logs().map { it.id })
        }

    /** It's in, and the card can't be read after it. Then it is, and the same food offered again is another tap's. */
    @Test
    fun aFoodThatsLoggedIsOverOnceTheCardIsReadAgain() =
        runTest {
            val card = shown(receipt(revision = 2), receipt(revision = 4))
            fake.weekFoodAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            written = 2
            card.log(NutrientFixtures.SEEDS)
            assertEquals(BridgeProblem.Storage, card.state.value.problem)
            assertTrue(card.state.value.holdsFix, "Its button takes no tap, and says so")
            card.log(NutrientFixtures.SEEDS)
            assertEquals(1, logs().size, "The card is from before it")

            written = 3
            read = 3
            card.retry()
            assertFalse(card.state.value.holdsFix)
            model.refresh()
            card.log(NutrientFixtures.SEEDS)
            assertEquals(2, logs().distinct().size)
        }

    /** It's in, and the card that comes is still from before it. */
    @Test
    fun aFoodThatsLoggedHoldsTheFixUntilTheCardIsRead() =
        runTest {
            val card = shown(receipt(revision = 2))
            written = 2
            card.log(NutrientFixtures.SEEDS)
            assertNull(card.state.value.problem)
            assertTrue(card.state.value.holdsFix)
            written = 3
            read = 3
            model.refresh()
            assertFalse(card.state.value.holdsFix)
        }

    /** Something else was logged. No tap is on its way, so the button isn't seen to go off and on while the card is read. */
    @Test
    fun anotherWriteDoesntHoldTheFix() =
        runTest {
            val card = shown()
            written = 2
            model.refresh()
            assertFalse(card.state.value.holdsFix)
            card.log(NutrientFixtures.SEEDS)
            assertEquals(emptyList(), logs())
        }

    /** Something else was logged, and the card can't be read after it. A tap would do nothing, and the button says so. */
    @Test
    fun aCardFromBeforeAnotherWriteTakesNoTap() =
        runTest {
            val card = shown(receipt(revision = 3))
            fake.weekFoodAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            written = 2
            model.refresh()
            assertEquals(BridgeProblem.Storage, card.state.value.problem)
            assertTrue(card.state.value.holdsFix)
            card.log(NutrientFixtures.SEEDS)
            assertEquals(emptyList(), logs())

            read = 2
            card.retry()
            assertFalse(card.state.value.holdsFix)
            card.log(NutrientFixtures.SEEDS)
            assertEquals(1, logs().size)
        }

    /** As after the app was closed for room: Swift knows nothing of the food. Nothing is written by saying so, so nothing else asks. */
    @Test
    fun aFoodThatsTooLateHasTheCardReadAgain() =
        runTest {
            val late =
                LogFixtures.DELETED.copy(
                    kind = MacroReceipts.TOO_LATE,
                    canRetry = false,
                    undo = null,
                    status = status(1),
                )
            val card = shown(BridgeResult.Ok(late))
            fake.weekFoodCalls.clear()
            fake.weekFoodOf = { NutrientFixtures.SWAP }
            card.log(NutrientFixtures.SEEDS)
            assertEquals(listOf(false), searches())
            assertEquals(MacroWeekFoodState(NutrientFixtures.SWAP, problem = null), card.state.value)
        }

    @Test
    fun aFoodThatFailedIsTheSameOneAgainUntilItsLetGoOf() =
        runTest {
            val failed = BridgeResult.Failed(BridgeProblem.Storage)
            val card = shown(failed, failed, failed)
            repeat(2) { card.log(NutrientFixtures.SEEDS) }
            assertFalse(card.state.value.holdsFix)
            assertEquals(2 to 1, logs().size to logs().distinct().size)
            val problem = assertNotNull(model.problem.value)
            assertEquals(MacroTap(MacroDoing.SAVE, "Pumpkin seeds"), problem.tap)
            model.dismiss(problem)
            card.log(NutrientFixtures.SEEDS)
            assertEquals(2, logs().distinct().size)
        }

    // Not now

    private val away = NutrientFixtures.AWAY + MacroPutAway("magnesium", 1_797_512_400_000)

    @Test
    fun puttingAwayAsksTodayAgain() =
        runTest {
            store.kept = NutrientFixtures.AWAY
            val card = shown()
            assertEquals(listOf(NutrientFixtures.AWAY), fake.weekFoodCalls.map { it.first.hidden }.distinct())
            fake.weekFoodCalls.clear()
            fake.putAwayAnswers += BridgeResult.Ok(MacroPutAwayList(away))
            fake.weekFoodOf = { NutrientFixtures.SWAP }
            card.putAway(NutrientFixtures.LOW.fix!!)
            assertEquals(
                listOf(MacroPutAwayRequest("magnesium", NutrientFixtures.AWAY)),
                fake.putAwayCalls.map { it.first },
            )
            assertEquals(listOf(MacroWeekFoodRequest(away, search = false)), fake.weekFoodCalls.map { it.first })
            assertEquals(NutrientFixtures.SWAP, card.state.value.food)
            assertEquals(away, store.kept, "for the next launch")
        }

    /** The card is as it was, and the root says so until Try again gets through. */
    @Test
    fun puttingAwayThatFailedIsTriedAgain() =
        runTest {
            val card = shown()
            fake.putAwayAnswers +=
                listOf(BridgeResult.Failed(BridgeProblem.Unexpected), BridgeResult.Ok(MacroPutAwayList(away)))
            card.putAway(NutrientFixtures.LOW.fix!!)
            val problem = assertNotNull(model.problem.value)
            assertEquals("Couldn't put that away", ReceiptText.failed(problem, planShows = false, XmlStrings()))
            assertEquals(emptyList(), store.kept)
            model.tryAgain(problem)
            assertNull(model.problem.value)
            assertEquals(away, store.kept)
            assertEquals(away, model.putAway.value)
        }

    /** The second is sent with what the first came to, or it would bring that back. */
    @Test
    fun twoPutAwayAtOnceAreBothAway() =
        runTest {
            shown()
            val hold = CompletableDeferred<Unit>().also { fake.putAwayHold = it }
            fake.putAwayAnswers +=
                listOf(
                    BridgeResult.Ok(MacroPutAwayList(NutrientFixtures.AWAY)),
                    BridgeResult.Ok(MacroPutAwayList(away)),
                )
            launch(dispatcher) { model.putAway("sodium") }
            launch(dispatcher) { model.putAway("magnesium") }
            hold.complete(Unit)
            assertEquals(
                listOf(
                    MacroPutAwayRequest("sodium", emptyList()),
                    MacroPutAwayRequest("magnesium", NutrientFixtures.AWAY),
                ),
                fake.putAwayCalls.map { it.first },
            )
            assertEquals(away, store.kept)
        }

    /** A page with nothing on it that can be put away doesn't ask again. */
    @Test
    fun onlyWhatShowsLessForItAsksAgain() =
        runTest {
            shown()
            fake.nutrientsAnswers += BridgeResult.Ok(NutrientFixtures.ALL)
            val nutrients = MacroNutrientsViewModel(model)
            backgroundScope.launch(dispatcher) { nutrients.state.collect {} }
            assertEquals(MacroPageState(NutrientFixtures.ALL, null), nutrients.state.value)
            fake.putAwayAnswers += BridgeResult.Ok(MacroPutAwayList(away))
            model.putAway("magnesium")
            assertEquals(1, fake.nutrientsCalls.size)
        }
}

/** A phone's list, as this launch leaves it. */
private class KeptAway : PutAwayStore {
    var kept = emptyList<MacroPutAway>()

    override fun read() = kept

    override fun keep(hidden: List<MacroPutAway>) {
        kept = hidden
    }
}
