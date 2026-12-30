package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlinx.coroutines.withTimeoutOrNull
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.time.Duration

/** When Stadig Lift reads what Stadig Macro shares, what waits for it and what doesn't, over a link whose readings the test ends. */
@OptIn(ExperimentalCoroutinesApi::class)
class SharedReadingTest {
    /** `:sharing`'s link, as far as the model knows it. */
    private class Link(
        private val take: TakesFiles,
    ) : MacroLink {
        var there = true
        var asked = 0
        var afresh = 0
        var closed = false
        val changes = MutableSharedFlow<Unit>(extraBufferCapacity = 1)
        private val ended = MutableStateFlow(0)

        override fun isThere() = there

        override fun ask() {
            asked += 1
        }

        override fun askAfresh() {
            afresh += 1
        }

        override suspend fun askAndWait(atMost: Duration) {
            ask()
            val before = ended.value
            withTimeoutOrNull(atMost) { ended.first { it != before } }
        }

        override fun changes(): Flow<Unit> = changes

        override fun close() {
            closed = true
        }

        /** A reading ends, with these files that are new. Those Swift is done with. */
        suspend fun ends(vararg files: Pair<String, String>): Set<String> {
            val done = if (files.isEmpty()) emptySet() else take(files.toMap().mapValues { it.value.toByteArray() })
            ended.value += 1
            return done
        }
    }

    private val dispatcher = StandardTestDispatcher()
    private val fake = FakeLiftAppBridge()
    private val front = MutableSharedFlow<Unit>(extraBufferCapacity = 1)
    private var inFront = false
    private lateinit var link: Link
    private lateinit var model: LiftAppModel

    @BeforeTest
    fun setMain() = Dispatchers.setMain(dispatcher)

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun status(
        onboarded: Boolean,
        revision: Long = 0,
    ) = AppStatus(onboarded, revision, summary = null, today = "2026-12-26")

    /** The app opened, with Stadig Macro on the phone unless it isn't [there], and its first screen [drawn] at once. */
    private fun opened(
        onboarded: Boolean,
        there: Boolean = true,
        reads: Boolean = true,
        drawn: Boolean = true,
    ) {
        fake.statusAnswers += BridgeResult.Ok(status(onboarded))
        model =
            LiftAppModel(
                fake,
                { NOW },
                MutableStateFlow("Europe/Oslo"),
                {},
                CoroutineScope(dispatcher),
                FakeRestAlarm(),
                { inFront },
                front,
                linkToMacro =
                    if (reads) { take -> Link(take).also { link = it.apply { this.there = there } } } else null,
            )
        if (drawn) model.firstScreenIsDrawn()
    }

    private val shown get() = (model.state.value as? AppState.Ready)?.status

    private fun TestScope.comesToFront() {
        inFront = true
        front.tryEmit(Unit)
        runCurrent()
    }

    @Test
    fun theFirstPageDoesntWaitForMacro() =
        runTest(dispatcher) {
            opened(onboarded = true)
            runCurrent()
            assertEquals(status(onboarded = true), shown)
            assertEquals(1, link.asked)
            // What it brings goes the way of any other status, and the pages ask again.
            fake.sharedAnswers += BridgeResult.Ok(status(onboarded = true, revision = 1))
            link.ends("core/profile.json" to "{}")
            assertEquals(1, shown?.revision)
        }

    /** A closed Stadig Macro is a process to start, and on the same cores the first screen took longer for it. */
    @Test
    fun macroWaitsForTheFirstScreen() =
        runTest(dispatcher) {
            opened(onboarded = true, drawn = false)
            runCurrent()
            assertEquals(status(onboarded = true), shown)
            // Neither does the activity coming to the front bring it on, nor a change Stadig Macro tells of.
            comesToFront()
            link.changes.tryEmit(Unit)
            // Every start asks for the status twice, as the app is made and as it comes to the front: the second begins no reading of its own.
            fake.statusAnswers += BridgeResult.Ok(status(onboarded = true))
            model.refresh()
            advanceTimeBy(1_999)
            assertEquals(2, fake.statusCalls.size)
            assertEquals(0, link.asked)
            model.firstScreenIsDrawn()
            runCurrent()
            assertEquals(1, link.asked)
            // Once: a rotation has a first screen of its own.
            model.firstScreenIsDrawn()
            advanceUntilIdle()
            assertEquals(1, link.asked)
            comesToFront()
            assertEquals(2, link.asked)
        }

