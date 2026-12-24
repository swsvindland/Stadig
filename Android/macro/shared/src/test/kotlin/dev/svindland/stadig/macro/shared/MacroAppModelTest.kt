package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftThread
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.currentTime
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.withContext
import java.time.Instant
import java.time.ZoneId
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotSame
import kotlin.test.assertSame

/**
 * The app model over a fake bridge, in virtual time: that no call goes before the zone is known, that the clock and the zone
 * go in with every call, that the day moves with the app open, what the state is while it reads and when it can't, and which
 * model a launch gets.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroAppModelTest {
    private val fake = FakeMacroAppBridge()
    private val zone = MutableStateFlow<String?>(OSLO)

    /** What a model does before every call to have [zone] be the phone's. */
    private var checkZone: suspend () -> Unit = {}

    /** What the clock says at virtual time zero. */
    private var base = Instant.parse("2026-12-13T10:00:10Z").toEpochMilli()

    /** The model on the test's clock, on a scope the test doesn't wait for: it follows the zone for as long as it lives. */
    private fun TestScope.model() =
        MacroAppModel(
            fake,
            { base + currentTime },
            zone,
            { checkZone() },
            CoroutineScope(StandardTestDispatcher(testScheduler)),
        )

    private fun ok(
        onboarded: Boolean,
        revision: Long = 0,
        today: String = "2026-12-13",
        analysis: Long = 1,
    ) = BridgeResult.Ok(MacroAppStatus(onboarded, revision, analysis, today))

    /** The day of the clock in the zone it was given, as Swift answers. */
    private fun answerTheDay() {
        fake.statusOf = { call ->
            val day = Instant.ofEpochMilli(call.nowMillis).atZone(ZoneId.of(call.zoneId)).toLocalDate()
            MacroAppStatus(onboarded = true, revision = 0, analysis = 1, today = day.toString())
        }
    }

    private val MacroAppModel.today get() = (state.value as? MacroAppState.Ready)?.status?.today

    // The zone and the clock

    @Test
    fun theFirstCallWaitsForTheZone() =
        runTest {
            answerTheDay()
            zone.value = null
            val model = model()
            advanceUntilIdle()
            assertEquals(emptyList(), fake.statusCalls)
            assertEquals(MacroAppState.Opening, model.state.value)

            zone.value = OSLO
            advanceUntilIdle()
            assertEquals(listOf(OSLO), fake.statusCalls.map { it.zoneId })
            assertEquals("2026-12-13", model.today)
        }

    @Test
    fun theClockIsReadAfterTheZone() =
        runTest {
            answerTheDay()
            zone.value = null
            fake.onboardingAnswers += BridgeResult.Ok(OnboardingFixtures.screen("welcome"))
            val model = model()
            launch { model.onboarding(MacroOnboardingRequest("welcome", 0, null, "nb-NO")) }
            advanceTimeBy(5_000)
            zone.value = OSLO
            advanceUntilIdle()
            assertEquals(listOf(CallMoment(base + 5_000, OSLO)), fake.statusCalls)
            assertEquals(listOf(CallMoment(base + 5_000, OSLO)), fake.onboardingMoments)
        }

    @Test
    fun aNewZoneReadsTheStatusAgain() =
        runTest {
            answerTheDay()
            val model = model()
            advanceUntilIdle()
            zone.value = "Pacific/Kiritimati"
            advanceUntilIdle()
            assertEquals(listOf(OSLO, "Pacific/Kiritimati"), fake.statusCalls.map { it.zoneId })
            assertEquals("2026-12-14", model.today)
        }

    /** The zone can change between the first read taking it and the model starting to follow it. */
    @Test
    fun aZoneThatChangedDuringTheFirstReadIsNotMissed() =
        runTest {
            answerTheDay()
            fake.statusHold = CompletableDeferred()
            val model = MacroAppModel(fake, { base }, zone, {}, CoroutineScope(UnconfinedTestDispatcher(testScheduler)))
            zone.value = "Pacific/Kiritimati"
            fake.statusHold?.complete(Unit)
            advanceUntilIdle()
            assertEquals(listOf(OSLO, "Pacific/Kiritimati"), fake.statusCalls.map { it.zoneId })
            assertEquals("2026-12-14", model.today)
        }

    /**
     * The app slept through a flight: the zone it knows is the old one until the check has run. Reading the status can save a
     * check-in, so a read in the old zone could save next week's a day early.
     */
    @Test
    fun aReadWaitsForTheZoneToBeChecked() =
        runTest {
            answerTheDay()
            val model = model()
            advanceUntilIdle()

            val check = CompletableDeferred<Unit>()
            checkZone = {
                check.await()
                zone.value = "Pacific/Kiritimati"
            }
            model.refresh()
            advanceUntilIdle()
            assertEquals(listOf(OSLO), fake.statusCalls.map { it.zoneId })

            check.complete(Unit)
            advanceUntilIdle()
            assertEquals(
                setOf("Pacific/Kiritimati"),
                fake.statusCalls
                    .drop(1)
                    .map { it.zoneId }
                    .toSet(),
            )
            assertEquals("2026-12-14", model.today)
        }

    @Test
    fun setupsCallsWaitForTheZoneToBeChecked() =
        runTest {
            fake.statusOf = { MacroAppStatus(onboarded = false, revision = 0, analysis = 1, today = "2026-12-13") }
            fake.onboardingAnswers += BridgeResult.Ok(OnboardingFixtures.screen("welcome"))
            fake.completeAnswers += ok(onboarded = true)
            val model = model()
            advanceUntilIdle()

            findThePhoneIn("Asia/Tokyo")
            launch { model.onboarding(MacroOnboardingRequest("welcome", 0, null, "nb-NO")) }
            advanceUntilIdle()
            findThePhoneIn("Pacific/Kiritimati")
            launch { model.completeOnboarding(OnboardingFixtures.ANSWERS) }
            advanceUntilIdle()
            assertEquals(listOf("Asia/Tokyo", "Pacific/Kiritimati"), fake.onboardingMoments.map { it.zoneId })
        }

    /** The next check takes a second, and finds the phone in [id]. */
    private fun findThePhoneIn(id: String) {
        checkZone = {
            delay(1_000)
            zone.value = id
        }
    }

    @Test
    fun everyCallCarriesTheClockAndTheZone() =
        runTest {
            fake.statusAnswers += ok(onboarded = false)
            fake.onboardingAnswers += BridgeResult.Ok(OnboardingFixtures.screen("welcome"))
            fake.completeAnswers += ok(onboarded = true)
            val model = model()
            advanceUntilIdle()
            advanceTimeBy(1_000)
            model.onboarding(MacroOnboardingRequest("welcome", 0, null, "nb-NO"))
            advanceTimeBy(1_000)
            model.completeOnboarding(OnboardingFixtures.ANSWERS)
            assertEquals(
                listOf(CallMoment(base + 1_000, OSLO), CallMoment(base + 2_000, OSLO)),
                fake.onboardingMoments,
            )
            assertEquals(listOf(OnboardingFixtures.ANSWERS), fake.completeCalls)
        }

    @Test
    fun theDayMovesAtMidnightWithTheAppOpen() =
        runTest {
            answerTheDay()
            // 23:59:30 in Oslo.
            base = Instant.parse("2026-12-13T22:59:30Z").toEpochMilli()
            val model = model()
            runCurrent()
            assertEquals("2026-12-13", model.today)
            val following = follow(model)
            advanceTimeBy(30_000)
            runCurrent()
            assertEquals("2026-12-14", model.today)
            following.cancelAndJoin()
        }

    @Test
    fun theClockReadsOnceAMinuteUntilItsScopeEnds() =
        runTest {
            answerTheDay()
            val model = model()
            runCurrent()
            val following = follow(model)
            advanceTimeBy(300_000)
            runCurrent()
            // On the minute, from 10 seconds past one.
            assertEquals(
                (0 until 5).map { base + 50_000 + it * 60_000L },
                fake.statusCalls.drop(1).map { it.nowMillis },
            )
            following.cancelAndJoin()
            advanceTimeBy(300_000)
            assertEquals(6, fake.statusCalls.size)
        }

    /** Trying again is the person's: the page with the button for it would go and come back every minute. */
    @Test
    fun theClockLeavesAFailureAlone() =
        runTest {
            fake.statusAnswers += BridgeResult.Failed(BridgeProblem.NewerData)
            val model = model()
            runCurrent()
            val following = follow(model)
            advanceTimeBy(180_000)
            runCurrent()
            assertEquals(MacroAppState.Failed(BridgeProblem.NewerData), model.state.value)
            assertEquals(1, fake.statusCalls.size)

            // Once it opens, the clock is followed again.
            fake.statusAnswers += ok(onboarded = true)
            model.refresh()
            advanceTimeBy(60_000)
            runCurrent()
            assertEquals(3, fake.statusCalls.size)
            following.cancelAndJoin()
        }

    private fun TestScope.follow(model: MacroAppModel): Job = launch { model.followTheClock() }

    // What the state is

    @Test
    fun startsOpeningThenReady() =
        runTest {
            fake.statusAnswers += ok(onboarded = false)
            val model = model()
            assertEquals(MacroAppState.Opening, model.state.value)
            advanceUntilIdle()
            assertEquals(MacroAppState.Ready(MacroAppStatus(false, 0, 1, "2026-12-13")), model.state.value)
        }

    @Test
    fun aStoreThatWontOpenIsAProblemNotOnboarding() =
        runTest {
            fake.statusAnswers += BridgeResult.Failed(BridgeProblem.NewerData)
            val model = model()
            advanceUntilIdle()
            assertEquals(MacroAppState.Failed(BridgeProblem.NewerData), model.state.value)
        }

    @Test
    fun refreshAfterAFailureTriesAgain() =
        runTest {
            fake.statusAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            val model = model()
            advanceUntilIdle()
            fake.statusAnswers += ok(onboarded = true)
            fake.statusHold = CompletableDeferred()
            model.refresh()
            runCurrent()
            assertEquals(MacroAppState.Opening, model.state.value, "it shows that it's trying")
            fake.statusHold?.complete(Unit)
            advanceUntilIdle()
            assertEquals(ok(onboarded = true).value, (model.state.value as MacroAppState.Ready).status)
        }

    @Test
    fun aFailedReadWhileReadyKeepsReadyAndSaysSoOnce() =
        runTest {
            fake.statusAnswers += ok(onboarded = true)
            val model = model()
            advanceUntilIdle()
            val said = mutableListOf<BridgeProblem>()
            val listening = launch { model.problems.collect { said += it } }
            runCurrent()
            fake.statusAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            model.refresh()
            advanceUntilIdle()
            assertEquals(MacroAppState.Ready(ok(onboarded = true).value), model.state.value)
            assertEquals(listOf(BridgeProblem.Storage), said)
            listening.cancelAndJoin()
        }

    @Test
    fun aRefreshWhileOneIsUnderWayReadsOnceMoreAfterIt() =
        runTest {
            fake.statusAnswers += ok(onboarded = false)
            fake.statusHold = CompletableDeferred()
            val model = model()
            advanceUntilIdle()
            fake.statusAnswers += ok(onboarded = true, revision = 4)
            model.refresh()
            model.refresh()
            advanceUntilIdle()
            assertEquals(1, fake.statusCalls.size)
            fake.statusHold?.complete(Unit)
            advanceUntilIdle()
            assertEquals(2, fake.statusCalls.size)
            assertEquals(MacroAppState.Ready(ok(onboarded = true, revision = 4).value), model.state.value)
        }

    // Setup

    @Test
    fun completingSetsReady() =
        runTest {
            fake.statusAnswers += ok(onboarded = false)
            fake.completeAnswers += ok(onboarded = true, revision = 3)
            val model = model()
            advanceUntilIdle()
            model.completeOnboarding(OnboardingFixtures.ANSWERS)
            assertEquals(MacroAppState.Ready(ok(onboarded = true, revision = 3).value), model.state.value)
        }

    /** The screen that asked has gone by the time Swift has saved: what it saved is the state all the same. */
    @Test
    fun aFinishNobodyWaitsForIsStillTheState() =
        runTest {
            fake.statusAnswers += ok(onboarded = false)
            fake.completeAnswers += ok(onboarded = true, revision = 3)
            val hold = CompletableDeferred<Unit>().also { fake.completeHold = it }
            val model = model()
            advanceUntilIdle()
            val asking = launch { model.completeOnboarding(OnboardingFixtures.ANSWERS) }
            runCurrent()
            asking.cancelAndJoin()
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals(MacroAppState.Ready(ok(onboarded = true, revision = 3).value), model.state.value)
        }

    @Test
    fun aFailedCompletionLeavesTheStateAsItWas() =
        runTest {
            fake.statusAnswers += ok(onboarded = false)
            fake.completeAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            val model = model()
            advanceUntilIdle()
            assertEquals(
                BridgeResult.Failed(BridgeProblem.Storage),
                model.completeOnboarding(OnboardingFixtures.ANSWERS),
            )
            assertEquals(MacroAppState.Ready(ok(onboarded = false).value), model.state.value)
        }

    @Test
    fun skippingOnboardingFinishesWithOneGoal() =
        runTest {
            fake.statusAnswers += ok(onboarded = false)
            fake.onboardingAnswers +=
                BridgeResult.Ok(OnboardingFixtures.screen("welcome", OnboardingFixtures.FRESH))
            fake.completeAnswers += ok(onboarded = true, revision = 2)
            val model = model()
            advanceUntilIdle()
            model.skipOnboarding()
            assertEquals(listOf(OnboardingFixtures.FRESH.copy(goals = listOf("stronger"))), fake.completeCalls)
            assertEquals(MacroAppState.Ready(ok(onboarded = true, revision = 2).value), model.state.value)
        }

    @Test
    fun skippingThatFailsIsTheState() =
        runTest {
            fake.statusAnswers += ok(onboarded = false)
            fake.onboardingAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            val model = model()
            advanceUntilIdle()
            model.skipOnboarding()
            assertEquals(MacroAppState.Failed(BridgeProblem.Unexpected), model.state.value)
        }

    // Writes, and the analysis after them

    private val tap =
        MacroAgainRequest("0B9A2C7E-5D1F-4E86-9C3A-7F20D4B1E6A5", null, 1, MacroAgain.CHIP, listOf("oats"), null)

    /** A receipt whose status is [revision] writes in, before anything has been analysed for it. */
    private fun receipt(revision: Long) =
        BridgeResult.Ok(LogFixtures.DELETED.copy(status = ok(onboarded = true, revision = revision).value))

    private fun failed(
        doing: MacroDoing,
        name: String?,
    ) = MacroOutcome.Failed(MacroTap(doing, name), BridgeProblem.Storage)

    /** What [model]'s writes came to, as the app's one line gets them, from now until the test ends. */
    private fun TestScope.outcomes(model: MacroAppModel): List<MacroOutcome> =
        mutableListOf<MacroOutcome>().also { said -> backgroundScope.launch { model.outcomes.collect { said += it } } }

    /** Lets a model read its first status, three writes in. */
    private fun TestScope.readyModel(): MacroAppModel {
        fake.statusAnswers += ok(onboarded = true, revision = 3)
        return model().also { runCurrent() }
    }

    @Test
    fun aWritesStatusIsTheStateAtOnceAndTheAnalysisFollows() =
        runTest {
            val model = readyModel()
            fake.receipts += receipt(revision = 4)
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            assertEquals(receipt(revision = 4), model.logAgain(tap, OATS))
            assertEquals(listOf<Pair<Any, CallMoment>>(tap to CallMoment(base, OSLO)), fake.writes)
            assertEquals(MacroAppState.Ready(ok(onboarded = true, revision = 4).value), model.state.value)
            advanceTimeBy(150)
            assertEquals(emptyList(), fake.settleCalls)
            runCurrent()
            assertEquals(listOf(CallMoment(base + 150, OSLO)), fake.settleCalls)
            assertEquals(MacroAppState.Ready(ok(onboarded = true, revision = 4, analysis = 2).value), model.state.value)
        }

    @Test
    fun oneAnalysisFollowsARunOfWrites() =
        runTest {
            val model = readyModel()
            fake.settleAnswers += ok(onboarded = true, revision = 6, analysis = 2)
            fake.receipts += receipt(revision = 4)
            model.logAgain(tap, OATS)
            advanceTimeBy(100)
            fake.receipts += receipt(revision = 5)
            model.deleteFoods(LogFixtures.TWO_FOODS, "Breakfast")
            advanceTimeBy(100)
            fake.receipts += receipt(revision = 6)
            model.undo(8)
            advanceUntilIdle()
            assertEquals(listOf<Any>(tap, LogFixtures.TWO_FOODS, 8), fake.writes.map { it.first })
            assertEquals(listOf(CallMoment(base + 350, OSLO)), fake.settleCalls)
        }

    /** The screen that was tapped has gone by the time Swift has saved: what it saved is the state, and is analysed, all the same. */
    @Test
    fun aWriteNobodyWaitsForIsStillTheState() =
        runTest {
            val model = readyModel()
            fake.receipts += receipt(revision = 4)
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            val outcomes = outcomes(model)
            val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
            val asking = launch { model.logAgain(tap, OATS) }
            runCurrent()
            asking.cancelAndJoin()
            assertEquals(emptyList(), outcomes)
            hold.complete(Unit)
            runCurrent()
            assertEquals(MacroAppState.Ready(ok(onboarded = true, revision = 4).value), model.state.value)
            // With its Undo, which nobody else has now.
            assertEquals(listOf<MacroOutcome>(MacroOutcome.Done(receipt(revision = 4).value)), outcomes)
            advanceUntilIdle()
            assertEquals(1, fake.settleCalls.size)
        }

    /** The twin of the one above: a sheet closed on Save would otherwise take the news that nothing was saved with it. */
    @Test
    fun aFailedWriteNobodyWaitsForIsStillSaid() =
        runTest {
            val model = readyModel()
            val outcomes = outcomes(model)
            val before = model.state.value
            fake.receipts += BridgeResult.Failed(BridgeProblem.Storage)
            val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
            val asking = launch { model.logAgain(tap, OATS) }
            runCurrent()
            asking.cancelAndJoin()
            hold.complete(Unit)
            runCurrent()
            assertEquals(before, model.state.value)
            assertEquals(listOf<MacroOutcome>(failed(MacroDoing.SAVE, OATS)), outcomes)
        }

    /** The app's one line says them all, in order and once each, and the page that asked has its own answer as well. */
    @Test
    fun everyWritesOutcomeIsSaidOnce() =
        runTest {
            val model = readyModel()
            val outcomes = outcomes(model)
            val problems = mutableListOf<BridgeProblem>()
            backgroundScope.launch { model.problems.collect { problems += it } }
            val status = receipt(revision = 3).value.status
            val notSaved = LogFixtures.DELETED.copy(kind = MacroReceipts.NOT_SAVED, undo = null, status = status)
            val storage = BridgeResult.Failed(BridgeProblem.Storage)
            fake.receipts += listOf(BridgeResult.Ok(notSaved), storage, storage, storage, receipt(revision = 4))
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            assertEquals(BridgeResult.Ok(notSaved), model.logAgain(tap, OATS))
            assertEquals(storage, model.logAgain(tap, null))
            assertEquals(storage, model.deleteFoods(LogFixtures.TWO_FOODS, "Breakfast"))
            assertEquals(storage, model.undo(8))
            assertEquals(receipt(revision = 4), model.logAgain(tap, OATS))
            advanceUntilIdle()
            assertEquals(
                listOf(
                    MacroOutcome.Done(notSaved),
                    failed(MacroDoing.SAVE, null),
                    failed(MacroDoing.DELETE, "Breakfast"),
                    failed(MacroDoing.UNDO, null),
                    MacroOutcome.Done(receipt(revision = 4).value),
                ),
                outcomes,
            )
            assertEquals(emptyList(), problems, "a write's failure isn't a read's too")
        }

    /** Two taps that sent one action are one food logged, and are said once. */
    @Test
    fun anActionSentTwiceIsSaidOnce() =
        runTest {
            val model = readyModel()
            val outcomes = outcomes(model)
            val first = receipt(revision = 4).value
            fake.receipts += listOf(BridgeResult.Ok(first), BridgeResult.Ok(first.copy(repeated = true)))
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            model.logAgain(tap, OATS)
            assertEquals(BridgeResult.Ok(first.copy(repeated = true)), model.logAgain(tap, OATS))
            advanceUntilIdle()
            assertEquals(listOf<MacroOutcome>(MacroOutcome.Done(first)), outcomes)
        }

    /** While the app's one line is being made again (a rotation), nobody collects. */
    @Test
    fun anOutcomeWaitsForWhoeverSaysIt() =
        runTest {
            val model = readyModel()
            fake.receipts += BridgeResult.Failed(BridgeProblem.Storage)
            model.logAgain(tap, OATS)
            advanceUntilIdle()
            val first = outcomes(model)
            runCurrent()
            assertEquals(listOf<MacroOutcome>(failed(MacroDoing.SAVE, OATS)), first)
        }

    @Test
    fun aFailedWriteLeavesTheStateAndWhatWasWaitingStillGoes() =
        runTest {
            val model = readyModel()
            val before = model.state.value
            fake.receipts += BridgeResult.Failed(BridgeProblem.Storage)
            assertEquals(BridgeResult.Failed(BridgeProblem.Storage), model.logAgain(tap, OATS))
            advanceUntilIdle()
            assertEquals(before, model.state.value)
            assertEquals(emptyList(), fake.settleCalls)

            fake.receipts += listOf(receipt(revision = 4), BridgeResult.Failed(BridgeProblem.Storage))
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            model.logAgain(tap, OATS)
            model.logAgain(tap, OATS)
            advanceUntilIdle()
            assertEquals(1, fake.settleCalls.size)
        }

    /** The analysis reads and works out as much as there is to: it doesn't go in front of a write Swift has yet to answer. */
    @Test
    fun aWaitingAnalysisDoesntGoDuringAWrite() =
        runTest {
            val model = readyModel()
            fake.receipts += listOf(receipt(revision = 4), receipt(revision = 5))
            fake.settleAnswers += ok(onboarded = true, revision = 5, analysis = 2)
            model.logAgain(tap, OATS)
            advanceTimeBy(100)
            val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
            launch { model.logAgain(tap, OATS) }
            advanceTimeBy(1_000)
            assertEquals(emptyList(), fake.settleCalls)
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals(listOf(CallMoment(base + 1_250, OSLO)), fake.settleCalls)
        }

    /** Each sets one going when it's answered, and the second takes the first's place. */
    @Test
    fun twoWritesAtOnceHaveOneAnalysis() =
        runTest {
            val model = readyModel()
            fake.receipts += listOf(receipt(revision = 4), receipt(revision = 5))
            fake.settleAnswers += ok(onboarded = true, revision = 5, analysis = 2)
            val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
            launch { model.logAgain(tap, OATS) }
            launch { model.deleteFoods(LogFixtures.TWO_FOODS, "Breakfast") }
            runCurrent()
            assertEquals(2, fake.writes.size)
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals(1, fake.settleCalls.size)
            assertEquals(MacroAppState.Ready(ok(onboarded = true, revision = 5, analysis = 2).value), model.state.value)
        }

    /** The phone found in another zone by the check: the write, and the analysis after it, are for that one, at the time by then. */
    @Test
    fun aWriteAndItsAnalysisWaitForTheZoneToBeChecked() =
        runTest {
            fake.statusOf = { MacroAppStatus(onboarded = true, revision = 4, analysis = 1, today = "2026-12-13") }
            val model = model().also { runCurrent() }
            fake.receipts += receipt(revision = 4)
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            findThePhoneIn("Asia/Tokyo")
            model.logAgain(tap, OATS)
            assertEquals(listOf(CallMoment(base + 1_000, "Asia/Tokyo")), fake.writes.map { it.second })
            findThePhoneIn("Pacific/Kiritimati")
            advanceUntilIdle()
            assertEquals(listOf(CallMoment(base + 2_150, "Pacific/Kiritimati")), fake.settleCalls)
        }

    /**
     * One under way isn't taken back, and the write made meanwhile gets its own. Swift answers one at a time, in the order asked,
     * and that's the order the state follows: the analysis's answer, from before the write, doesn't come after the write's.
     */
    @Test
    fun aWriteDuringAnAnalysisHasOneOfItsOwn() =
        runTest {
            val model = readyModel()
            fake.receipts += listOf(receipt(revision = 4), receipt(revision = 5))
            fake.settleAnswers +=
                listOf(
                    ok(onboarded = true, revision = 4, analysis = 2),
                    ok(onboarded = true, revision = 5, analysis = 3),
                )
            val settling = CompletableDeferred<Unit>().also { fake.settleHold = it }
            model.logAgain(tap, OATS)
            advanceTimeBy(151)
            assertEquals(1, fake.settleCalls.size)

            val writing = CompletableDeferred<Unit>().also { fake.writeHold = it }
            launch { model.logAgain(tap, OATS) }
            runCurrent()
            assertEquals(2, fake.writes.size)
            assertEquals(MacroAppState.Ready(ok(onboarded = true, revision = 4).value), model.state.value)
            settling.complete(Unit)
            runCurrent()
            assertEquals(MacroAppState.Ready(ok(onboarded = true, revision = 4, analysis = 2).value), model.state.value)
            writing.complete(Unit)
            runCurrent()
            assertEquals(MacroAppState.Ready(ok(onboarded = true, revision = 5).value), model.state.value)
            advanceUntilIdle()
            assertEquals(2, fake.settleCalls.size)
            assertEquals(MacroAppState.Ready(ok(onboarded = true, revision = 5, analysis = 3).value), model.state.value)
        }

    @Test
    fun anAnalysisThatFailsKeepsReadyAndSaysSo() =
        runTest {
            val model = readyModel()
            val said = mutableListOf<BridgeProblem>()
            val listening = launch { model.problems.collect { said += it } }
            fake.receipts += receipt(revision = 4)
            fake.settleAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            model.logAgain(tap, OATS)
            advanceUntilIdle()
            assertEquals(MacroAppState.Ready(ok(onboarded = true, revision = 4).value), model.state.value)
            assertEquals(listOf(BridgeProblem.Storage), said)
            listening.cancelAndJoin()
        }

    @Test
    fun aModelLetGoAnalysesNothing() =
        runTest {
            val model = readyModel()
            fake.receipts += receipt(revision = 4)
            model.logAgain(tap, OATS)
            model.close()
            advanceUntilIdle()
            assertEquals(emptyList(), fake.settleCalls)
        }

    /** What it wrote is in a store nobody shows any more: no state, no line and no analysis, but the page that asked has its answer. */
    @Test
    fun aModelLetGoDuringAWritePublishesNothing() =
        runTest {
            val model = readyModel()
            val outcomes = outcomes(model)
            val before = model.state.value
            fake.receipts += receipt(revision = 4)
            val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
            val answer = async { model.logAgain(tap, OATS) }
            runCurrent()
            model.close()
            hold.complete(Unit)
            advanceUntilIdle()
            runCurrent()
            assertEquals(receipt(revision = 4), answer.await())
            assertEquals(before, model.state.value)
            assertEquals(emptyList(), outcomes)
            assertEquals(emptyList(), fake.settleCalls)
        }

    @Test
    fun aModelLetGoDuringAnAnalysisPublishesNothing() =
        runTest {
            val model = readyModel()
            fake.receipts += receipt(revision = 4)
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            val hold = CompletableDeferred<Unit>().also { fake.settleHold = it }
            model.logAgain(tap, OATS)
            advanceTimeBy(151)
            assertEquals(1, fake.settleCalls.size)
            model.close()
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals(MacroAppState.Ready(ok(onboarded = true, revision = 4).value), model.state.value)
        }

    /** Its analysis was about to go, and waited for the zone. */
    @Test
    fun aModelLetGoWhileItsAnalysisWaitsNeverCalls() =
        runTest {
            val model = readyModel()
            fake.receipts += receipt(revision = 4)
            model.logAgain(tap, OATS)
            findThePhoneIn(OSLO)
            advanceTimeBy(500)
            model.close()
            advanceUntilIdle()
            assertEquals(emptyList(), fake.settleCalls)
        }

    @Test
    fun aDayOfTheLogIsForTheMomentAndTheZone() =
        runTest {
            val model = readyModel()
            fake.dayAnswers += BridgeResult.Ok(LogFixtures.YESTERDAY)
            advanceTimeBy(2_000)
            assertEquals(BridgeResult.Ok(LogFixtures.YESTERDAY), model.logDay(LogFixtures.YESTERDAYS_REQUEST))
            assertEquals(listOf(LogFixtures.YESTERDAYS_REQUEST to CallMoment(base + 2_000, OSLO)), fake.dayCalls)
        }

    @Test
    fun plansPagesAreForTheMomentAndTheZone() =
        runTest {
            val model = readyModel()
            fake.planAnswers += BridgeResult.Ok(PlanFixtures.RUNNING)
            fake.replanAnswers += List(2) { BridgeResult.Ok(PlanFixtures.REPLAN) }
            fake.chooserAnswers += BridgeResult.Ok(PlanFixtures.CHOOSER)
            advanceTimeBy(2_000)
            assertEquals(BridgeResult.Ok(PlanFixtures.RUNNING), model.plan())
            val offer = checkNotNull(PlanFixtures.REPLAN.offer).id
            assertEquals(BridgeResult.Ok(PlanFixtures.REPLAN), model.replan(held = null))
            assertEquals(BridgeResult.Ok(PlanFixtures.REPLAN), model.replan(held = offer))
            assertEquals(BridgeResult.Ok(PlanFixtures.CHOOSER), model.phaseChooser(over = offer))

            val moment = CallMoment(base + 2_000, OSLO)
            assertEquals(listOf(moment), fake.planCalls)
            assertEquals(
                listOf(MacroReplanRequest(null) to moment, MacroReplanRequest(offer) to moment),
                fake.replanCalls,
            )
            assertEquals(listOf(MacroChooserRequest(offer) to moment), fake.chooserCalls)
        }

    // The sample person

    private val seed =
        MacroDebugSeed(
            sample = true,
            plan = true,
            today = false,
            ownTargets = false,
            imperial = false,
            processed = false,
            emptyYesterday = false,
            noMeals = false,
            upcoming = false,
            longHistoryYears = null,
        )

    @Test
    fun seedingIsForTheMomentAndTheZoneAndIsTheStateAfter() =
        runTest {
            fake.statusAnswers += ok(onboarded = false)
            fake.seedAnswers += ok(onboarded = true, revision = 9)
            val model = model()
            advanceUntilIdle()
            model.debugSeed(seed)
            assertEquals(listOf(seed to fake.statusCalls.last()), fake.seedCalls)
            assertEquals(MacroAppState.Ready(ok(onboarded = true, revision = 9).value), model.state.value)
        }

    @Test
    fun seedingThatFailsIsTheState() =
        runTest {
            fake.statusAnswers += ok(onboarded = false)
            fake.seedAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            val model = model()
            advanceUntilIdle()
            model.debugSeed(seed)
            assertEquals(MacroAppState.Failed(BridgeProblem.Unexpected), model.state.value)
        }

    @Test
    fun aModelLetGoWhileSeedingPublishesNothing() =
        runTest {
            fake.statusAnswers += ok(onboarded = false)
            fake.seedAnswers += ok(onboarded = true, revision = 9)
            val model = model()
            advanceUntilIdle()
            val before = model.state.value
            val hold = CompletableDeferred<Unit>().also { fake.seedHold = it }
            launch { model.debugSeed(seed) }
            runCurrent()
            model.close()
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals(before, model.state.value)
        }

    // Letting go

    private suspend fun swiftThreadIdle() = withContext(SwiftThread.dispatcher) {}

    @Test
    fun closingStopsFollowingTheZoneAndFreesTheBridge() =
        runTest {
            answerTheDay()
            val model = model()
            advanceUntilIdle()
            model.close()
            zone.value = "America/New_York"
            model.refresh()
            advanceUntilIdle()
            swiftThreadIdle()
            assertEquals(1, fake.statusCalls.size)
            assertEquals(1, fake.closed)
        }

    @Test
    fun aModelLetGoWhileReadingPublishesNothing() =
        runTest {
            answerTheDay()
            fake.statusHold = CompletableDeferred()
            val model = model()
            advanceUntilIdle()
            model.close()
            fake.statusHold?.complete(Unit)
            advanceUntilIdle()
            assertEquals(MacroAppState.Opening, model.state.value)
        }

    @Test
    fun aModelLetGoWhileItWaitsForTheZoneNeverCalls() =
        runTest {
            answerTheDay()
            zone.value = null
            val model = model()
            advanceUntilIdle()
            model.close()
            zone.value = OSLO
            advanceUntilIdle()
            assertEquals(emptyList(), fake.statusCalls)
            assertEquals(MacroAppState.Opening, model.state.value)
        }

    @Test
    fun skippingOnAModelLetGoPublishesNothing() =
        runTest {
            fake.statusAnswers += ok(onboarded = false)
            val model = model()
            advanceUntilIdle()
            val before = model.state.value

            fake.onboardingAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            val screen = CompletableDeferred<Unit>().also { fake.onboardingHold = it }
            launch { model.skipOnboarding() }
            fake.onboardingAnswers += BridgeResult.Ok(OnboardingFixtures.screen("welcome", OnboardingFixtures.FRESH))
            fake.completeAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            val finish = CompletableDeferred<Unit>().also { fake.completeHold = it }
            launch { model.skipOnboarding() }
            runCurrent()

            model.close()
            screen.complete(Unit)
            finish.complete(Unit)
            advanceUntilIdle()
            assertEquals(before, model.state.value)
        }

    // One model a process

    private class Built(
        val choice: MacroStoreChoice,
        val bridge: FakeMacroAppBridge,
    )

    private fun TestScope.models(built: MutableList<Built>) =
        MacroModels { choice ->
            val bridge = FakeMacroAppBridge().apply { statusAnswers += ok(onboarded = false) }
            built += Built(choice, bridge)
            MacroAppModel(bridge, { base }, zone, {}, CoroutineScope(StandardTestDispatcher(testScheduler)))
        }

    @Test
    fun aRecreateKeepsTheModelItHas() =
        runTest {
            val built = mutableListOf<Built>()
            val models = models(built)
            val first = models.model(MacroStoreChoice.InMemory, freshLaunch = true)
            assertSame(first, models.model(MacroStoreChoice.InMemory, freshLaunch = false))
            assertSame(first, models.model(MacroStoreChoice.File, freshLaunch = false))
            assertEquals(1, built.size)
        }

    @Test
    fun aFreshInMemoryLaunchGetsAFreshModel() =
        runTest {
            val built = mutableListOf<Built>()
            val models = models(built)
            val first = models.model(MacroStoreChoice.InMemory, freshLaunch = true)
            assertNotSame(first, models.model(MacroStoreChoice.InMemory, freshLaunch = true))
            swiftThreadIdle()
            assertEquals(listOf(1, 0), built.map { it.bridge.closed })
        }

    @Test
    fun aFreshFileLaunchKeepsTheFileModelButReopensOverAMemoryOne() =
        runTest {
            val built = mutableListOf<Built>()
            val models = models(built)
            val file = models.model(MacroStoreChoice.File, freshLaunch = true)
            assertSame(file, models.model(MacroStoreChoice.File, freshLaunch = true))
            val memory = models.model(MacroStoreChoice.InMemory, freshLaunch = true)
            assertNotSame(memory, models.model(MacroStoreChoice.File, freshLaunch = true))
            assertEquals(
                listOf(MacroStoreChoice.File, MacroStoreChoice.InMemory, MacroStoreChoice.File),
                built.map { it.choice },
            )
            swiftThreadIdle()
            assertEquals(listOf(1, 1, 0), built.map { it.bridge.closed })
        }

    private companion object {
        const val OSLO = "Europe/Oslo"

        /** What the page calls the food tapped. */
        const val OATS = "Oats"
    }
}
