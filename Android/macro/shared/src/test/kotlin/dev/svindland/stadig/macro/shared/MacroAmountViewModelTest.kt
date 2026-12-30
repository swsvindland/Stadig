package dev.svindland.stadig.macro.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.ViewModelStore
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.setMain
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.test.fail

/** A food's amount over a fake bridge: what each key is sent with, what a save sends and when again, and what closes the sheet. */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroAmountViewModelTest {
    /** [fake], with amounts as the keys before make them: Swift's part, as far as these tests look at it. */
    private class Keypad(
        val fake: FakeMacroAppBridge,
    ) : MacroAppBridge by fake {
        /** The food as it's stored; null once it has gone. */
        var food: MacroAmount? = AmountFixtures.CUPS.amount

        /** Whether a food to log has only got other numbers, and what's set on it stays. Without, it hasn't got the unit any more. */
        var onlyNumbersChange = false

        /** While it's here every amount waits for it. */
        var hold: CompletableDeferred<Unit>? = null

        /** What the next one comes to, if it isn't an amount. */
        var fails: BridgeProblem? = null
        val asked = mutableListOf<MacroAmountRequest>()

        override suspend fun amount(
            request: MacroAmountRequest,
            nowMillis: Long,
            zoneId: String,
        ): BridgeResult<MacroAmountScreen> {
            asked += request
            hold?.await()
            fails?.let {
                fails = null
                return BridgeResult.Failed(it)
            }
            val food = food ?: return BridgeResult.Ok(MacroAmountScreen(null, letGo = false))
            val state = request.state ?: return BridgeResult.Ok(MacroAmountScreen(food, letGo = false))
            // As Swift does, whatever the key is.
            if (state.copy != food.state.copy && !onlyNumbersChange) {
                return BridgeResult.Ok(MacroAmountScreen(food, letGo = true))
            }
            val text = request.key?.let { state.after(it) } ?: state.text
            val now = food.state.copy(text = text, selected = request.key == null && state.selected)
            val amount = food.copy(state = now, shown = text, changed = text != food.state.text)
            return BridgeResult.Ok(MacroAmountScreen(amount, letGo = false))
        }

        private fun MacroAmountState.after(key: MacroAmountKey): String =
            when (key.kind) {
                MacroAmountKeys.DIGIT -> if (selected) key.value.orEmpty() else text + key.value
                else -> key.number?.toString() ?: text
            }
    }

    private val fake = FakeMacroAppBridge()
    private val keypad = Keypad(fake)
    private val dispatcher = UnconfinedTestDispatcher()
    private val store = ViewModelStore()
    private val model by lazy {
        fake.statusAnswers += BridgeResult.Ok(status(revision = 1))
        fake.settleAnswers += List(SETTLES) { BridgeResult.Ok(status(revision = 9)) }
        MacroAppModel(keypad, { NOW }, MutableStateFlow("Europe/Oslo"), {}, CoroutineScope(dispatcher))
    }

    /** As it opens: the amount selected, for the first key to replace. */
    private val opened =
        checkNotNull(
            AmountFixtures.CUPS.amount,
        ).let { it.copy(state = it.state.copy(selected = true), changed = false) }

    @BeforeTest
    fun setUp() {
        Dispatchers.setMain(dispatcher)
        keypad.food = opened
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun status(
        revision: Long,
        today: String = "2026-12-16",
    ) = MacroAppStatus(onboarded = true, revision = revision, analysis = 1, today = today, supplements = false)

    private fun receipt(
        kind: String,
        canRetry: Boolean? = null,
    ) = BridgeResult.Ok(
        LogFixtures.DELETED.copy(
            kind = kind,
            name = NAME,
            undo = null,
            canRetry = canRetry,
            status = status(revision = 2),
        ),
    )

    private val storage = BridgeResult.Failed(BridgeProblem.Storage)

    private fun viewModel(handle: SavedStateHandle = SavedStateHandle()): MacroAmountViewModel {
        val factory = viewModelFactory { initializer { MacroAmountViewModel(model, handle) } }
        return ViewModelProvider.create(store, factory)[handle.hashCode().toString(), MacroAmountViewModel::class]
    }

    /** With the amount of a food that's logged open. */
    private fun editing(handle: SavedStateHandle = SavedStateHandle()) = viewModel(handle).also { it.openLogged(ROW) }

    /** With the amount of a food to log open. */
    private fun adding(
        food: String = "usda:168878",
        name: String = NAME,
        toMillis: Long? = null,
    ) = viewModel().also { it.openFood(food, name, "search", day = null, toMillis) }

    private fun MacroAmountViewModel.type(digits: String) =
        digits.forEach { press(MacroAmountKeys.DIGIT, it.toString()) }

    private val MacroAmountViewModel.now get() = checkNotNull(state.value)
    private val MacroAmountViewModel.text get() = now.screen?.amount?.shown
    private val saves get() = fake.writes.map { it.first }.filterIsInstance<MacroAmountSave>()

    // MARK: Keys

    /** Two keys with the same on them aren't one pressed twice by mistake. */
    @Test
    fun theSameKeyTwiceIsTwoKeys() {
        val amount = editing()
        val hold = CompletableDeferred<Unit>().also { keypad.hold = it }
        amount.type("55")
        hold.complete(Unit)
        assertEquals("55", amount.text)
    }

    /** However slow Swift is: all four taps are made before it has answered the first. */
    @Test
    fun oneFiveNoughtAndSaveIs150() {
        val amount = editing()
        val hold = CompletableDeferred<Unit>().also { keypad.hold = it }
        fake.receipts += receipt(MacroReceipts.SAVED)
        amount.type("150")
        amount.save()
        assertTrue(amount.now.saving)
        assertEquals(emptyList(), saves)
        hold.complete(Unit)
        assertEquals(listOf("150"), saves.map { it.request.state?.text })
        assertNull(saves[0].request.key, "Each key has gone by itself")
        assertTrue(amount.now.done)
        assertEquals("150", amount.text, "It goes down as it was")
    }

    /** A finger along the ruler says a place for each pixel. Those it has left behind are nobody's to work out. */
    @Test
    fun onlyTheLastPlaceOnTheRulerWaits() {
        val amount = editing()
        val hold = CompletableDeferred<Unit>().also { keypad.hold = it }
        for (place in 1..20) amount.slide(place.toDouble())
        hold.complete(Unit)
        assertEquals(listOf(1.0, 20.0), keypad.asked.mapNotNull { it.key?.number })
        assertEquals("20.0", amount.text)
    }

    @Test
    fun aKeyThatFailsIsTheSheetsToSayAndGoesAgain() {
        val amount = editing()
        keypad.fails = BridgeProblem.Storage
        amount.type("7")
        val problem = assertNotNull(amount.now.problem)
        assertNull(problem.tap, "Nothing was to be saved")
        assertNull(model.problem.value, "The root is behind the sheet")
        amount.tryAgain(problem)
        assertEquals("7", amount.text)
        assertNull(amount.now.problem)
    }

    /** The sheet can't show a key that Swift never had, so none may be in what's saved, nor under the keys that come after. */
    @Test
    fun aKeyThatFailedIsLetGoWithWhatsSaidOfIt() {
        val amount = editing()
        keypad.fails = BridgeProblem.Storage
        amount.type("1")
        assertTrue(amount.now.waiting)
        assertEquals("1½", amount.text)
        assertFalse(amount.now.showsAllThatsSet)
        amount.dismiss(assertNotNull(amount.now.problem))
        assertFalse(amount.now.waiting)
        assertTrue(amount.now.showsAllThatsSet)
        amount.type("150")
        assertEquals("150", amount.text)
    }

    /** Eaten says it from the moment it's picked, whatever becomes of it on the way. */
    @Test
    fun aTimeThatCouldntBeReadStaysAsItsDismissed() {
        val amount = editing()
        keypad.fails = BridgeProblem.Storage
        amount.setTime(LATER)
        amount.dismiss(assertNotNull(amount.now.problem))
        assertEquals(LATER, amount.now.screen?.toMillis)
        fake.receipts += receipt(MacroReceipts.SAVED)
        amount.save()
        assertEquals(LATER, saves.single().toMillis)
    }

    @Test
    fun theKeysOfASaveThatCouldntGoAreLetGoWithIt() {
        val amount = editing()
        val hold = CompletableDeferred<Unit>().also { keypad.hold = it }
        keypad.fails = BridgeProblem.Storage
        amount.type("150")
        amount.save()
        hold.complete(Unit)
        assertTrue(amount.now.waiting)
        amount.dismiss(assertNotNull(amount.now.problem))
        assertFalse(amount.now.waiting)
        fake.receipts += receipt(MacroReceipts.SAVED)
        amount.type("200")
        amount.save()
        assertEquals(listOf("200"), saves.map { it.request.state?.text })
    }

    /** By then the next key has sent it again, and both will show. */
    @Test
    fun whatsOnItsWayAgainIsntLetGo() {
        val amount = editing()
        keypad.fails = BridgeProblem.Storage
        amount.type("5")
        val hold = CompletableDeferred<Unit>().also { keypad.hold = it }
        amount.type("6")
        amount.dismiss(assertNotNull(amount.now.problem))
        hold.complete(Unit)
        assertEquals("56", amount.text)
    }

    @Test
    fun aSheetThatCouldntOpenSaysSo() {
        keypad.fails = BridgeProblem.Storage
        val amount = editing()
        assertNull(amount.now.screen)
        assertNull(model.problem.value)
        amount.tryAgain(assertNotNull(amount.now.problem))
        assertEquals(opened, amount.now.screen?.amount)
    }

    /** The second tap of a double one is on the sheet that's opening. */
    @Test
    fun oneSheetIsOpenAtATime() {
        val amount = editing()
        amount.openLogged(ROW.copy(id = "another"))
        amount.openFood("usda:1", "Rice", "search", day = null, toMillis = null)
        assertEquals(ROW.id, amount.sheet.value?.entry)
        assertEquals(1, keypad.asked.size)
    }

    // MARK: Saving

    @Test
    fun aDoubleTapOnAddLogsOnce() {
        val amount = adding()
        val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
        fake.receipts += receipt(MacroReceipts.LOGGED)
        amount.save()
        amount.save()
        hold.complete(Unit)
        amount.save()
        assertEquals(1, saves.size)
        assertEquals("usda:168878", saves[0].request.food)
        assertEquals("search", saves[0].source)
        assertEquals(
            MacroReceipts.LOGGED,
            model.news.value
                ?.receipt
                ?.kind,
        )
    }

    /** What's changed after an answer was lost would be lost with it, if the second tap were the first one again. */
    @Test
    fun savedAgainWithOtherNumbersIsStillOneFood() {
        val amount = adding()
        fake.receipts += listOf(storage, receipt(MacroReceipts.LOGGED))
        amount.save()
        assertFalse(amount.now.done)
        assertEquals(MacroTap(MacroDoing.SAVE, NAME), amount.now.problem?.tap)
        assertNull(model.problem.value)
        amount.type("3")
        amount.save()
        assertEquals(listOf("1½", "3"), saves.map { it.request.state?.text })
        assertNotEquals(saves[0].action, saves[1].action)
        assertEquals(saves[0].record, assertNotNull(saves[1].record))
        assertTrue(amount.now.done)
        amount.close()
        assertNull(model.problem.value)
    }

    /** What [change] sets while a save or a delete is out is neither shown nor sent, then or once that has failed. */
    private fun isntTakenMeanwhile(change: MacroAmountViewModel.() -> Unit) {
        for (finish in listOf(MacroAmountViewModel::save, MacroAmountViewModel::delete)) {
            val amount = editing()
            val before = amount.now.screen
            val asked = keypad.asked.size
            val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
            fake.receipts += storage
            finish(amount)
            amount.change()
            assertEquals(before, amount.now.screen, "It isn't in what's on its way")
            hold.complete(Unit)
            assertEquals(before, amount.now.screen)
            assertEquals(asked, keypad.asked.size)
            assertFalse(amount.now.waiting)
        }
    }

    @Test
    fun aKeyDuringASaveIsntTaken() = isntTakenMeanwhile { type("7") }

    @Test
    fun aPlaceOnTheRulerDuringASaveIsntTaken() = isntTakenMeanwhile { slide(20.0) }

    @Test
    fun aTimeDuringASaveIsntTaken() = isntTakenMeanwhile { setTime(LATER) }

    @Test
    fun keysCountAgainOnceASaveHasFailed() {
        val amount = editing()
        val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
        fake.receipts += listOf(storage, receipt(MacroReceipts.SAVED))
        amount.save()
        amount.type("7")
        hold.complete(Unit)
        assertEquals(MacroTap(MacroDoing.SAVE, ROW.fullName), amount.now.problem?.tap)
        amount.type("4")
        assertEquals("4", amount.text)
        amount.save()
        assertEquals(listOf("1½", "4"), saves.map { it.request.state?.text })
        assertTrue(amount.now.done)
    }

    /** On the sheet it's another tap on Save, with what's there by then. */
    @Test
    fun tryAgainSavesWhatTheSheetHas() {
        val amount = editing()
        fake.receipts += listOf(storage, receipt(MacroReceipts.SAVED))
        amount.save()
        amount.type("4")
        amount.tryAgain(assertNotNull(amount.now.problem))
        assertEquals("4", saves[1].request.state?.text)
        assertNotEquals(saves[0].action, saves[1].action)
        assertTrue(amount.now.done)
    }

    /** The sheet doesn't show the key yet, so what it would save nobody has seen. */
    @Test
    fun tryAgainWithAKeyOnItsWayLeavesSavingToSave() {
        val amount = editing()
        fake.receipts += listOf(storage, receipt(MacroReceipts.SAVED))
        amount.save()
        val hold = CompletableDeferred<Unit>().also { keypad.hold = it }
        amount.type("4")
        amount.tryAgain(assertNotNull(amount.now.problem))
        hold.complete(Unit)
        assertEquals(1, saves.size)
        assertEquals("4", amount.text)
        amount.tryAgain(assertNotNull(amount.now.problem, "It's still not saved"))
        assertEquals(listOf("1½", "4"), saves.map { it.request.state?.text })
    }

    /** What's said is the save, and what failed is the key before it. */
    @Test
    fun tryAgainSendsTheKeyThatFailedBeforeASave() {
        val amount = editing()
        val hold = CompletableDeferred<Unit>().also { keypad.hold = it }
        keypad.fails = BridgeProblem.Storage
        amount.type("4")
        amount.save()
        hold.complete(Unit)
        assertFalse(amount.now.showsAllThatsSet)
        amount.tryAgain(assertNotNull(amount.now.problem))
        assertEquals("4", amount.text)
        assertTrue(amount.now.showsAllThatsSet)
        assertTrue(saves.isEmpty())
        fake.receipts += receipt(MacroReceipts.SAVED)
        amount.save()
        assertEquals(
            "4",
            saves
                .single()
                .request.state
                ?.text,
        )
    }

    /** It stores nothing, so there's nothing to see first. */
    @Test
    fun aDeleteTriedAgainGoesWithAKeyOnItsWay() {
        val amount = editing()
        fake.receipts += listOf(storage, receipt(MacroReceipts.DELETED))
        amount.delete()
        val hold = CompletableDeferred<Unit>().also { keypad.hold = it }
        amount.type("4")
        amount.tryAgain(assertNotNull(amount.now.problem))
        hold.complete(Unit)
        assertTrue(amount.now.done)
    }

    /** As with nothing said: 1, 5, 0 and Save is 150 however slow Swift is. */
    @Test
    fun saveTakesATapWithAKeyOnItsWayAfterOneThatFailed() {
        val amount = editing()
        fake.receipts += listOf(storage, receipt(MacroReceipts.SAVED))
        amount.save()
        val hold = CompletableDeferred<Unit>().also { keypad.hold = it }
        amount.type("4")
        assertNotNull(amount.now.problem)
        assertTrue(amount.now.showsAllThatsSet)
        amount.save()
        hold.complete(Unit)
        assertEquals(listOf("1½", "4"), saves.map { it.request.state?.text })
        assertTrue(amount.now.done)
    }

    /** A Save of 7 whose sheet was closed fails after the key 4 did in the sheet opened since, with Save pressed on it. */
    private fun withAnOlderSaveFailingLast(): MacroAmountViewModel {
        val amount = editing()
        val older = CompletableDeferred<Unit>().also { keypad.hold = it }
        amount.type("7")
        amount.save()
        amount.close()
        keypad.hold = null
        amount.openLogged(ROW)
        val newer = CompletableDeferred<Unit>().also { keypad.hold = it }
        amount.type("4")
        amount.save()
        keypad.fails = BridgeProblem.Storage
        newer.complete(Unit)
        keypad.hold = null
        fake.receipts += listOf(storage, receipt(MacroReceipts.SAVED))
        older.complete(Unit)
        assertEquals(listOf("7"), saves.map { it.request.state?.text })
        assertFalse(amount.now.showsAllThatsSet)
        assertNull(model.problem.value, "The root is behind the sheet")
        return amount
    }

    /** The older one's failure takes the place of this one's, and the root says neither while this is open. */
    @Test
    fun anOlderSheetsSaveThatFailsAfterThisOnesIsSaidHere() {
        val amount = withAnOlderSaveFailingLast()
        amount.tryAgain(assertNotNull(amount.now.problem, "Save is off, and it says why"))
        assertEquals("4", amount.text)
        assertTrue(amount.now.showsAllThatsSet)
        assertEquals(1, saves.size)
        amount.tryAgain(assertNotNull(amount.now.problem, "It's still not saved"))
        assertEquals(
            listOf("7", "4"),
            saves.map { it.request.state?.text },
            "What this sheet shows, and not the older one's",
        )
        assertTrue(amount.now.done)
    }

    /** That lets go of both: the older amount is never sent, and Save is back for this one's. */
    @Test
    fun anOlderSheetsFailureThatsDismissedHereGivesSaveBack() {
        val amount = withAnOlderSaveFailingLast()
        amount.dismiss(assertNotNull(amount.now.problem))
        assertNull(amount.now.problem)
        assertTrue(amount.now.showsAllThatsSet)
        amount.save()
        assertTrue(amount.now.done)
        assertEquals(2, saves.size)
        assertNull(model.problem.value)
    }

    /** Once it has gone, it's the very same save: Swift knows it by its action if it was in after all. */
    @Test
    fun aSheetThatHasGoneSendsTheSameSaveAgain() {
        val amount = adding()
        fake.receipts += listOf(storage, storage, receipt(MacroReceipts.LOGGED))
        amount.save()
        amount.close()
        repeat(2) {
            val problem = assertNotNull(model.problem.value)
            assertEquals(MacroTap(MacroDoing.SAVE, NAME), problem.tap)
            model.tryAgain(problem)
        }
        assertEquals(listOf(saves[0], saves[0], saves[0]), saves)
        assertNull(model.problem.value)
        assertEquals(
            MacroReceipts.LOGGED,
            model.news.value
                ?.receipt
                ?.kind,
        )
    }

    /** With one id for all, the older food's Try again would be answered with the newer one's receipt, and it would be lost. */
    @Test
    fun anOlderSheetsSaveHasItsOwnAction() {
        val amount = adding("usda:1", "Rice")
        fake.receipts += listOf(storage, storage, receipt(MacroReceipts.LOGGED), receipt(MacroReceipts.LOGGED))
        amount.save()
        amount.close()
        amount.openFood("usda:2", "Oats", "search", day = null, toMillis = null)
        amount.save()
        amount.close()
        repeat(2) { model.tryAgain(assertNotNull(model.problem.value)) }
        assertEquals(listOf(saves[0], saves[1], saves[1], saves[0]), saves)
        assertEquals(4, saves.size)
    }

    /** By Add, and by trying that again once the sheet has gone: whoever opened it has something to do then. Not by one that failed. */
    @Test
    fun whoeverOpenedItIsToldOnceItsIn() {
        val amount = viewModel()
        var told = 0
        fake.receipts += listOf(storage, receipt(MacroReceipts.LOGGED), receipt(MacroReceipts.LOGGED))
        amount.openFood("usda:1", "Rice", "search", day = null, toMillis = null) { told += 1 }
        amount.save()
        amount.close()
        assertEquals(0, told)
        model.tryAgain(assertNotNull(model.problem.value))
        assertEquals(1, told)
        amount.openFood("usda:2", "Oats", "search", day = null, toMillis = null) { told += 10 }
        amount.save()
        assertEquals(11, told)
    }

    /** Both openings are for the same food at the same time, so once it's in there's nothing left to try again: that would log another. */
    @Test
    fun theSameFoodAddedAgainEndsWhatFailed() {
        val amount = adding()
        fake.receipts += listOf(storage, receipt(MacroReceipts.LOGGED))
        amount.save()
        amount.close()
        assertNotNull(model.problem.value)
        amount.openFood("usda:168878", NAME, "search", day = null, toMillis = null)
        assertNull(amount.now.problem, "It's not of this opening")
        assertNull(model.problem.value, "The root would say it over the same food")
        amount.save()
        amount.close()
        assertNull(model.problem.value)
        assertNotEquals(saves[0].record, saves[1].record)
    }

    @Test
    fun theSameFoodAtAnotherTimeIsAnother() {
        val amount = adding()
        fake.receipts += listOf(storage, receipt(MacroReceipts.LOGGED))
        amount.save()
        amount.close()
        amount.openFood("usda:168878", NAME, "search", day = null, toMillis = LATER)
        amount.save()
        amount.close()
        assertEquals(LATER, saves[1].toMillis)
        assertNotNull(model.problem.value)
    }

    /**
     * Midnight takes the logger it was opened from to today, and drops the time that was picked there. Either can be the only one that's
     * another. What's keyed stays.
     */
    @Test
    fun aFoodIsLoggedWhereItsPageLogsByThen() {
        val amount = viewModel()
        amount.openFood("usda:168878", NAME, "search", day = "2026-12-14", LATER)
        amount.type("150")
        val keyed = amount.now.screen?.amount
        amount.logAt("2026-12-14", LATER)
        val asked = keypad.asked.size
        amount.logAt(day = null, LATER)
        assertEquals(asked + 1, keypad.asked.size, "The first was no change, and the day alone is one")
        amount.logAt(day = null, toMillis = null)
        assertEquals(asked + 2, keypad.asked.size, "So is the time")
        assertEquals(keyed, amount.now.screen?.amount)
        fake.receipts += receipt(MacroReceipts.LOGGED)
        amount.save()
        assertNull(saves.single().day)
        assertNull(saves.single().toMillis)
    }

    /** The day and the time of a food that's logged are its own. */
    @Test
    fun aFoodThatsLoggedStaysWhereItIs() {
        val amount = editing()
        val asked = keypad.asked.size
        amount.logAt("2026-12-14", LATER)
        assertEquals(asked, keypad.asked.size)
        fake.receipts += receipt(MacroReceipts.SAVED)
        amount.save()
        assertNull(saves.single().day)
        assertNull(saves.single().toMillis)
    }

    /** Without a day it's for today, by its date: what couldn't be logged before midnight isn't put right by a food logged after it. */
    @Test
    fun theSameFoodTomorrowIsAnother() {
        val amount = adding()
        fake.receipts += listOf(storage, receipt(MacroReceipts.LOGGED))
        amount.save()
        amount.close()
        fake.statusAnswers += BridgeResult.Ok(status(revision = 1, today = "2026-12-17"))
        model.refresh()
        amount.openFood("usda:168878", NAME, "search", day = null, toMillis = null)
        amount.save()
        amount.close()
        assertEquals(2, saves.size)
        assertNotNull(model.problem.value)
    }

    /** Midnight comes with the food's sheet open. What it can't log then is the new day's, and so it's put right by the same food on that day. */
    @Test
    fun aFoodThatsOpenOverMidnightIsTheNewDays() {
        val amount = adding()
        moves(revision = 1, today = "2026-12-17")
        fake.receipts += listOf(storage, receipt(MacroReceipts.LOGGED))
        amount.save()
        assertNotNull(amount.now.problem)
        amount.close()
        assertNotNull(model.problem.value)
        amount.openFood("usda:168878", NAME, "search", day = null, toMillis = null)
        assertNull(model.problem.value, "It's this sheet's to say, or to put right")
        amount.save()
        amount.close()
        assertEquals(2, saves.size)
        assertNull(model.problem.value, "There's nothing left to try again: that would log another")
    }

    /** So is one that the page has taken from another day to today, where the same food is opened next. */
    @Test
    fun aFoodItsPageTookToTodayIsTodays() {
        val amount = viewModel()
        amount.openFood("usda:168878", NAME, "search", day = "2026-12-14", LATER)
        amount.logAt(day = null, toMillis = null)
        fake.receipts += listOf(storage, receipt(MacroReceipts.LOGGED))
        amount.save()
        amount.close()
        amount.openFood("usda:168878", NAME, "search", day = null, toMillis = null)
        amount.save()
        amount.close()
        assertEquals(2, saves.size)
        assertNull(model.problem.value)
    }

    /** Try again on the sheet is another Add, and so the new day's too. What failed on the day before is over with it, and not said twice. */
    @Test
    fun whatsTriedAgainOnTheSheetAfterMidnightIsTheNewDays() {
        val amount = adding()
        fake.receipts += listOf(storage, storage, receipt(MacroReceipts.LOGGED))
        amount.save()
        moves(revision = 1, today = "2026-12-17")
        val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
        amount.tryAgain(checkNotNull(amount.now.problem))
        assertNull(model.problem.value, "It's the sheet's to say for as long as that's open")
        hold.complete(Unit)
        amount.close()
        assertNotNull(model.problem.value)
        amount.openFood("usda:168878", NAME, "search", day = null, toMillis = null)
        amount.save()
        amount.close()
        assertEquals(3, saves.size)
        assertNull(model.problem.value)
    }

    @Test
    fun whatsDismissedIsNeverSent() {
        val amount = adding()
        fake.receipts += storage
        amount.save()
        amount.dismiss(assertNotNull(amount.now.problem))
        assertNull(amount.now.problem)
        assertFalse(amount.now.saving)
        amount.close()
        assertNull(model.problem.value)
        assertEquals(1, saves.size)
    }

    /** Its button would do nothing, for good. */
    @Test
    fun whatNobodyCanTryAgainIsOver() {
        val amount = adding()
        fake.receipts += storage
        amount.save()
        amount.close()
        assertNotNull(model.problem.value)
        store.clear()
        assertNull(model.problem.value)
    }

    /** The store passed it over, and would again. */
    @Test
    fun whatIsntSavedLeavesTheSheetWithNothingToTryAgain() {
        val amount = editing()
        fake.receipts += receipt(MacroReceipts.NOT_SAVED, canRetry = false)
        amount.save()
        val problem = assertNotNull(amount.now.problem)
        assertEquals(MacroReceipts.NOT_SAVED, (problem.refusal as MacroReceipt).kind)
        assertNull(problem.again)
        assertFalse(amount.now.done)
        assertFalse(amount.now.saving)
    }

    // MARK: Its time, and Delete

    /** Food planned: iOS has no latest time either. */
    @Test
    fun eatenLaterTodayIsAllowed() {
        val amount = editing()
        fake.receipts += receipt(MacroReceipts.SAVED)
        amount.setTime(LATER)
        assertEquals(LATER, amount.now.screen?.toMillis)
        amount.type("2")
        amount.save()
        assertEquals(LATER, saves[0].toMillis)
        assertEquals(ROW.id, saves[0].request.entry)
        assertNull(saves[0].record)
        assertNull(saves[0].source)
    }

    @Test
    fun aTimeThatWasntPickedIsTheFoodsOwn() {
        val amount = editing()
        fake.receipts += receipt(MacroReceipts.SAVED)
        amount.save()
        assertNull(saves[0].toMillis)
    }

    @Test
    fun deletedTwiceIsOnce() {
        val amount = editing()
        val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
        fake.receipts += receipt(MacroReceipts.DELETED)
        amount.delete()
        amount.delete()
        amount.save()
        hold.complete(Unit)
        assertEquals(listOf(listOf(ROW.id)), fake.writes.map { (it.first as MacroFoodsRequest).ids })
        assertTrue(amount.now.done)
        assertEquals(
            MacroReceipts.DELETED,
            model.news.value
                ?.receipt
                ?.kind,
        )
    }

    @Test
    fun aDeleteThatFailsIsSaidAsOne() {
        val amount = editing()
        fake.receipts += storage
        amount.delete()
        assertEquals(MacroTap(MacroDoing.DELETE, ROW.fullName), amount.now.problem?.tap)
        assertFalse(amount.now.done)
    }

    /** A save is on its way when Delete is tapped as well. That does nothing, and what fails is said as the save it was. */
    @Test
    fun aDeleteOverASaveIsNothing() {
        val amount = editing()
        val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
        fake.receipts += storage
        amount.save()
        amount.delete()
        hold.complete(Unit)
        assertEquals(1, fake.writes.size)
        assertEquals(MacroTap(MacroDoing.SAVE, ROW.fullName), amount.now.problem?.tap)
    }

    @Test
    fun aFoodToLogHasNoDelete() {
        adding().delete()
        assertEquals(emptyList(), fake.writes)
    }

    // MARK: Taken elsewhere

    /** What's set on it is saved first, once however often it's pressed, since the food goes as it stands on the sheet. */
    @Test
    fun aFoodIsTakenWithWhatWasSetOnIt() {
        val amount = editing()
        val taken = mutableListOf<String>()
        amount.type("15")
        val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
        fake.receipts += receipt(MacroReceipts.SAVED)
        amount.take(taken::add)
        amount.take(taken::add)
        assertEquals(emptyList(), taken)
        hold.complete(Unit)
        assertEquals(
            "15",
            saves
                .single()
                .request.state
                ?.text,
        )
        assertEquals(listOf(ROW.id), taken)
        assertTrue(amount.now.done)
    }

    @Test
    fun aFoodWithNothingSetOnItIsOnlyTaken() {
        val amount = editing()
        val taken = mutableListOf<String>()
        amount.take(taken::add)
        assertEquals(listOf(ROW.id), taken)
        assertEquals(emptyList(), fake.writes)
        assertTrue(amount.now.done)
        amount.close()
        amount.openLogged(ROW)
        amount.setTime(LATER)
        fake.receipts += receipt(MacroReceipts.SAVED)
        amount.take(taken::add)
        assertEquals(LATER, saves.single().toMillis, "Its time is a change as well")
        assertEquals(2, taken.size)
    }

    /** It stays on the sheet, which says so, and Try again there is of the same tap. */
    @Test
    fun aFoodThatCouldntBeSavedIsntTaken() {
        val amount = editing()
        val taken = mutableListOf<String>()
        amount.type("15")
        fake.receipts += listOf(storage, receipt(MacroReceipts.SAVED))
        amount.take(taken::add)
        val problem = assertNotNull(amount.now.problem)
        assertEquals(MacroTap(MacroDoing.SAVE, ROW.fullName), problem.tap)
        assertFalse(amount.now.done)
        assertEquals(emptyList(), taken)
        amount.tryAgain(problem)
        assertEquals(listOf(ROW.id), taken)
        assertTrue(amount.now.done)
    }

    /** The person has gone on: foods picked out under what they're doing by now would be a surprise. */
    @Test
    fun aSheetThatHasGoneOnlySaves() {
        val amount = editing()
        val taken = mutableListOf<String>()
        amount.type("15")
        fake.receipts += listOf(storage, receipt(MacroReceipts.SAVED))
        amount.take(taken::add)
        amount.close()
        model.tryAgain(assertNotNull(model.problem.value))
        assertEquals(2, saves.size)
        assertNull(model.problem.value)
        assertEquals(emptyList(), taken)
    }

    /** It's shown as it is now, and what was meant for it as it was isn't done to it. */
    @Test
    fun aFoodThatHasChangedIsntTaken() {
        val amount = editing()
        val taken = mutableListOf<String>()
        amount.type("15")
        keypad.food = changed
        fake.receipts += receipt(MacroReceipts.TOO_LATE, canRetry = false)
        amount.take(taken::add)
        assertTrue(amount.now.screen!!.hasChanged)
        assertEquals(emptyList(), taken)
    }

    @Test
    fun aFoodToLogIsntTaken() {
        val taken = mutableListOf<String>()
        adding().take(taken::add)
        assertEquals(emptyList(), taken)
        assertEquals(emptyList(), fake.writes)
    }

    // MARK: Of a saved meal

    private val replaced get() = fake.writes.map { it.first as MacroMealChange }

    @Test
    fun aMealsFoodIsSavedInTheMeal() {
        val amount = viewModel().also { it.openInMeal(ROW, MEAL) }
        assertEquals(MacroAmountRequest(ROW.id, food = null, MEAL, state = null, key = null), keypad.asked.single())
        amount.type("15")
        assertEquals(setOf<String?>(MEAL), keypad.asked.map { it.meal }.toSet())
        // Both are the meal's page's, or nobody's.
        amount.delete()
        amount.take { fail("A meal's food isn't taken elsewhere") }
        fake.receipts += listOf(storage, receipt(MacroReceipts.SAVED))
        amount.save()
        val change = replaced.single()
        assertEquals(MacroMealChanges.REPLACE to MEAL, change.kind to change.meal)
        assertEquals(ROW.id to MEAL, change.amount?.entry to change.amount?.meal)
        assertEquals("15", change.amount?.state?.text)
        amount.tryAgain(assertNotNull(amount.now.problem))
        assertNotEquals(replaced[0].action, replaced[1].action)
        assertTrue(amount.now.done)
    }

    /** Someone else's change to it is shown as with one that's logged, by the meal's own food. */
    @Test
    fun aMealsFoodThatHasChangedIsShownAsItIs() {
        val amount = viewModel().also { it.openInMeal(ROW, MEAL) }
        amount.type("15")
        keypad.food = changed
        fake.receipts += receipt(MacroReceipts.TOO_LATE, canRetry = false)
        amount.save()
        assertTrue(amount.now.screen!!.hasChanged)
        assertEquals("2", amount.text)
        assertEquals(MEAL, keypad.asked.last().meal)
    }

    /** The two can have the same id, and saving one doesn't put the other right. */
    @Test
    fun aMealsFoodIsntTheOneThatsLogged() {
        val amount = viewModel().also { it.openInMeal(ROW, MEAL) }
        fake.receipts += listOf(storage, receipt(MacroReceipts.SAVED), receipt(MacroReceipts.SAVED))
        amount.save()
        amount.close()
        amount.openLogged(ROW)
        amount.save()
        amount.close()
        assertNotNull(model.problem.value)
        amount.openInMeal(ROW, MEAL)
        amount.save()
        assertNull(model.problem.value)
    }

    // MARK: What happens behind it

    private fun moves(
        revision: Long,
        today: String = "2026-12-16",
    ) {
        fake.statusAnswers += BridgeResult.Ok(status(revision, today))
        model.refresh()
    }

    /** As on iOS, and nothing is said of it: the person took it back themselves. */
    @Test
    fun anUndoneFoodClosesItsSheet() {
        val amount = editing()
        keypad.food = null
        moves(revision = 3)
        assertTrue(amount.now.done)
        assertEquals(opened, amount.now.screen?.amount, "It goes down as it was")
        assertNull(model.problem.value)
        amount.close()
        assertNull(amount.sheet.value)
    }

    @Test
    fun whatMovesBehindItIsAskedForWithWhatsTyped() {
        val amount = editing()
        amount.type("2")
        keypad.food = opened.copy(brand = "Another")
        moves(revision = 3)
        assertEquals(
            "Another",
            amount.now.screen
                ?.amount
                ?.brand,
        )
        moves(revision = 3, today = "2026-12-17")
        assertEquals("2", amount.text)
        assertEquals(4, keypad.asked.size)
    }

    /** [opened], since something else has changed it. */
    private val changed = opened.copy(shown = "2", state = opened.state.copy(text = "2", copy = "newer"))

    /** The amount jumps from what was typed to what the food has now, and it has to say why. */
    @Test
    fun aFoodThatChangesBehindItSaysSoAtOnce() {
        val amount = editing()
        amount.type("9")
        amount.setTime(LATER)
        keypad.food = changed
        moves(revision = 3)
        assertTrue(amount.now.screen!!.hasChanged)
        assertEquals("2", amount.text)
        assertNull(amount.now.screen?.toMillis)
        assertNull(amount.now.problem)
        amount.type("3")
        assertFalse(amount.now.screen!!.hasChanged)
        assertEquals("3", amount.text)
    }

    /** Nothing's lost, so there's nothing to say: "your change wasn't saved" would be of one nobody made. */
    @Test
    fun anUntouchedSheetOnlyShowsWhatsThereNow() {
        val amount = editing()
        keypad.food = changed
        moves(revision = 3)
        assertEquals("2", amount.text)
        assertFalse(amount.now.screen!!.hasChanged)
    }

    /** They were for the food as it was: none of them clears the words nobody has read yet, and the Save isn't of what's there now. */
    @Test
    fun whatsPressedBeforeItsSaidIsLetGo() {
        val amount = editing()
        keypad.food = changed
        val hold = CompletableDeferred<Unit>().also { keypad.hold = it }
        moves(revision = 3)
        amount.type("5")
        amount.setTime(LATER)
        amount.save()
        assertTrue(amount.now.saving)
        hold.complete(Unit)
        assertTrue(amount.now.screen!!.hasChanged)
        assertEquals("2", amount.text)
        assertNull(amount.now.screen?.toMillis)
        assertFalse(amount.now.saving)
        assertEquals(emptyList(), saves)
    }

    /** A food to log can go too, from the catalog's units. The time it was opened for isn't the sheet's to lose. */
    @Test
    fun theTimeItOpenedForStays() {
        val amount = adding(toMillis = LATER)
        amount.type("9")
        keypad.food = changed
        moves(revision = 3)
        assertTrue(amount.now.screen!!.hasChanged)
        assertEquals(LATER, amount.now.screen?.toMillis)
    }

    /** Nor are the day and the time that midnight took it to since: those it was opened for would be yesterday's again. */
    @Test
    fun theDayItsOnByThenStays() {
        val amount = viewModel()
        amount.openFood("usda:168878", NAME, "search", day = "2026-12-14", LATER)
        amount.logAt(day = null, toMillis = null)
        keypad.food = changed
        moves(revision = 3)
        assertEquals("2", amount.text)
        assertFalse(amount.now.screen!!.hasChanged, "Nothing that was set here is lost")
        assertNull(amount.now.screen?.day)
        assertNull(amount.now.screen?.toMillis)
    }

    /** Midnight comes while the food is being read, and Swift lets go of it as it was: the new day waits behind that read, and isn't lost. */
    @Test
    fun aDayThatWaitsBehindWhatsLetGoOfStays() {
        val amount = viewModel()
        amount.openFood("usda:168878", NAME, "search", day = "2026-12-14", LATER)
        val hold = CompletableDeferred<Unit>().also { keypad.hold = it }
        moves(revision = 3)
        amount.logAt(day = null, toMillis = null)
        keypad.food = changed
        hold.complete(Unit)
        assertEquals("2", amount.text)
        assertNull(amount.now.screen?.day)
        assertNull(amount.now.screen?.toMillis)
        fake.receipts += receipt(MacroReceipts.LOGGED)
        amount.save()
        assertEquals(listOf<String?>(null), saves.map { it.day })
        assertEquals(listOf<Long?>(null), saves.map { it.toMillis })
    }

    /** By a save that comes too late as well. */
    @Test
    fun aSaveThatsTooLateStaysOnItsDay() {
        val amount = viewModel()
        amount.openFood("usda:168878", NAME, "search", day = "2026-12-14", LATER)
        amount.type("9")
        amount.logAt(day = null, toMillis = null)
        keypad.food = changed
        fake.receipts += listOf(receipt(MacroReceipts.TOO_LATE, canRetry = false), receipt(MacroReceipts.LOGGED))
        amount.save()
        assertTrue(amount.now.screen!!.hasChanged)
        amount.save()
        assertEquals(listOf(null, null), saves.map { it.day })
        assertEquals(listOf(null, null), saves.map { it.toMillis })
        assertTrue(amount.now.done)
    }

    /** A food to log at other numbers than the sheet said: how much of it stays as it was set, and one more tap logs what's shown then. */
    @Test
    fun whatsSetOnAFoodToLogStaysAtItsNewNumbers() {
        val amount = adding()
        amount.type("9")
        keypad.food = changed
        keypad.onlyNumbersChange = true
        fake.receipts += listOf(receipt(MacroReceipts.TOO_LATE, canRetry = false), receipt(MacroReceipts.LOGGED))
        amount.save()
        assertTrue(amount.now.screen!!.hasChanged)
        assertEquals("9", amount.text)
        assertFalse(amount.now.done)
        amount.save()
        assertEquals(listOf("9", "9"), saves.map { it.request.state?.text })
        assertEquals(listOf(opened.state.copy, "newer"), saves.map { it.request.state?.copy })
        assertTrue(amount.now.done)
    }

    /** It moved twice, and the second time is still asked about. */
    @Test
    fun whatMovesAgainIsAskedForAgain() {
        val amount = editing()
        amount.type("9")
        keypad.food = changed
        val hold = CompletableDeferred<Unit>().also { keypad.hold = it }
        moves(revision = 3)
        amount.type("5")
        moves(revision = 3, today = "2026-12-17")
        val asked = keypad.asked.size
        hold.complete(Unit)
        assertEquals(asked + 1, keypad.asked.size)
        assertNull(keypad.asked.last().key)
        assertTrue(amount.now.screen!!.hasChanged, "It hasn't been read yet")
        assertFalse(amount.now.waiting)
    }

    @Test
    fun aKeyBehindASaveThatsTooLateIsLetGo() {
        val amount = editing()
        val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
        fake.receipts += receipt(MacroReceipts.TOO_LATE, canRetry = false)
        amount.save()
        amount.type("7")
        keypad.food = changed
        hold.complete(Unit)
        assertTrue(amount.now.screen!!.hasChanged)
        assertEquals("2", amount.text)
        assertFalse(amount.now.waiting)
    }

    /** What was set on it is of the food as it was. It's shown as it is now, and Save is of that. */
    @Test
    fun aFoodThatHasChangedIsShownAsItIs() {
        val amount = editing()
        amount.type("9")
        amount.setTime(LATER)
        keypad.food = changed
        fake.receipts += listOf(receipt(MacroReceipts.TOO_LATE, canRetry = false), receipt(MacroReceipts.SAVED))
        amount.save()
        assertTrue(amount.now.screen!!.hasChanged)
        assertEquals("2", amount.text)
        assertNull(amount.now.screen?.toMillis)
        assertNull(amount.now.problem, "The sheet says it by that")
        assertFalse(amount.now.done)
        assertFalse(amount.now.saving)
        amount.type("3")
        assertFalse(amount.now.screen!!.hasChanged)
        amount.save()
        assertEquals("newer", saves[1].request.state?.copy)
        assertTrue(amount.now.done)
        amount.close()
        assertNull(model.problem.value)
    }

    /** There's nothing to show it as. The sheet goes, and that it wasn't saved is said where it was. */
    @Test
    fun aFoodThatsGoneAsItsSavedIsSaid() {
        val amount = editing()
        keypad.food = null
        fake.receipts += receipt(MacroReceipts.TOO_LATE, canRetry = false)
        amount.save()
        assertTrue(amount.now.done)
        amount.close()
        val problem = assertNotNull(model.problem.value)
        assertEquals(MacroTap(MacroDoing.SAVE, ROW.fullName), problem.tap)
        assertEquals(MacroReceipts.TOO_LATE, (problem.refusal as MacroReceipt).kind)
        assertNull(problem.again)
    }

    /** The key's answer is that the food is another's by now, and there's no sheet left to say so. What was asked for still goes. */
    @Test
    fun aSaveBehindAKeyThatsTooLateIsSaidOnceItsSheetHasGone() {
        val amount = editing()
        val hold = CompletableDeferred<Unit>().also { keypad.hold = it }
        fake.receipts += receipt(MacroReceipts.TOO_LATE, canRetry = false)
        amount.type("79")
        amount.save()
        amount.close()
        keypad.food = changed
        hold.complete(Unit)
        assertEquals(
            opened.state.copy,
            saves
                .single()
                .request.state
                ?.copy,
            "Swift can tell what it was set on",
        )
        val problem = assertNotNull(model.problem.value)
        assertEquals(MacroTap(MacroDoing.SAVE, ROW.fullName), problem.tap)
        assertEquals(MacroReceipts.TOO_LATE, (problem.refusal as MacroReceipt).kind)
    }

    @Test
    fun aDeleteBehindAKeyThatsTooLateGoesOnceItsSheetHasGone() {
        val amount = editing()
        val hold = CompletableDeferred<Unit>().also { keypad.hold = it }
        fake.receipts += receipt(MacroReceipts.DELETED)
        amount.type("7")
        amount.delete()
        amount.close()
        keypad.food = changed
        hold.complete(Unit)
        assertEquals(listOf(listOf(ROW.id)), fake.writes.map { (it.first as MacroFoodsRequest).ids })
        assertNull(model.problem.value)
    }

    @Test
    fun aSaveRefusedAfterItsSheetHasGoneIsSaid() {
        val amount = editing()
        val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
        fake.receipts += receipt(MacroReceipts.TOO_LATE, canRetry = false)
        amount.save()
        amount.close()
        keypad.food = null
        val asked = keypad.asked.size
        hold.complete(Unit)
        assertNull(assertNotNull(model.problem.value).again)
        assertNull(amount.sheet.value)
        assertNull(amount.state.value, "There's no sheet to show anything")
        assertEquals(asked, keypad.asked.size, "Nor to ask for the food as it is now")
    }

    // MARK: A process that ended

    @Test
    fun anOpenSheetComesBackAsItWas() {
        val handle = SavedStateHandle()
        val before =
            viewModel(
                handle,
            ).also { it.openFood("usda:168878", NAME, "search", day = "2026-12-14", toMillis = null) }
        before.type("12")
        val asked = keypad.asked.size
        val kept = SavedStateHandle(handle.keys().associateWith { handle.get<Any>(it) })
        val after = viewModel(kept)
        assertEquals("12", after.text)
        assertEquals(asked + 1, keypad.asked.size, "The food may have moved since")
        fake.receipts += receipt(MacroReceipts.LOGGED)
        after.save()
        assertEquals(before.sheet.value?.record, assertNotNull(saves[0].record))
        assertEquals("2026-12-14", saves[0].day)
        assertEquals("12", saves[0].request.state?.text)
    }

    /** It's in, and the sheet is on its way down: it would open again on a food that's saved. */
    @Test
    fun aSheetThatsDoneDoesntComeBack() {
        val handle = SavedStateHandle()
        val amount = editing(handle)
        fake.receipts += receipt(MacroReceipts.SAVED)
        amount.save()
        assertEquals(emptySet(), handle.keys())
        assertNotNull(amount.sheet.value, "It has yet to go down")
    }

    private companion object {
        const val NAME = "Rice, white, cooked"
        const val MEAL = "33333333-3333-4333-8333-333333333333"
        const val NOW = 1_797_260_400_000L
        const val LATER = NOW + 3_600_000
        const val SETTLES = 6
        val ROW =
            LogFixtures.TODAY.items
                .firstNotNullOf { it.meal }
                .foods[0]
    }
}