    /** By the same screen and the same two seconds, with a Stadig Macro on the phone or not, and with nobody set up. */
    @Test
    fun soDoesTheFirstRoundWithHealthConnect() =
        runTest(dispatcher) {
            for (onboarded in listOf(true, false)) {
                opened(onboarded, there = false, reads = onboarded, drawn = false)
                val round = launch { model.started() }
                advanceTimeBy(1_999)
                assertTrue(round.isActive, "Set up: $onboarded")
                model.firstScreenIsDrawn()
                runCurrent()
                assertTrue(round.isCompleted, "Set up: $onboarded")
                // What a later one is for has its start behind it.
                val later = launch { model.started() }
                runCurrent()
                assertTrue(later.isCompleted, "Set up: $onboarded")
                model.close()
            }
            opened(onboarded = true, reads = false, drawn = false)
            val round = launch { model.started() }
            advanceTimeBy(2_001)
            assertTrue(round.isCompleted, "There may be no first screen")
        }

    /** A start the system restored onto another tab than Today never says it's drawn. */
    @Test
    fun butNotForOneThatNeverComes() =
        runTest(dispatcher) {
            opened(onboarded = true, drawn = false)
            advanceTimeBy(1_999)
            assertEquals(0, link.asked)
            advanceTimeBy(2)
            assertEquals(1, link.asked)
        }

    @Test
    fun noReadingBeginsInAClosedApp() =
        runTest(dispatcher) {
            opened(onboarded = true, drawn = false)
            runCurrent()
            model.close()
            advanceUntilIdle()
            assertEquals(0, link.asked)
        }

    /** The first reading hands over all there is, which is what a restore asks for. */
    @Test
    fun aRestoreBeforeTheFirstScreenIsReadWithIt() =
        runTest(dispatcher) {
            opened(onboarded = true, drawn = false)
            runCurrent()
            fake.restoreAnswers +=
                BridgeResult.Ok(
                    RestoreAnswer(refused = null, records = 3, status = status(onboarded = true, revision = 1)),
                )
            model.restoreBackup("backup")
            runCurrent()
            assertEquals(0, link.asked + link.afresh)
            model.firstScreenIsDrawn()
            runCurrent()
            assertEquals(1, link.asked)
        }

    /** Setup's first page is what's waited for there, so nothing waits for it. */
    @Test
    fun setupReadsBeforeItsFirstPage() =
        runTest(dispatcher) {
            opened(onboarded = false, drawn = false)
            runCurrent()
            assertIs<AppState.Opening>(model.state.value)
            assertEquals(1, link.asked)
        }

    @Test
    fun aNewPersonWaitsASecondAtMost() =
        runTest(dispatcher) {
            opened(onboarded = false)
            advanceTimeBy(999)
            assertIs<AppState.Opening>(model.state.value)
            advanceTimeBy(2)
            assertEquals(status(onboarded = false), shown)
        }

    /** The reading's own status is the newer one: what it brought is in it. */
    @Test
    fun aNewPersonGoesOnWithWhatCame() =
        runTest(dispatcher) {
            opened(onboarded = false)
            advanceTimeBy(300)
            fake.sharedAnswers += BridgeResult.Ok(status(onboarded = false, revision = 1))
            link.ends("core/profile.json" to "{}")
            runCurrent()
            assertEquals(1, shown?.revision)
            advanceUntilIdle()
            assertEquals(1, shown?.revision, "The status from before the reading isn't put over it")
        }

