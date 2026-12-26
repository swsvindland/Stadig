package dev.svindland.stadig.lift.shared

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
 * The tape's sheet, over a fake that reads a typed number as Swift does: into the draft, or refused with the value it was. What
 * [SheetEditor] keeps for every sheet has its tests in [TodaySheetsViewModelTest]; here is what's typed, and what's this sheet's own.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class MeasurementViewModelTest {
    private val fake = FakeLiftAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()
    private val handle = SavedStateHandle()
    private val kept = mutableListOf<MeasurementDraftView>()
    private var revision = 1L
    private var today = "2026-12-16"
    private var refusals = 0

    private fun status() = AppStatus(onboarded = true, revision = revision, summary = null, today = today)

    private fun answer(request: MeasurementRequest): MeasurementScreen {
        val golden = golden<MeasurementScreen>("measurement-screen.json")
        var draft = request.draft ?: golden.draft.copy(id = request.id ?: NEW, values = emptyMap())
        val number = request.text?.toDoubleOrNull()
        val refused = request.changed?.takeIf { number == null && !request.text.isNullOrBlank() }
        request.changed?.takeIf { it != refused }?.let { field ->
            draft = draft.copy(values = if (number == null) draft.values - field else draft.values + (field to number))
        }
        if (refused != null) refusals += 1
        if (request.save) {
            kept += draft
            revision += 1
        }
        return golden.copy(
            draft = draft,
            isNew = request.id == null && request.draft == null,
            fields = FIELDS.map { MeasurementFieldView(it, draft.values[it], refused = it == refused) },
            refusedNews = refusals,
            latestDay = today,
            canSave = draft.values.isNotEmpty(),
            done = if (request.save) status() else null,
        )
    }

    @BeforeTest
    fun setUp() {
        Dispatchers.setMain(dispatcher)
        fake.statusOf = { status() }
        fake.measurementNow = { BridgeResult.Ok(answer(it)) }
        fake.recordNow = {
            revision += 1
            BridgeResult.Ok(RecordAnswer(status(), done = true))
        }
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    /** Made on first use, once [setUp] has given the fake its answers: it reads the status at once. */
    private val model by lazy {
        LiftAppModel(
            fake,
            { 0L },
            MutableStateFlow("Europe/Oslo"),
            {},
            CoroutineScope(dispatcher),
            FakeRestAlarm(fake.log),
            { true },
        )
    }

    private fun tape() = MeasurementViewModel(model, handle)

    private fun opened(id: String? = null) = tape().also { it.open(id) }

    private fun hold() = CompletableDeferred<Unit>().also { fake.sheetHold = it }

    private val MeasurementViewModel.state get() = checkNotNull(sheet.value)
    private val MeasurementViewModel.screen get() = checkNotNull(state.screen)

    /** What [field] shows: what's typed until Swift has read it, and then the value there is. */
    private fun MeasurementViewModel.shows(field: String): String? =
        typed.value[field] ?: screen.fields
            .single { it.field == field }
            .value
            ?.toString()

    /** What was sent for each field, in order. */
    private val sent get() = fake.measurementCalls.mapNotNull { call -> call.changed?.let { it to call.text } }

    private val failed = BridgeResult.Failed(BridgeProblem.Storage)

    // Opening and closing.

    @Test
    fun aRowOpensItsOwnAndTheButtonANewOne() =
        runTest {
            val tape = opened(KEPT)
            tape.close()
            assertNull(tape.sheet.value)
            tape.open(null)
            assertEquals(listOf(KEPT, null), fake.measurementCalls.map { it.id })
            assertTrue(tape.screen.isNew)
        }

    /** Two taps on the button before the sheet covers it. */
    @Test
    fun theSameOpensOnce() =
        runTest {
            val opening = hold()
            val tape = opened()
            tape.open(null)
            opening.complete(Unit)
            assertEquals(1, fake.measurementCalls.size)
            assertNotNull(tape.state.screen)
        }

    /** The one that was saved is still on its way down when another is opened: it closes itself, and not that one. */
    @Test
    fun aSheetOnItsWayDownClosesItselfAlone() =
        runTest {
            val tape = opened()
            tape.type(WAIST, "85.5")
            tape.save()
            val done = tape.state
            assertTrue(done.done)
            tape.open(KEPT)
            tape.close(of = done.opening)
            assertEquals(KEPT, tape.screen.draft.id)
            tape.close()
            assertNull(tape.sheet.value)
        }

    // Typing.

    /** What's typed goes when its field is left, once, and shows until Swift has read it. */
    @Test
    fun typingKeepsTheTextShown() =
        runTest {
            val tape = opened()
            tape.type(WAIST, "8")
            tape.type(WAIST, "85.")
            tape.type(WAIST, "85.50")
            assertEquals(emptyList(), sent)
            val reading = hold()
            tape.leave(WAIST)
            assertEquals("85.50", tape.shows(WAIST))
            reading.complete(Unit)
            assertEquals("85.5", tape.shows(WAIST))
            assertEquals(emptyMap(), tape.typed.value)
            tape.leave(WAIST)
            assertEquals(listOf<Pair<String, String?>>(WAIST to "85.50"), sent)
        }

    @Test
    fun aSlowAnswerDoesntOverwriteNewerText() =
        runTest {
            val tape = opened()
            val reading = hold()
            tape.type(WAIST, "85.5")
            tape.leave(WAIST)
            tape.type(HIPS, "9")
            tape.type(WAIST, "86")
            reading.complete(Unit)
            assertEquals("86", tape.shows(WAIST))
            assertEquals("9", tape.shows(HIPS))
            tape.leave(WAIST)
            assertEquals(86.0, tape.screen.draft.values[WAIST])
            assertEquals("9", tape.shows(HIPS))
        }

    /** An emptied field is known at once for what it is: with nothing left there's nothing to save. */
    @Test
    fun anEmptiedFieldGoesAtOnce() =
        runTest {
            val tape = opened()
            tape.type(WAIST, "85.5")
            tape.leave(WAIST)
            assertTrue(tape.screen.canSave)
            tape.type(WAIST, "")
            assertFalse(tape.screen.canSave)
            assertNull(tape.shows(WAIST))
        }

    @Test
    fun aRefusedNumberLeavesTheOneItWas() =
        runTest {
            val tape = opened()
            tape.type(WAIST, "85.5")
            tape.leave(WAIST)
            tape.type(WAIST, "8o")
            tape.leave(WAIST)
            assertEquals("85.5", tape.shows(WAIST))
            val waist = tape.screen.fields.single { it.field == WAIST }
            assertTrue(waist.refused)
            assertEquals(1, tape.screen.refusedNews)
        }

    @Test
    fun aDayIsPicked() =
        runTest {
            val tape = opened()
            tape.pickDay("2026-12-14")
            assertEquals("2026-12-14", tape.screen.draft.day)
            val asked = checkNotNull(fake.measurementCalls.last().draft)
            assertEquals("2026-12-14", asked.day)
        }

    // Saving and deleting.

    /** Every number still in its field goes ahead of the Save, and two taps save one. */
    @Test
    fun savingTwiceSendsOneId() =
        runTest {
            val tape = opened()
            tape.type(WAIST, "85.5")
            tape.type(HIPS, "96")
            val saving = hold()
            tape.save()
            assertTrue(tape.state.saving)
            tape.save()
            saving.complete(Unit)
            val saved = kept.single()
            assertEquals(NEW, saved.id)
            assertEquals(mapOf(WAIST to 85.5, HIPS to 96.0), saved.values)
            assertEquals(1, fake.measurementCalls.count { it.save })
            assertTrue(tape.state.done)
        }

    /** It would be shown, and not be in what's saved. */
    @Test
    fun nothingIsChangedWhileASaveIsOut() =
        runTest {
            val tape = opened()
            tape.type(WAIST, "85.5")
            tape.type(HIPS, "96")
            val day = tape.screen.draft.day
            val saving = hold()
            tape.save()
            tape.type(WAIST, "86")
            tape.type(HIPS, "")
            tape.pickDay("2026-12-14")
            assertEquals(listOf("85.5", "96", day), listOf(tape.shows(WAIST), tape.shows(HIPS), tape.screen.draft.day))
            saving.complete(Unit)
            val saved = kept.single()
            assertEquals(mapOf(WAIST to 85.5, HIPS to 96.0) to day, saved.values to saved.day)
        }

    @Test
    fun aSaveThatFailedIsSaidAndSavesTheSameOne() =
        runTest {
            val tape = opened()
            tape.type(WAIST, "85.5")
            tape.leave(WAIST)
            fake.measurementAnswers += failed
            tape.save()
            val problem = checkNotNull(tape.state.problem)
            assertTrue(problem.write)
            problem.again()
            assertEquals(NEW, kept.single().id)
        }

    /** With what was typed left behind; a second tap finds a sheet that's done. */
    @Test
    fun deletingIsDoneAndCanBeUndone() =
        runTest {
            val tape = opened(KEPT)
            tape.type(WAIST, "85.5")
            tape.delete()
            assertTrue(tape.state.done)
            tape.delete()
            assertEquals(listOf(RecordRequest("delete", "measurement", KEPT)), fake.recordCalls)
            assertEquals(emptyList(), kept)
            assertEquals(KEPT, model.deleted.value?.id)
        }

    /** A Save that failed is of something that's gone: nothing says it can be tried again. */
    @Test
    fun aDeletedOneHasNoSaveLeft() =
        runTest {
            val tape = opened(KEPT)
            tape.type(WAIST, "85.5")
            tape.leave(WAIST)
            fake.measurementAnswers += failed
            tape.save()
            assertNotNull(model.problem.value)
            tape.delete()
            assertNull(model.problem.value)
        }

    // The process made again.

    /** What was on its way and what was still being typed both come back, and go to Swift: nobody is in a field any more. */
    @Test
    fun aRemadeProcessKeepsWhatWasTyped() =
        runTest {
            val before = opened(KEPT)
            before.type(HIPS, "96")
            before.leave(HIPS)
            hold()
            before.type(WAIST, "85.5")
            before.leave(WAIST)
            before.type(CHEST, "10")
            fake.sheetHold = null
            val after = tape()
            assertEquals(KEPT, after.screen.draft.id)
            assertEquals(mapOf(HIPS to 96.0, WAIST to 85.5, CHEST to 10.0), after.screen.draft.values)
            assertEquals(emptyMap(), after.typed.value)
        }

    @Test
    fun oneThatsClosedOrSavedDoesntComeBack() =
        runTest {
            val closed = opened(KEPT)
            closed.type(WAIST, "85.5")
            closed.close()
            assertNull(tape().sheet.value)
            val saved = opened()
            saved.type(WAIST, "85.5")
            saved.save()
            assertNull(tape().sheet.value)
        }

    /** Open past midnight, there's a day more to pick. */
    @Test
    fun aNewDayAsksForTheSheetAgain() =
        runTest {
            val tape = opened()
            today = "2026-12-17"
            model.refresh()
            assertEquals("2026-12-17", tape.screen.latestDay)
            assertEquals(2, fake.measurementCalls.size)
        }

    private companion object {
        const val NEW = "3D816C0E-529B-4A77-9E10-642F8AB3C5D1"
        const val KEPT = "6C1D2E3F-4051-4263-9475-8697A8B9CA03"
        const val WAIST = "waistCm"
        const val HIPS = "hipsCm"
        const val CHEST = "chestCm"
        val FIELDS = listOf(CHEST, WAIST, HIPS)
    }
}
