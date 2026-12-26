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
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** A life mode's sheet over a fake bridge: each date goes to Swift, and one Save is one change. */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroLifeModeViewModelTest {
    private val fake = FakeMacroAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()
    private var stored: MacroLifeScreen? = LifeFixtures.ILL
    private val model by lazy {
        fake.statusAnswers += List(SETTLES) { BridgeResult.Ok(status(revision = 1)) }
        fake.settleAnswers += List(SETTLES) { BridgeResult.Ok(status(revision = 9)) }
        fake.lifeModeOf = { MacroLifeAnswer(read(it)) }
        MacroAppModel(fake, { 7L }, MutableStateFlow("Europe/Oslo"), {}, CoroutineScope(dispatcher))
    }

    @BeforeTest
    fun setMain() {
        Dispatchers.setMain(dispatcher)
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    /** Swift as far as these tests go: a start past the end takes it along. */
    private fun read(request: MacroLifeRequest): MacroLifeScreen? {
        val draft = request.draft ?: return if (request.choice != null) LifeFixtures.VACATION else stored
        val on = (if (draft.choice != null) LifeFixtures.VACATION else stored) ?: return null
        val end = draft.end?.let { maxOf(it, draft.start) }
        return on.copy(draft = draft.copy(end = end), until = end ?: on.until)
    }

    private fun status(revision: Long) =
        MacroAppStatus(onboarded = true, revision = revision, analysis = 1, today = "2026-12-16")

    private fun result(to: String) =
        BridgeResult.Ok(MacroPlanResult(result = to, finished = emptyList(), status = status(revision = 2)))

    private val storage = BridgeResult.Failed(BridgeProblem.Storage)

    private fun started(handle: SavedStateHandle = SavedStateHandle()) =
        MacroLifeModeViewModel(model, handle).also { it.begin(MacroLifeChoices.VACATION) }

    private fun opened() = MacroLifeModeViewModel(model, SavedStateHandle()).also { it.open(LifeFixtures.ILL.draft.id) }

    private val MacroLifeModeViewModel.now get() = checkNotNull(state.value)
    private val MacroLifeModeViewModel.screen get() = checkNotNull(now.screen?.screen)
    private val asked get() = fake.lifeModeCalls.map { it.first }
    private val saves get() = fake.changeCalls.map { it.first as MacroLifeSave }

    @Test
    fun itOpensOnANewOneOrOneThatsThere() {
        val sheet = started()
        assertEquals(LifeFixtures.VACATION, sheet.screen)
        sheet.open(LifeFixtures.ILL.draft.id)
        assertEquals(1, asked.size, "It's open")
        sheet.close()
        sheet.open(LifeFixtures.ILL.draft.id)
        assertEquals(LifeFixtures.ILL, sheet.screen)
        val opened = listOf(null to MacroLifeChoices.VACATION, LifeFixtures.ILL.draft.id to null)
        assertEquals(opened, asked.map { it.id to it.choice })
    }

    /** The day is on the sheet as it's picked, and what it does to the other comes with the answer. */
    @Test
    fun movingTheStartTakesTheEndAlong() {
        val sheet = started()
        val hold = CompletableDeferred<Unit>().also { fake.lifeModeHold = it }
        sheet.moveStart("2026-12-28")
        assertEquals("2026-12-28" to "2026-12-20", sheet.screen.draft.let { it.start to it.end })
        hold.complete(Unit)
        assertEquals("2026-12-28" to "2026-12-28", sheet.screen.draft.let { it.start to it.end })
        sheet.moveEnd("2027-01-03")
        assertEquals("2027-01-03", sheet.screen.until)
        assertEquals(listOf(null, MacroLifeDates.START, MacroLifeDates.END), asked.map { it.moved })
    }

    @Test
    fun aDoubleTapOnSaveSavesOnce() {
        val sheet = started()
        fake.changeAnswers += result(MacroPlanResults.SAVED)
        val hold = CompletableDeferred<Unit>().also { fake.changeHold = it }
        sheet.save()
        sheet.save()
        sheet.delete()
        assertTrue(sheet.now.saving)
        hold.complete(Unit)
        assertEquals(listOf(MacroLifeSaves.SAVE to LifeFixtures.VACATION.draft), saves.map { it.kind to it.draft })
        assertTrue(sheet.now.done)
        sheet.close()
        assertNull(sheet.state.value)
        assertNull(model.news.value, "The card shows it")
    }

    /** Save was tapped with a date on its way: it's saved as Swift leaves the two. */
    @Test
    fun aSaveWaitsForTheDatesBeforeIt() {
        val sheet = started()
        fake.changeAnswers += result(MacroPlanResults.SAVED)
        val hold = CompletableDeferred<Unit>().also { fake.lifeModeHold = it }
        sheet.moveStart("2026-12-28")
        sheet.save()
        hold.complete(Unit)
        assertEquals(listOf<String?>("2026-12-28"), saves.map { it.draft.end })
    }

    @Test
    fun endingAndDeletingAreSaidAsSuch() {
        for ((act, kind) in listOf(
            MacroLifeModeViewModel::endToday to MacroLifeSaves.END_TODAY,
            MacroLifeModeViewModel::delete to MacroLifeSaves.DELETE,
        )) {
            val sheet = opened()
            fake.changeAnswers += result(MacroPlanResults.SAVED)
            act(sheet)
            assertEquals(kind, saves.last().kind)
            assertTrue(sheet.now.done)
        }
    }

    /** It was deleted on another device: the late Save changes nothing, and there's nothing more to do here. */
    @Test
    fun aSaveOfOneThatsGoneClosesTheSheet() {
        val sheet = opened()
        fake.changeAnswers += result(MacroPlanResults.NOTHING)
        sheet.save()
        assertTrue(sheet.now.done)
        assertNull(model.problem.value)
    }

    @Test
    fun theSheetGoesWithThePeriod() {
        val sheet = opened()
        stored = null
        sheet.setOpenEnded(false)
        assertTrue(sheet.now.done)
        assertEquals("Illness", sheet.screen.label, "It's still there as it goes down")
        assertNull(model.problem.value)
        val row = opened()
        assertTrue(row.now.done, "Its row was tapped as it went")
        assertNull(row.now.screen?.screen)
    }

    @Test
    fun aSaveThatFailedIsTriedAgainAsItIsByThen() {
        val sheet = started()
        fake.changeAnswers += listOf(storage, result(MacroPlanResults.SAVED))
        sheet.save()
        assertEquals(MacroTap(MacroDoing.CHANGE, null), assertNotNull(sheet.now.problem).tap)
        assertNull(model.problem.value, "The sheet says it")
        sheet.moveEnd("2026-12-18")
        sheet.tryAgain(checkNotNull(sheet.now.problem))
        assertEquals(listOf<String?>("2026-12-20", "2026-12-18"), saves.map { it.draft.end })
        assertNotEquals(saves[0].action, saves[1].action)
        assertTrue(sheet.now.done)
    }

    /** Another illness that's saved since says nothing of a vacation that wasn't. */
    @Test
    fun oneThatFailedIsntSettledByAnother() {
        val vacation = started()
        fake.changeAnswers += listOf(storage, result(MacroPlanResults.SAVED), result(MacroPlanResults.SAVED))
        vacation.save()
        vacation.close()
        val problem = assertNotNull(model.problem.value)
        val ill = opened()
        ill.save()
        ill.close()
        assertEquals(problem, model.problem.value)
        model.tryAgain(problem)
        assertEquals(saves.first(), saves.last(), "The very same")
        assertNull(model.problem.value)
    }

    @Test
    fun aRecreateKeepsTheDates() {
        val handle = SavedStateHandle()
        val before = started(handle)
        before.moveEnd("2026-12-18")
        val again = MacroLifeModeViewModel(model, handle)
        assertEquals("2026-12-18", again.screen.draft.end)
        assertEquals(before.screen.draft.id, asked.last().draft?.id, "The id it was made with")
        again.close()
        assertNull(MacroLifeModeViewModel(model, handle).state.value, "It was closed")
    }

    private companion object {
        const val SETTLES = 6
    }
}