    /** A reading that ends with nothing new ends the wait too, and only the first status is waited for. */
    @Test
    fun aReadingWithNothingInItEndsTheWait() =
        runTest(dispatcher) {
            opened(onboarded = false)
            advanceTimeBy(300)
            link.ends()
            runCurrent()
            assertEquals(status(onboarded = false), shown)
            model.refresh()
            runCurrent()
            assertEquals(1, link.asked, "The next status isn't the first")
        }

    @Test
    fun noWaitWithoutMacro() =
        runTest(dispatcher) {
            opened(onboarded = false, there = false)
            runCurrent()
            assertEquals(status(onboarded = false), shown)
        }

    /** The store has to open first, and then it's read as at any launch. */
    @Test
    fun nothingIsReadBeforeAStatusWorks() =
        runTest(dispatcher) {
            fake.statusAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            opened(onboarded = true)
            runCurrent()
            comesToFront()
            assertIs<AppState.Failed>(model.state.value)
            assertEquals(0, link.asked)
            model.refresh()
            runCurrent()
            assertEquals(1, link.asked)
        }

    private fun welcome(reused: Boolean) =
        BridgeResult.Ok(
            golden<OnboardingScreen>(
                "onboarding-screen.json",
            ).copy(step = "welcome", reusedProfile = reused, isLast = false),
        )

    private val health = MutableStateFlow(false)

    private fun TestScope.welcomed(): OnboardingViewModel {
        opened(onboarded = false)
        advanceTimeBy(1_001)
        fake.onboardingAnswers += welcome(reused = false)
        return OnboardingViewModel(model, null, { "en-GB" }, health).also { runCurrent() }
    }

    private suspend fun TestScope.aProfileComes() {
        fake.sharedAnswers += BridgeResult.Ok(status(onboarded = false, revision = 1))
        link.ends("core/profile.json" to "{}")
        runCurrent()
    }

    @Test
    fun aLateProfileReachesTheWelcome() =
        runTest(dispatcher) {
            val setup = welcomed()
            assertEquals(
                false,
                setup.state.value.screen
                    ?.reusedProfile,
            )
            fake.onboardingAnswers += welcome(reused = true)
            aProfileComes()
            assertEquals(
                true,
                setup.state.value.screen
                    ?.reusedProfile,
            )
            assertEquals(2, fake.onboardingCalls.size)
            assertEquals(fake.onboardingCalls.first(), fake.onboardingCalls.last(), "The first request, as it was")
        }

    /** Whether there's Health Connect is setup's own question and nothing the person has sent: the profile still has its first page to say. */
    @Test
    fun aLateProfileReachesTheWelcomeOnceHealthConnectIsKnown() =
        runTest(dispatcher) {
            val setup = welcomed()
            fake.onboardingAnswers += welcome(reused = false)
            health.value = true
            runCurrent()
            fake.onboardingAnswers += welcome(reused = true)
            aProfileComes()
            assertEquals(
                true,
                setup.state.value.screen
                    ?.reusedProfile,
            )
            assertEquals(listOf(false, true, true), fake.onboardingCalls.map { it.healthAvailable })
            assertEquals(listOf(null, null, null), fake.onboardingCalls.map { it.answers }, "Nobody has answered")
        }

    /** "Get started" before Swift has answered again would send the blank answers there were, over the profile that came. */
    @Test
    fun noWayOnWhileTheWelcomeIsAskedAgain() =
        runTest(dispatcher) {
            val setup = welcomed()
            fake.onboardingAnswers += welcome(reused = true)
            val answer = CompletableDeferred<Unit>()
            fake.onboardingHold = answer
            aProfileComes()
            setup.next(from = "welcome")
            runCurrent()
            assertEquals(2, fake.onboardingCalls.size)
            answer.complete(Unit)
            runCurrent()
            fake.onboardingAnswers += BridgeResult.Ok(welcome(reused = true).value.copy(step = "focus"))
            setup.next(from = "welcome")
            runCurrent()
            assertEquals(
                "focus",
                setup.state.value.screen
                    ?.step,
            )
        }

