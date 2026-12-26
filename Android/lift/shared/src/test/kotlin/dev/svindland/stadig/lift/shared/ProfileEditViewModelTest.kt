package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModelStore
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** About you over a fake that does as Swift does: what's typed is read, a page's changes go onto what's stored, and none write nothing. */
@OptIn(ExperimentalCoroutinesApi::class)
class ProfileEditViewModelTest {
    private val dispatcher = StandardTestDispatcher()
    private var world = PlanWorld(dispatcher)
    private val fake get() = world.fake
    private val golden = golden<ProfileEditScreen>("profile-edit-screen.json")
    private var stored = golden.original.copy(birthYear = 1985)
    private var store = ViewModelStore()
    private var handle = SavedStateHandle()

    private val saves get() = fake.profileEditCalls.count { it.save }

    @BeforeTest
    fun setUp() {
        Dispatchers.setMain(dispatcher)
        fake.profileEditNow = { BridgeResult.Ok(answer(it)) }
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun answer(request: ProfileEditRequest): ProfileEditScreen {
        val original = request.original ?: stored
        val typed = request.typing.birthYear
        val year =
            typed?.toIntOrNull()?.takeIf {
                it in golden.birthYears.lower..golden.birthYears.upper
            }
        val draft =
            (request.draft ?: stored).let {
                if (typed ==
                    null
                ) {
                    it
                } else {
                    it.copy(birthYear = year ?: original.birthYear)
                }
            }
        val merged = stored.with(draft, original)
        val goesOn = merged != stored && !request.save
        if (request.save && merged != stored) {
            stored = merged
            world.revision += 1
        }
        return golden.copy(
            original = if (goesOn) original else stored,
            draft = if (goesOn) draft else stored,
            shownUnit = (if (goesOn) draft else stored).lengthUnit,
            typing = request.typing,
            refused = if (typed != null && year == null) listOf("birthYear") else emptyList(),
            done = world.status().takeIf { request.save },
        )
    }

    /** What was changed from [original] to [draft], on what's stored by now. */
    private fun ProfileDraft.with(
        draft: ProfileDraft,
        original: ProfileDraft,
    ): ProfileDraft {
        fun <Value> take(field: (ProfileDraft) -> Value) = field(if (field(draft) != field(original)) draft else this)
        return copy(
            goals = take { it.goals },
            daysPerWeek = take { it.daysPerWeek },
            minutesPerSession = take { it.minutesPerSession },
            preferredDays = take { it.preferredDays },
            experience = take { it.experience },
            recurring = take { it.recurring },
            sex = take { it.sex },
            birthYear = take { it.birthYear },
            heightCm = take { it.heightCm },
            weightUnit = take { it.weightUnit },
            lengthUnit = take { it.lengthUnit },
        )
    }

    private fun TestScope.open(which: ProfilePage = ProfilePage.ABOUT_YOU): ProfileEditViewModel {
        val page = ProfileEditViewModel(world.model, which, handle)
        store.put("page", page)
        advanceUntilIdle()
        return page
    }

    /** Back, and the page has faded. */
    private fun TestScope.leaves() {
        store.clear()
        advanceUntilIdle()
    }

    private val ProfileEditViewModel.shown get() = assertNotNull(state.value.sheet.screen).draft

    @Test
    fun leavingSavesOnce() =
        runTest(dispatcher) {
            val page = open()
            page.change { it.copy(daysPerWeek = 6) }
            assertEquals(6, page.shown.daysPerWeek, "It shows at once")
            page.leave()
            leaves()
            assertEquals(1, saves)
            assertEquals(6, stored.daysPerWeek)
            assertEquals(world.revision, world.model.mark?.revision)
        }

    @Test
    fun leavingWithNothingChangedSendsNothing() =
        runTest(dispatcher) {
            open()
            leaves()
            assertEquals(1, fake.profileEditCalls.size)
        }

    /** The app may be ended there; if it isn't, the page goes on. */
    @Test
    fun goingToTheBackgroundSaves() =
        runTest(dispatcher) {
            val page = open()
            page.change { it.copy(daysPerWeek = 6) }
            page.leave()
            advanceUntilIdle()
            assertEquals(6, stored.daysPerWeek)
            page.change { it.copy(minutesPerSession = 90) }
            leaves()
            assertEquals(2, saves)
            assertEquals(6 to 90, stored.daysPerWeek to stored.minutesPerSession)
        }

    /** The page has gone, and the root says it. */
    @Test
    fun aFailedSaveIsKeptAndTriedAgain() =
        runTest(dispatcher) {
            val page = open()
            page.change { it.copy(daysPerWeek = 6) }
            advanceUntilIdle()
            fake.profileEditAnswers += STORAGE
            leaves()
            assertEquals(golden.original.daysPerWeek, stored.daysPerWeek)
            assertNotNull(world.model.problem.value).again()
            advanceUntilIdle()
            assertEquals(6, stored.daysPerWeek)
            assertNull(world.model.problem.value)
        }

    /** Opened anew it would show what's stored, and saving that would leave the change behind. */
    @Test
    fun openedAgainAfterAFailedSaveItHasTheChange() =
        runTest(dispatcher) {
            open().change { it.copy(daysPerWeek = 6) }
            advanceUntilIdle()
            fake.profileEditAnswers += STORAGE
            leaves()
            store = ViewModelStore()
            val page = open()
            assertEquals(6, page.shown.daysPerWeek)
            page.change { it.copy(minutesPerSession = 90) }
            leaves()
            assertEquals(6 to 90, stored.daysPerWeek to stored.minutesPerSession)
            assertNull(world.model.problem.value)
        }

    @Test
    fun theNewestDraftIsWhatIsSaved() =
        runTest(dispatcher) {
            val page = open()
            val hold = CompletableDeferred<Unit>()
            fake.sheetHold = hold
            page.change { it.copy(daysPerWeek = 5) }
            advanceUntilIdle()
            page.change { it.copy(daysPerWeek = 6) }
            leaves()
            assertEquals(golden.original.daysPerWeek, stored.daysPerWeek)
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals(6, stored.daysPerWeek)
            assertEquals(1, saves)
        }

    /** The one before it still fades, and is cleared after this one is up. */
    @Test
    fun theOneBeforeItDoesntCloseIt() =
        runTest(dispatcher) {
            open().change { it.copy(daysPerWeek = 6) }
            val before = store
            store = ViewModelStore()
            val page = open()
            before.clear()
            advanceUntilIdle()
            page.change { it.copy(minutesPerSession = 90) }
            advanceUntilIdle()
            assertEquals(6 to 90, page.shown.daysPerWeek to page.shown.minutesPerSession)
            leaves()
            assertEquals(6 to 90, stored.daysPerWeek to stored.minutesPerSession)
        }

    @Test
    fun aPageLeftAsItWasCatchesUp() =
        runTest(dispatcher) {
            val page = open()
            stored = stored.copy(daysPerWeek = 2)
            world.moveOn()
            advanceUntilIdle()
            assertEquals(2, page.shown.daysPerWeek)
        }

    /** A letter at a time, only the last of what waits is sent. */
    @Test
    fun whatsTypedGoesAsItIsByThen() =
        runTest(dispatcher) {
            val page = open()
            for (text in listOf("1", "19", "198", "1988")) page.typeBirthYear(text)
            advanceUntilIdle()
            assertEquals(listOf(null, "1", "1988"), fake.profileEditCalls.map { it.typing.birthYear })
            assertEquals(1988, page.shown.birthYear)
        }

    /** What Swift hasn't read is in `typing` and in no draft yet, and it's something to save all the same. */
    @Test
    fun leavingRightAfterTypingSavesIt() =
        runTest(dispatcher) {
            open().typeBirthYear("1988")
            leaves()
            assertEquals(1988 to 1, stored.birthYear to saves)
        }

    /** What it changed was of the records there were before, and opened again it has the restored ones. */
    @Test
    fun aRestoreGivesUpAPageThatWasntSaved() =
        runTest(dispatcher) {
            val days = stored.daysPerWeek
            open().change { it.copy(daysPerWeek = 6) }
            advanceUntilIdle()
            fake.profileEditAnswers += STORAGE
            leaves()
            assertTrue(world.model.restoreLetsGo)
            fake.restoreAnswers += BridgeResult.Ok(RestoreAnswer(records = 3, refused = null, status = world.status()))
            world.model.restoreBackup("/cache/restore/picked")
            advanceUntilIdle()
            assertNull(world.model.problem.value)
            store = ViewModelStore()
            handle = SavedStateHandle()
            assertEquals(days, open().shown.daysPerWeek)
            leaves()
            assertEquals(days to 1, stored.daysPerWeek to saves)
        }

    /** Half a year is nothing to save, and it's still in its field. */
    @Test
    fun whatsRefusedAloneSavesNothing() =
        runTest(dispatcher) {
            val page = open()
            page.typeBirthYear("19")
            advanceUntilIdle()
            page.leave()
            advanceUntilIdle()
            val screen = assertNotNull(page.state.value.sheet.screen)
            assertEquals("19" to listOf("birthYear"), screen.typing.birthYear to screen.refused)
            assertEquals(0, saves)
            page.change { it.copy(daysPerWeek = 6) }
            leaves()
            assertEquals(1985 to 6, stored.birthYear to stored.daysPerWeek)
        }

    /** It's read in the unit it was typed in, whichever is picked by the time Swift has it. */
    @Test
    fun aHeightGoesWithTheUnitItWasTypedIn() =
        runTest(dispatcher) {
            stored = stored.copy(lengthUnit = "cm")
            val page = open()
            page.typeHeight("170")
            page.change { it.copy(lengthUnit = "inch") }
            advanceUntilIdle()
            val last = fake.profileEditCalls.last()
            assertEquals(
                Triple("170", "cm", "inch"),
                Triple(last.typing.height, last.typing.heightUnit, last.draft?.lengthUnit),
            )
        }

    /** It's another unit's page by the time Swift is asked: the number is still what the field said it was. */
    @Test
    fun aHeightKeepsTheUnitTheFieldSaid() =
        runTest(dispatcher) {
            stored = stored.copy(lengthUnit = "cm")
            val page = open()
            stored = stored.copy(lengthUnit = "inch")
            world.revision += 1
            val hold = CompletableDeferred<Unit>()
            fake.sheetHold = hold
            world.model.refresh()
            advanceUntilIdle()
            page.typeHeight("170")
            hold.complete(Unit)
            advanceUntilIdle()
            val last = fake.profileEditCalls.last()
            assertEquals("170" to "cm", last.typing.height to last.typing.heightUnit)
            assertEquals("inch", last.draft?.lengthUnit)
        }

    /** "in" under the number in centimetres would say another height, for as long as Swift takes. */
    @Test
    fun theHeightKeepsItsUnitUntilItsReadInTheOther() =
        runTest(dispatcher) {
            stored = stored.copy(lengthUnit = "cm")
            val page = open()
            val hold = CompletableDeferred<Unit>()
            fake.sheetHold = hold
            page.change { it.copy(lengthUnit = "inch") }
            advanceUntilIdle()
            assertEquals(
                "inch" to "cm",
                page.shown.lengthUnit to
                    page.state.value.sheet.screen
                        ?.heightUnit,
            )
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals(
                "inch",
                page.state.value.sheet.screen
                    ?.heightUnit,
            )
        }

    /** The one before it never got its first answer, and what's said of that can still be tried again. */
    @Test
    fun aReadThatFailedIsOverWithTheNextPage() =
        runTest(dispatcher) {
            fake.profileEditAnswers += STORAGE
            val failed =
                assertNotNull(
                    open()
                        .state.value.sheet.problem,
                )
            store = ViewModelStore()
            val page = open()
            page.change { it.copy(daysPerWeek = 6) }
            advanceUntilIdle()
            failed.again()
            advanceUntilIdle()
            assertEquals(6, page.shown.daysPerWeek)
        }

    /** Nobody can put it right there any more, and it's saved all the same: the root says it only until then. */
    @Test
    fun aFailedEditIsOverOnceThePageIsLeft() =
        runTest(dispatcher) {
            val page = open()
            fake.profileEditAnswers += STORAGE
            page.change { it.copy(daysPerWeek = 6) }
            advanceUntilIdle()
            assertNotNull(world.model.problem.value)
            val hold = CompletableDeferred<Unit>()
            fake.sheetHold = hold
            leaves()
            assertNull(world.model.problem.value)
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals(6 to 1, stored.daysPerWeek to saves)
            assertNull(world.model.problem.value)
        }

    /** What it couldn't save has come from elsewhere since: from there, the old number is a change. */
    @Test
    fun openedAgainAfterAFailedSaveItHasWhatsStoredByNow() =
        runTest(dispatcher) {
            val days = stored.daysPerWeek
            open().change { it.copy(daysPerWeek = 6) }
            advanceUntilIdle()
            fake.profileEditAnswers += STORAGE
            leaves()
            stored = stored.copy(daysPerWeek = 6)
            world.moveOn()
            advanceUntilIdle()
            store = ViewModelStore()
            val page = open()
            page.change { it.copy(daysPerWeek = days) }
            advanceUntilIdle()
            assertEquals(days, page.shown.daysPerWeek)
            leaves()
            assertEquals(days, stored.daysPerWeek)
        }

    /** In two windows, say: the one that goes first doesn't close it for the other. */
    @Test
    fun twoOfAPageCloseWithTheLast() =
        runTest(dispatcher) {
            val page = open()
            val other = ViewModelStore()
            other.put("page", ProfileEditViewModel(world.model, ProfilePage.ABOUT_YOU, SavedStateHandle()))
            advanceUntilIdle()
            other.clear()
            page.change { it.copy(daysPerWeek = 6) }
            advanceUntilIdle()
            assertEquals(6, page.shown.daysPerWeek)
            leaves()
            assertEquals(6 to 1, stored.daysPerWeek to saves)
        }

    /** The page's saved state, as Android takes it when the app is left: before the save is answered. */
    private fun kept() = SavedStateHandle(handle.keys().associateWith { handle.get<Any?>(it) })

    /** A new process, with what the page's saved state has. */
    private fun madeAgain(from: SavedStateHandle = kept()) {
        handle = from
        store = ViewModelStore()
        world = PlanWorld(dispatcher)
        fake.profileEditNow = { BridgeResult.Ok(answer(it)) }
    }

    @Test
    fun aRecreateKeepsTheDraft() =
        runTest(dispatcher) {
            val page = open()
            page.change { it.copy(daysPerWeek = 6) }
            page.typeBirthYear("19")
            advanceUntilIdle()
            madeAgain()
            val again = open()
            assertEquals(6, again.shown.daysPerWeek)
            assertEquals(
                "19",
                again.state.value.sheet.screen
                    ?.typing
                    ?.birthYear,
            )
            leaves()
            assertEquals(6 to 1985, stored.daysPerWeek to stored.birthYear)
        }

    /** Ended before Swift had read the last of it: the year is in no draft yet, and it's a change all the same. */
    @Test
    fun whatWasStillWaitingIsSavedAfterARecreate() =
        runTest(dispatcher) {
            val page = open()
            fake.sheetHold = CompletableDeferred()
            page.typeBirthYear("1988")
            advanceUntilIdle()
            madeAgain()
            fake.sheetHold =
                CompletableDeferred<Unit>().also { hold ->
                    open()
                    leaves()
                    hold.complete(Unit)
                }
            advanceUntilIdle()
            assertEquals(1988, stored.birthYear)
        }

    /** The system ended the app as it was left. The page is from before what it saved there, which is no reason to keep that. */
    @Test
    fun whatWasSavedAsTheAppEndedCanBeTakenBack() =
        runTest(dispatcher) {
            val days = stored.daysPerWeek
            val page = open()
            page.change { it.copy(daysPerWeek = 6) }
            advanceUntilIdle()
            val asItStopped = kept()
            page.leave()
            advanceUntilIdle()
            assertEquals(6, stored.daysPerWeek)
            madeAgain(asItStopped)
            val again = open()
            assertEquals(6, again.shown.daysPerWeek)
            again.change { it.copy(minutesPerSession = 90) }
            advanceUntilIdle()
            again.change { it.copy(daysPerWeek = days) }
            advanceUntilIdle()
            assertEquals(days, again.shown.daysPerWeek)
            leaves()
            assertEquals(days to 90, stored.daysPerWeek to stored.minutesPerSession)
        }

    /** Both edit the profile. What one couldn't save isn't over because the other was saved. */
    @Test
    fun eachPageSaysItsOwn() =
        runTest(dispatcher) {
            open().change { it.copy(daysPerWeek = 6) }
            advanceUntilIdle()
            fake.profileEditAnswers += STORAGE
            leaves()
            store = ViewModelStore()
            handle = SavedStateHandle()
            open(ProfilePage.OUTSIDE).change { it.copy(recurring = emptyList(), minutesPerSession = 90) }
            leaves()
            assertEquals(90, stored.minutesPerSession)
            assertNotNull(world.model.problem.value).again()
            advanceUntilIdle()
            assertEquals(6, stored.daysPerWeek)
        }
}
