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

/** The finish line's sheet over a fake bridge: each key goes to Swift, and one Save is one change. */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroFinishLineViewModelTest {
    private val fake = FakeMacroAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()
    private var line = LifeFixtures.DEFAULT
    private val model by lazy {
        fake.statusAnswers += List(SETTLES) { BridgeResult.Ok(status(revision = 1)) }
        fake.settleAnswers += List(SETTLES) { BridgeResult.Ok(status(revision = 9)) }
        // As far as these tests go, a waist has two digits.
        fake.finishLineOf = { MacroFinishLineScreen(line, canSave = it.text == null || it.text.length == 2) }
        MacroAppModel(fake, { 7L }, MutableStateFlow("Europe/Oslo"), {}, CoroutineScope(dispatcher))
    }

    @BeforeTest
    fun setMain() {
        Dispatchers.setMain(dispatcher)
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun status(revision: Long) =
        MacroAppStatus(onboarded = true, revision = revision, analysis = 1, today = "2026-12-16", supplements = false)

    private fun result(to: String) =
        BridgeResult.Ok(MacroPlanResult(result = to, finished = emptyList(), status = status(revision = 2)))

    private fun opened(handle: SavedStateHandle = SavedStateHandle()) =
        MacroFinishLineViewModel(model, handle).also {
            it.open()
        }

    private val MacroFinishLineViewModel.now get() = checkNotNull(state.value)
    private val asked get() = fake.finishLineCalls.map { it.first.text }
    private val saves get() = fake.changeCalls.map { it.first as MacroFinishLineSave }

    @Test
    fun itOpensOnTheLineThatsSet() {
        val sheet = opened()
        assertEquals(listOf<String?>(null), asked)
        assertEquals(MacroFinishLineShown(text = null, LifeFixtures.LINE), sheet.now.screen)
        sheet.open()
        assertEquals(1, asked.size, "It's open")
    }

    @Test
    fun aRunOfTypingSendsTheLastText() {
        val sheet = opened()
        val hold = CompletableDeferred<Unit>().also { fake.finishLineHold = it }
        for (text in listOf("8", "", "9", "90")) sheet.type(text)
        assertEquals("90", sheet.now.screen?.text)
        hold.complete(Unit)
        assertEquals(listOf(null, "8", "90"), asked)
        assertTrue(checkNotNull(sheet.now.screen?.comesTo).canSave)
        sheet.type("900")
        assertFalse(checkNotNull(sheet.now.screen?.comesTo).canSave)
    }

    @Test
    fun aDoubleTapOnSaveSavesOnce() {
        val sheet = opened()
        fake.changeAnswers += result(MacroPlanResults.SAVED)
        sheet.type("86")
        val hold = CompletableDeferred<Unit>().also { fake.changeHold = it }
        sheet.save()
        sheet.save()
        sheet.useDefault()
        assertTrue(sheet.now.saving)
        hold.complete(Unit)
        assertEquals(listOf("86" to MacroLengths.CENTIMETRES), saves.map { it.text to it.unit })
        assertTrue(sheet.now.done)
        sheet.close()
        assertNull(sheet.state.value)
        assertNull(model.news.value, "The row shows it")
    }

    /** Nothing was typed: what's on the sheet is what's saved, and Swift says that it's set already. */
    @Test
    fun savedAsItOpenedIsTheLineThatsShown() {
        line = LifeFixtures.OWN
        val sheet = opened()
        fake.changeAnswers += result(MacroPlanResults.NOTHING)
        sheet.save()
        assertEquals(listOf<String?>("86"), saves.map { it.text })
        assertTrue(sheet.now.done)
    }

    /** Save was on as it was pressed, with a key on its way to a waist nobody has. */
    @Test
    fun aSaveBehindARefusedKeyStaysOnTheSheet() {
        val sheet = opened()
        val hold = CompletableDeferred<Unit>().also { fake.finishLineHold = it }
        sheet.type("900")
        sheet.save()
        hold.complete(Unit)
        assertFalse(sheet.now.done || sheet.now.saving)
        assertEquals("900", sheet.now.screen?.text)
        assertFalse(checkNotNull(sheet.now.screen?.comesTo).canSave)
        assertNull(sheet.now.problem)
        assertEquals(emptyList(), saves)
        fake.changeAnswers += result(MacroPlanResults.SAVED)
        sheet.type("90")
        sheet.save()
        assertEquals(listOf<String?>("90"), saves.map { it.text })
        assertTrue(sheet.now.done)
    }

    @Test
    fun theDefaultSendsNoWaistWhateverIsTyped() {
        line = LifeFixtures.OWN
        val sheet = opened()
        fake.changeAnswers += result(MacroPlanResults.SAVED)
        sheet.type("90")
        sheet.useDefault()
        assertEquals(listOf<String?>(null), saves.map { it.text })
        assertTrue(sheet.now.done)
    }

    /** The person's units moved in another app with a key on its way. What was typed is in the ones beside it then, though nobody is 86 inches. */
    @Test
    fun theUnitIsTheOneSaveWasPressedWith() {
        val sheet = opened()
        fake.changeAnswers += result(MacroPlanResults.SAVED)
        val inches = LifeFixtures.DEFAULT.copy(waist = "32.75", unit = MacroLengths.INCHES, standard = "32.75")
        fake.finishLineOf = { MacroFinishLineScreen(inches, canSave = false) }
        val hold = CompletableDeferred<Unit>().also { fake.finishLineHold = it }
        sheet.type("86")
        sheet.save()
        hold.complete(Unit)
        assertEquals(listOf("86" to MacroLengths.CENTIMETRES), saves.map { it.text to it.unit })
        assertTrue(sheet.now.done)
    }

    /** It failed in centimetres, and the person's units moved: what's typed since is in inches, and that's how it's saved. */
    @Test
    fun triedAgainTheUnitIsTheOneThatsShownThen() {
        val sheet = opened()
        fake.changeAnswers += listOf(BridgeResult.Failed(BridgeProblem.Storage), result(MacroPlanResults.SAVED))
        sheet.type("86")
        sheet.save()
        line = LifeFixtures.DEFAULT.copy(waist = "32.75", unit = MacroLengths.INCHES, standard = "32.75")
        sheet.type("41")
        sheet.tryAgain(checkNotNull(sheet.now.problem))
        assertEquals(
            listOf("86" to MacroLengths.CENTIMETRES, "41" to MacroLengths.INCHES),
            saves.map { it.text to it.unit },
        )
        assertTrue(sheet.now.done)
    }

    /** Pulled down before Swift had said so: the page says it, with nothing to try again. */
    @Test
    fun aRefusedWaistFromAClosedSheetIsntTriedAgain() {
        val sheet = opened()
        val hold = CompletableDeferred<Unit>().also { fake.finishLineHold = it }
        sheet.type("900")
        sheet.save()
        sheet.close()
        hold.complete(Unit)
        assertEquals(emptyList(), saves)
        assertNull(assertNotNull(model.problem.value).again)
    }

    /** What's typed after a save that failed goes with the sheet, also when Swift wouldn't have it. The page still has the save to try again. */
    @Test
    fun aWaistRefusedSinceDoesntStopTheSaveThatFailed() {
        val sheet = opened()
        fake.changeAnswers += listOf(BridgeResult.Failed(BridgeProblem.Storage), result(MacroPlanResults.SAVED))
        sheet.type("86")
        sheet.save()
        sheet.type("900")
        sheet.close()
        model.tryAgain(assertNotNull(model.problem.value))
        assertEquals(listOf<String?>("86", "86"), saves.map { it.text })
        assertNull(model.problem.value)
    }

    @Test
    fun aSaveThatFailedIsTriedAgainAsItIsByThen() {
        val sheet = opened()
        fake.changeAnswers += listOf(BridgeResult.Failed(BridgeProblem.Storage), result(MacroPlanResults.SAVED))
        sheet.type("86")
        sheet.save()
        assertEquals(MacroTap(MacroDoing.CHANGE, null), assertNotNull(sheet.now.problem).tap)
        assertNull(model.problem.value, "The sheet says it")
        sheet.type("87")
        sheet.tryAgain(checkNotNull(sheet.now.problem))
        assertEquals(listOf<String?>("86", "87"), saves.map { it.text })
        assertNotEquals(saves[0].action, saves[1].action)
        assertTrue(sheet.now.done)
    }

    @Test
    fun aRecreateKeepsWhatWasTyped() {
        val handle = SavedStateHandle()
        opened(handle).type("86")
        val again = MacroFinishLineViewModel(model, handle)
        assertEquals("86", again.now.screen?.text)
        assertEquals("86", asked.last())
        again.close()
        assertNull(MacroFinishLineViewModel(model, handle).state.value, "It was closed")
    }

    private companion object {
        const val SETTLES = 6
    }
}