    /** A backup restored from the welcome ends setup, and the tabs' own saves are no news to it. */
    @Test
    fun aRestoreFromTheWelcomeEndsIt() =
        runTest(dispatcher) {
            welcomed()
            for (revision in 1L..2L) {
                fake.sharedAnswers += BridgeResult.Ok(status(onboarded = true, revision))
                link.ends("core/profile.json" to "{}")
                runCurrent()
            }
            assertEquals(1, fake.onboardingCalls.size)
        }

    /** Another reading that brings nothing new asks nothing: the revision is where it was. */
    @Test
    fun aReadingWithNoNewsLeavesTheWelcome() =
        runTest(dispatcher) {
            welcomed()
            fake.sharedAnswers += BridgeResult.Ok(status(onboarded = false))
            link.ends("core/calendar.json" to "{}")
            runCurrent()
            assertEquals(1, fake.onboardingCalls.size)
        }

    /** Made before the app has read where it stands, the first status there is brings nothing new, and what couldn't be read stays said. */
    @Test
    fun theFirstStatusIsNoNewsToTheWelcome() =
        runTest(dispatcher) {
            opened(onboarded = false, reads = false)
            fake.onboardingAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            fake.onboardingAnswers += welcome(reused = false)
            val setup = OnboardingViewModel(model, null, { "en-GB" })
            runCurrent()
            assertEquals(status(onboarded = false), shown)
            assertEquals(BridgeProblem.Unexpected, setup.state.value.problem)
            assertEquals(1, fake.onboardingCalls.size)
        }

    @Test
    fun butNotAPersonWhoHasGoneOn() =
        runTest(dispatcher) {
            val setup = welcomed()
            fake.onboardingAnswers += BridgeResult.Ok(welcome(reused = false).value.copy(step = "goals"))
            setup.next(from = "welcome")
            // Before Swift has answered, and after.
            aProfileComes()
            assertEquals(
                "goals",
                setup.state.value.screen
                    ?.step,
            )
            fake.sharedAnswers += BridgeResult.Ok(status(onboarded = false, revision = 2))
            link.ends("core/profile.json" to "{ }")
            runCurrent()
            assertEquals(2, fake.onboardingCalls.size)
            // Nor one who went on and came back: the welcome is the one their answers belong to.
            fake.onboardingAnswers += welcome(reused = false)
            setup.back()
            runCurrent()
            fake.sharedAnswers += BridgeResult.Ok(status(onboarded = false, revision = 3))
            link.ends("core/profile.json" to "{  }")
            runCurrent()
            assertEquals(3, fake.onboardingCalls.size)
        }

    @Test
    fun comingToTheFrontReads() =
        runTest(dispatcher) {
            opened(onboarded = true)
            runCurrent()
            comesToFront()
            assertEquals(2, link.asked)
            // While it's there, and not once it has gone.
            link.changes.tryEmit(Unit)
            runCurrent()
            assertEquals(3, link.asked)
            // Another window of Stadig Lift's is there still, beside the one that goes.
            model.leavesTheFront()
            link.changes.tryEmit(Unit)
            runCurrent()
            assertEquals(4, link.asked)
            inFront = false
            model.leavesTheFront()
            runCurrent()
            assertEquals(0, link.changes.subscriptionCount.value)
            comesToFront()
            assertEquals(5, link.asked)
            assertEquals(1, link.changes.subscriptionCount.value)
            model.close()
            runCurrent()
            assertTrue(link.closed)
            assertEquals(0, link.changes.subscriptionCount.value)
            comesToFront()
            assertEquals(5, link.asked)
        }

    /** The activity is in front before the model has begun to listen for that. */
    @Test
    fun oneMadeAsTheAppIsInFrontHearsOfChanges() =
        runTest(dispatcher) {
            inFront = true
            opened(onboarded = true)
            runCurrent()
            link.changes.tryEmit(Unit)
            runCurrent()
            assertEquals(2, link.asked)
        }

