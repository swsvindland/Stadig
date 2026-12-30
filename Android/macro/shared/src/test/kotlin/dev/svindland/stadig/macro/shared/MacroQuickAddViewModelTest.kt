package dev.svindland.stadig.macro.shared

import androidx.lifecycle.SavedStateHandle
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

/** Quick add over a fake bridge: what's typed goes to Swift as it is, and one Add is one food. */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroQuickAddViewModelTest {
    private val fake = FakeMacroAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()
    private val model by lazy {
        fake.statusAnswers += BridgeResult.Ok(status(revision = 1))
        fake.settleAnswers += List(SETTLES) { BridgeResult.Ok(status(revision = 9)) }
        fake.quickAddAnswers += List(ANSWERS) { BridgeResult.Ok(AmountFixtures.LUNCH_READ) }
        MacroAppModel(fake, { 7L }, MutableStateFlow("Europe/Oslo"), {}, CoroutineScope(dispatcher))
    }

    @BeforeTest
    fun setMain() {
        Dispatchers.setMain(dispatcher)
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
    ) = BridgeResult.Ok(LogFixtures.DELETED.copy(kind = kind, canRetry = canRetry, status = status(revision = 2)))

    private val storage = BridgeResult.Failed(BridgeProblem.Storage)

    private fun adding(handle: SavedStateHandle = SavedStateHandle()) =
        MacroQuickAddViewModel(model, handle).also {
            it.open(mark = ".")
        }

    private val MacroQuickAddViewModel.now get() = checkNotNull(state.value)
    private val MacroQuickAddViewModel.typed get() = checkNotNull(now.screen).typed
    private val asked get() = fake.quickAddCalls.map { it.first }
    private val saves get() = fake.writes.map { it.first as MacroQuickAddSave }

    /** The field shows what's typed at once, and Swift reads it as it's typed: a comma's meaning is by the phone's mark. */
    @Test
    fun whatsTypedGoesAsItIs() {
        val quick = adding()
        quick.type(MacroQuickAddField.KCAL, "1,200")
        quick.type(MacroQuickAddField.PROTEIN, "40.5")
        quick.type(MacroQuickAddField.CARBS, "1½")
        quick.type(MacroQuickAddField.NAME, "Airport lunch")
        val all =
            MacroQuickAdd("1,200", "40.5", "1½", fat = "", "Airport lunch", mark = ".", day = null, toMillis = null)
        assertEquals(all, asked.last())
        assertEquals(all, quick.typed)
        assertEquals(AmountFixtures.LUNCH_READ, quick.now.screen?.comesTo)
        quick.readBy(",")
        quick.readBy(",")
        assertEquals(all.copy(mark = ","), asked.last())
        assertEquals(6, asked.size)
    }

    @Test
    fun onlyTheLastOfARunOfTypingWaits() {
        val quick = adding()
        val hold = CompletableDeferred<Unit>().also { fake.quickAddHold = it }
        for (text in listOf("3", "30", "300")) quick.type(MacroQuickAddField.KCAL, text)
        quick.type(MacroQuickAddField.PROTEIN, "2")
        quick.type(MacroQuickAddField.PROTEIN, "20")
        assertEquals("300" to "20", quick.typed.kcal to quick.typed.protein)
        hold.complete(Unit)
        assertEquals(listOf("" to "", "3" to "", "300" to "", "300" to "20"), asked.map { it.kcal to it.protein })
    }

    /** Typed, and Add before Swift has read the last of it. */
    @Test
    fun addTakesWhatsTyped() {
        val quick = adding()
        val hold = CompletableDeferred<Unit>().also { fake.quickAddHold = it }
        fake.receipts += receipt(MacroReceipts.LOGGED)
        quick.type(MacroQuickAddField.KCAL, "3")
        quick.type(MacroQuickAddField.KCAL, "300")
        quick.add()
        quick.add()
        assertTrue(quick.now.saving)
        hold.complete(Unit)
        assertEquals(listOf("300"), saves.map { it.typed.kcal })
        assertTrue(quick.now.done)
        assertEquals("300", quick.typed.kcal, "It goes down as it was")
        quick.close()
        assertNull(quick.state.value)
        assertEquals(
            MacroReceipts.LOGGED,
            model.news.value
                ?.receipt
                ?.kind,
        )
    }

    @Test
    fun addedAgainIsStillOneFood() {
        val quick = adding()
        fake.receipts += listOf(storage, receipt(MacroReceipts.LOGGED))
        quick.type(MacroQuickAddField.NAME, " Lunch ")
        quick.add()
        assertEquals(MacroTap(MacroDoing.SAVE, "Lunch"), quick.now.problem?.tap)
        assertNull(model.problem.value)
        quick.type(MacroQuickAddField.KCAL, "400")
        quick.add()
        assertEquals(saves[0].record, saves[1].record)
        assertNotEquals(saves[0].action, saves[1].action)
        assertTrue(quick.now.done)
        quick.close()
        assertNull(model.problem.value)
    }

    /** Two of them are two foods, whatever they come to: the first's Try again is still there. */
    @Test
    fun anotherQuickAddIsAnotherFood() {
        val quick = adding()
        fake.receipts += listOf(storage, receipt(MacroReceipts.LOGGED), receipt(MacroReceipts.LOGGED))
        quick.add()
        quick.close()
        quick.open(mark = ".")
        quick.add()
        quick.close()
        assertNotEquals(saves[0].record, saves[1].record)
        val problem = assertNotNull(model.problem.value)
        assertEquals(MacroTap(MacroDoing.SAVE, null), problem.tap)
        model.tryAgain(problem)
        assertEquals(saves[0], saves[2])
        assertNull(model.problem.value)
    }

    /** As an amount. */
    @Test
    fun itsLoggedWhereItsPageLogsByThen() {
        val quick = MacroQuickAddViewModel(model, SavedStateHandle())
        quick.open(mark = ".", day = "2026-12-14", toMillis = 1_000, kcal = "300")
        val read = asked.size
        quick.logAt("2026-12-14", 1_000)
        assertEquals(read, asked.size)
        quick.logAt(day = null, toMillis = 1_000)
        assertEquals(read + 1, asked.size, "The day alone")
        quick.logAt(day = null, toMillis = null)
        assertEquals(read + 2, asked.size, "And the time")
        assertEquals("300", quick.typed.kcal)
        fake.receipts += receipt(MacroReceipts.LOGGED)
        quick.add()
        assertNull(saves.single().typed.day)
        assertNull(saves.single().typed.toMillis)
    }

    /** By Add, and by trying that again once the sheet has gone. */
    @Test
    fun whoeverOpenedItIsToldOnceItsIn() {
        val quick = MacroQuickAddViewModel(model, SavedStateHandle())
        var told = 0
        fake.receipts += listOf(storage, receipt(MacroReceipts.LOGGED), receipt(MacroReceipts.LOGGED))
        quick.open(mark = ".", kcal = "300") { told += 1 }
        quick.add()
        quick.close()
        assertEquals(0, told)
        model.tryAgain(assertNotNull(model.problem.value))
        assertEquals(1, told)
        quick.open(mark = ".", kcal = "300") { told += 10 }
        quick.add()
        assertEquals(11, told)
    }

    @Test
    fun nothingToAddIsSaidAndStays() {
        val quick = adding()
        fake.receipts += receipt(MacroReceipts.NOT_SAVED, canRetry = false)
        quick.add()
        assertNull(assertNotNull(quick.now.problem).again)
        assertFalse(quick.now.done)
    }

    /** It would be shown, and go with the sheet without being in what's added. Once Add has failed the fields take it again. */
    @Test
    fun whatsTypedWhileAnAddIsOutIsntTaken() {
        val quick = adding()
        quick.type(MacroQuickAddField.KCAL, "4")
        val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
        fake.receipts += storage
        quick.add()
        quick.type(MacroQuickAddField.KCAL, "42")
        assertEquals("4", quick.typed.kcal)
        hold.complete(Unit)
        assertEquals("4", quick.typed.kcal)
        assertEquals("4", asked.last().kcal)
        quick.type(MacroQuickAddField.KCAL, "42")
        assertEquals("42", asked.last().kcal)
        assertFalse(quick.now.waiting)
        assertNotNull(quick.now.problem)
    }

    /** The field has it and the button hasn't, so Add waits for it: until it's tried again, or dismissed, which leaves it typed. */
    @Test
    fun whatCouldntBeReadHoldsAddBackAndIsReadOnceDismissed() {
        val quick = adding()
        fake.quickAddAnswers.addFirst(storage)
        quick.type(MacroQuickAddField.KCAL, "42")
        assertFalse(quick.now.showsAllThatsSet)
        assertEquals("42", quick.typed.kcal)
        quick.dismiss(assertNotNull(quick.now.problem))
        assertEquals(listOf("", "42", "42"), asked.map { it.kcal })
        assertNull(quick.now.problem)
        assertTrue(quick.now.showsAllThatsSet)
        assertFalse(quick.now.waiting)
    }

    /** Of the sheet as it opened, or the day that turned: nothing was typed, and there's nothing else that would ask again. */
    @Test
    fun aReadThatsDismissedIsAskedForAgain() {
        val quick = MacroQuickAddViewModel(model, SavedStateHandle())
        fake.quickAddAnswers.addFirst(storage)
        quick.open(mark = ".", kcal = "250")
        assertNull(quick.now.screen?.comesTo)
        assertFalse(quick.now.showsAllThatsSet)
        quick.dismiss(assertNotNull(quick.now.problem))
        assertNotNull(quick.now.screen?.comesTo)
        assertTrue(quick.now.showsAllThatsSet)
        fake.quickAddAnswers.addFirst(storage)
        fake.statusAnswers += BridgeResult.Ok(status(revision = 1, today = "2026-12-17"))
        model.refresh()
        assertTrue(quick.now.showsAllThatsSet, "It has the number still")
        quick.dismiss(assertNotNull(quick.now.problem))
        assertEquals(List(4) { "250" }, asked.map { it.kcal })
        assertNull(quick.now.problem)
    }

    /** The process was ended with a number typed that Swift hadn't read, so the button has the one before it. */
    @Test
    fun oneThatComesBackHoldsAddBackUntilItsRead() {
        val handle = SavedStateHandle()
        val before = adding(handle)
        before.type(MacroQuickAddField.KCAL, "2")
        fake.quickAddAnswers.addFirst(storage)
        before.type(MacroQuickAddField.KCAL, "250")
        fake.quickAddAnswers.addFirst(storage)
        val after = MacroQuickAddViewModel(model, SavedStateHandle(handle.keys().associateWith { handle.get<Any>(it) }))
        assertEquals("250", after.typed.kcal)
        assertFalse(after.now.showsAllThatsSet)
        after.tryAgain(assertNotNull(after.now.problem))
        assertTrue(after.now.showsAllThatsSet)
        assertNull(after.now.problem)
    }

    /** "toward today" is yesterday's word by then. */
    @Test
    fun midnightAsksAgain() {
        val quick = adding()
        fake.statusAnswers += BridgeResult.Ok(status(revision = 1, today = "2026-12-17"))
        model.refresh()
        assertEquals(2, asked.size)
        assertNotNull(quick.state.value)
    }

    @Test
    fun itComesBackAsItWas() {
        val handle = SavedStateHandle()
        val before = MacroQuickAddViewModel(model, handle)
        before.open(mark = ",", day = "2026-12-14", toMillis = 5, kcal = "300", name = "Lunch")
        before.type(MacroQuickAddField.PROTEIN, "20")
        val after = MacroQuickAddViewModel(model, SavedStateHandle(handle.keys().associateWith { handle.get<Any>(it) }))
        val typed = MacroQuickAdd("300", "20", carbs = "", fat = "", "Lunch", ",", "2026-12-14", 5)
        assertEquals(typed, after.typed)
        assertEquals(typed, asked.last())
        fake.receipts += listOf(receipt(MacroReceipts.LOGGED), receipt(MacroReceipts.LOGGED))
        after.add()
        before.add()
        assertEquals(1, saves.map { it.record }.distinct().size)
    }

    @Test
    fun oneThatsAddedDoesntComeBack() {
        val handle = SavedStateHandle()
        val quick = adding(handle)
        fake.receipts += receipt(MacroReceipts.LOGGED)
        quick.add()
        assertEquals(emptySet(), handle.keys())
    }

    private companion object {
        const val SETTLES = 6
        const val ANSWERS = 12
    }
}