    @Test
    fun aFailedReadingSaysNothing() =
        runTest(dispatcher) {
            opened(onboarded = true)
            runCurrent()
            // The disk refuses one: it's handed over again, and the other isn't.
            fake.takesNot = setOf("core/profile.json")
            fake.sharedAnswers += BridgeResult.Ok(status(onboarded = true))
            assertEquals(
                setOf("core/life-modes.json"),
                link.ends("core/profile.json" to "{}", "core/life-modes.json" to "[]"),
            )
            // They're in, and couldn't be read: all of them again, or nothing would have them read before they change.
            fake.takesNot = emptySet()
            fake.sharedAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            assertEquals(emptySet(), link.ends("core/profile.json" to "{}"))
            runCurrent()
            assertNull(model.problem.value)
            assertEquals(status(onboarded = true), shown)
        }

    /**
     * What a restore leaves in the files is the later of the two by their dates, and one dated by a clock that was years ahead isn't Stadig
     * Macro's latest, whose own hasn't changed since. Also when what went in couldn't be read back.
     */
    @Test
    fun aRestoreReadsMacroAfresh() =
        runTest(dispatcher) {
            opened(onboarded = true)
            runCurrent()
            fake.restoreAnswers +=
                BridgeResult.Ok(
                    RestoreAnswer(refused = null, records = 3, status = status(onboarded = true, revision = 1)),
                )
            model.restoreBackup("backup")
            assertEquals(1, link.afresh)
            fake.statusAnswers += BridgeResult.Ok(status(onboarded = true, revision = 2))
            fake.restoreAnswers += BridgeResult.Ok(RestoreAnswer(refused = null, records = 0, status = null))
            model.restoreBackup("backup")
            runCurrent()
            assertEquals(2, link.afresh)
            // These changed nothing.
            fake.restoreAnswers +=
                BridgeResult.Ok(
                    RestoreAnswer("No backup", records = 0, status = status(onboarded = true, revision = 2)),
                )
            model.restoreBackup("backup")
            fake.restoreAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            model.restoreBackup("backup")
            assertEquals(2, link.afresh)
            assertEquals(1, link.asked)
        }

    /** Each by its path and with the bytes as they came, and then read once. */
    @Test
    fun theFilesAreTakenAndReadOnce() =
        runTest(dispatcher) {
            opened(onboarded = true)
            runCurrent()
            fake.sharedAnswers += BridgeResult.Ok(status(onboarded = true))
            link.ends("core/profile.json" to "{}", "core/life-modes.json" to "[]")
            assertEquals(listOf("core/profile.json" to "{}", "core/life-modes.json" to "[]"), fake.taken)
            assertEquals(listOf(StatusCall(NOW, "Europe/Oslo")), fake.sharedCalls)
        }

    @Test
    fun ownWritesAreTold() {
        var told = 0
        val writes = OwnWrites { told += 1 }
        writes.are(0)
        assertEquals(0, told)
        writes.are(2)
        writes.are(2)
        assertEquals(1, told, "Once for a call, however many files it wrote")
        writes.are(3)
        assertEquals(2, told)
    }

    /** The save is made by then, and its answer is what the person gets: Stadig Macro reads it the next time it's opened. */
    @Test
    fun aTellingThatFailsFailsNoCall() {
        var told = 0
        val writes =
            OwnWrites {
                told += 1
                throw SecurityException("No provider")
            }
        writes.are(1)
        writes.are(2)
        assertEquals(2, told)
    }

    @Test
    fun anInMemoryLaunchReadsNobody() =
        runTest(dispatcher) {
            opened(onboarded = false, reads = false)
            runCurrent()
            assertEquals(status(onboarded = false), shown, "And setup waits for nobody")
            comesToFront()
            inFront = false
            model.leavesTheFront()
            model.close()
            advanceUntilIdle()
            assertFalse(::link.isInitialized)
            assertTrue(fake.taken.isEmpty() && fake.sharedCalls.isEmpty())
        }

    private companion object {
        const val NOW = 1_798_300_000_000
    }
}
