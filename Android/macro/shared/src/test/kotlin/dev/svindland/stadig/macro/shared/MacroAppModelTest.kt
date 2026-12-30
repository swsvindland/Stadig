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
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.toList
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
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertNotSame
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue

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
    ) = BridgeResult.Ok(MacroAppStatus(onboarded, revision, analysis, today, supplements = false))

    /** The day of the clock in the zone it was given, as Swift answers. */
    private fun answerTheDay() {
        fake.statusOf = { call ->
            val day = Instant.ofEpochMilli(call.nowMillis).atZone(ZoneId.of(call.zoneId)).toLocalDate()
            MacroAppStatus(onboarded = true, revision = 0, analysis = 1, today = day.toString(), supplements = false)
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

    /** By the count of it the pages that search ask again, so it moves for other lists and for nothing else. */
    @Test
    fun otherListsAreCounted() =
        runTest {
            answerTheDay()
            val model = model()
            val nothing = ScanFixtures.catalogsOpened(changed = false)
            for ((answer, count) in listOf(
                BridgeResult.Ok(nothing) to 0,
                BridgeResult.Ok(nothing.copy(foods = true, changed = true)) to 1,
                BridgeResult.Failed(BridgeProblem.Storage) to 1,
                BridgeResult.Ok(nothing.copy(foods = true)) to 1,
                BridgeResult.Ok(nothing.copy(changed = true)) to 2,
            )) {
                fake.catalogAnswers += answer
                val given = async { model.openCatalogs() }
                advanceUntilIdle()
                assertEquals(answer, given.await())
                assertEquals(count, model.catalogs.value, "after $answer")
            }
        }

    /** A process can live for days: the phone may have another language by the next start, and the files another place. */
    @Test
    fun whereTheCatalogsAreIsAskedAtEachOpening() =
        runTest {
            answerTheDay()
            var now = MacroCatalogsOpen(foods = null, supplements = null, region = "NO")
            val packs =
                object : CatalogPacks by NoCatalogs {
                    override suspend fun path(catalog: Catalog) =
                        if (catalog == Catalog.FOODS) now.foods else now.supplements
                }
            val scope = CoroutineScope(StandardTestDispatcher(testScheduler))
            val model =
                MacroAppModel(fake, { base }, zone, { checkZone() }, scope, packs = packs, region = { now.region })
            val opened = ScanFixtures.catalogsOpened()
            repeat(2) { fake.catalogAnswers += BridgeResult.Ok(opened) }
            launch { val _ = model.openCatalogs() }
            advanceUntilIdle()
            val turn = CompletableDeferred<Unit>()
            checkZone = { turn.await() }
            launch { val _ = model.openCatalogs() }
            advanceUntilIdle()
            // Until the call goes, and not only until it's asked for.
            val later = MacroCatalogsOpen("/packs/2/off.db", "/packs/2/supplements.db", region = "GB")
            now = later
            turn.complete(Unit)
            advanceUntilIdle()
            assertEquals(listOf(MacroCatalogsOpen(null, null, region = "NO"), later), fake.catalogCalls)
            assertEquals(2, model.catalogs.value)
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
            fake.statusOf =
                {
                    MacroAppStatus(
                        onboarded = false,
                        revision = 0,
                        analysis = 1,
                        today = "2026-12-13",
                        supplements = false,
                    )
                }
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
            assertEquals(
                MacroAppState.Ready(MacroAppStatus(false, 0, 1, "2026-12-13", supplements = false)),
                model.state.value,
            )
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

    // What failed while the app was open

    @Test
    fun aFailedReadWhileReadyKeepsReadyAndIsThereToSay() =
        runTest {
            val model = readyModel()
            fake.statusAnswers += STORAGE
            model.refresh()
            advanceUntilIdle()
            assertEquals(MacroAppState.Ready(ok(onboarded = true, revision = 3).value), model.state.value)
            assertEquals(BridgeProblem.Storage, model.problem.value?.problem)
            assertNull(assertNotNull(model.problem.value).tap, "nothing the person did is lost")
        }

    @Test
    fun aFailedReadIsOverOnceOneWorks() =
        runTest {
            val model = readyModel()
            fake.statusAnswers += STORAGE
            model.refresh()
            advanceUntilIdle()
            assertNotNull(model.problem.value)
            fake.statusAnswers += ok(onboarded = true, revision = 3)
            model.tryAgain()
            advanceUntilIdle()
            assertNull(model.problem.value)
            assertEquals(3, fake.statusCalls.size)
        }

    /** What was logged brings the newest status there is, so there's nothing left of the read to try again. */
    @Test
    fun aFailedReadIsOverOnceAWriteBringsTheStatus() =
        runTest {
            val model = readyModel()
            fake.statusAnswers += STORAGE
            model.refresh()
            advanceUntilIdle()
            assertNotNull(model.problem.value)
            fake.receipts += receipt(revision = 4)
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            model.logAgain(tap, OATS)
            assertNull(model.problem.value)
        }

    /** The clock reads each minute. Dismissed, it isn't back a minute later, until a read has worked and another fails. */
    @Test
    fun aStoreThatGoesOnFailingIsSaidOnce() =
        runTest {
            val model = readyModel()
            backgroundScope.launch { model.followTheClock() }
            fake.statusAnswers += listOf(STORAGE, STORAGE)
            advanceTimeBy(50_001)
            assertNotNull(model.problem.value)
            model.dismiss()
            advanceTimeBy(60_000)
            assertEquals(3, fake.statusCalls.size)
            assertNull(model.problem.value)

            fake.statusAnswers += listOf(ok(onboarded = true, revision = 3), STORAGE)
            advanceTimeBy(60_000)
            assertNull(model.problem.value)
            advanceTimeBy(60_000)
            assertEquals(5, fake.statusCalls.size)
            assertNotNull(model.problem.value)
        }

    /** Coming back to the app reads for the person, who is told whatever the clock has found. */
    @Test
    fun aReadSomeoneAskedForIsSaidEachTimeItFails() =
        runTest {
            val model = readyModel()
            fake.statusAnswers += listOf(STORAGE, STORAGE)
            model.refresh()
            advanceUntilIdle()
            model.dismiss()
            model.refresh()
            advanceUntilIdle()
            assertNotNull(model.problem.value)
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

    /** A press on Try again, under what is said. */
    private fun MacroAppModel.tryAgain() = tryAgain(assertNotNull(problem.value))

    private fun MacroAppModel.dismiss() = dismiss(assertNotNull(problem.value))

    // Writes, and the analysis after them

    private val tap =
        MacroAgainRequest("0B9A2C7E-5D1F-4E86-9C3A-7F20D4B1E6A5", null, 1, MacroAgain.CHIP, listOf("oats"), null)

    /** A receipt whose status is [revision] writes in, before anything has been analysed for it. */
    private fun receipt(revision: Long) =
        BridgeResult.Ok(LogFixtures.DELETED.copy(status = ok(onboarded = true, revision = revision).value))

    /** What there is to say of what wasn't done. */
    private val MacroAppModel.unsaved get() = problem.value?.tap

    /** The receipt there is to say. */
    private val MacroAppModel.receipt get() = news.value?.receipt

    private val oats = MacroTap(MacroDoing.SAVE, OATS)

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
            val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
            val asking = launch { model.logAgain(tap, OATS) }
            runCurrent()
            asking.cancelAndJoin()
            assertNull(model.news.value)
            hold.complete(Unit)
            runCurrent()
            assertEquals(MacroAppState.Ready(ok(onboarded = true, revision = 4).value), model.state.value)
            // With its Undo, which nobody else has now.
            assertEquals(receipt(revision = 4).value, model.receipt)
            advanceUntilIdle()
            assertEquals(1, fake.settleCalls.size)
        }

    /** The twin of the one above: a sheet closed on Save would otherwise take the news that nothing was saved with it. */
    @Test
    fun aFailedWriteNobodyWaitsForIsStillThereToSay() =
        runTest {
            val model = readyModel()
            val before = model.state.value
            fake.receipts += BridgeResult.Failed(BridgeProblem.Storage)
            val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
            val asking = launch { model.logAgain(tap, OATS) }
            runCurrent()
            asking.cancelAndJoin()
            hold.complete(Unit)
            runCurrent()
            assertEquals(before, model.state.value)
            assertEquals(oats, model.unsaved)
        }

    // What a write came to is there until it's said: the three ways one was lost while it was sent to whoever listened

    /** The root had been handed it, and went (a rotation) before its turn to show it came. */
    @Test
    fun aFailureIsThereAfterWhoeverSaysItWentBeforeItsTurn() =
        runTest {
            val model = readyModel()
            val said = mutableListOf<MacroProblem?>()
            val first = launch { model.problem.collect { said += it } }
            runCurrent()
            fake.receipts += STORAGE
            launch(UnconfinedTestDispatcher(testScheduler)) {
                model.logAgain(tap, OATS)
                first.cancel()
            }
            runCurrent()
            assertEquals(listOf<MacroProblem?>(null), said, "it never had its turn")
            val second = mutableListOf<MacroProblem?>()
            backgroundScope.launch { model.problem.collect { second += it } }
            runCurrent()
            assertEquals(listOf<MacroTap?>(oats), second.map { it?.tap })
        }

    /** The screen is made again while the line shows: it's the same failure, and the same Undo, that the new one finds. */
    @Test
    fun aScreenMadeAgainFindsWhatTheLastOneShowed() =
        runTest {
            val model = readyModel()
            fake.receipts += listOf(STORAGE, receipt(revision = 4))
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            model.logAgain(tap, OATS)
            model.deleteFoods(LogFixtures.TWO_FOODS, "Breakfast")

            suspend fun screen(): Pair<MacroProblem?, MacroNews?> {
                val shown = mutableListOf<Pair<MacroProblem?, MacroNews?>>()
                val screen = launch { combine(model.problem, model.news, ::Pair).collect { shown += it } }
                runCurrent()
                screen.cancelAndJoin()
                return shown.last()
            }
            val first = screen()
            assertEquals(oats, first.first?.tap)
            assertEquals(8, first.second?.receipt?.undo)
            val second = screen()
            assertSame(first.first, second.first)
            assertSame(first.second, second.second)
        }

    /** Nobody is listening, and plenty goes well after it: the failure stays, and of the receipts the newest. */
    @Test
    fun noNumberOfReceiptsTakesAFailuresPlace() =
        runTest {
            val model = readyModel()
            fake.receipts += STORAGE
            model.logAgain(tap, OATS)
            repeat(9) { at ->
                fake.receipts += receipt(revision = 4L + at)
                model.logAgain(tap.copy(action = "another $at"), "Soup")
            }
            assertEquals(oats, model.unsaved)
            assertEquals(12, model.receipt?.status?.revision)
            fake.settleAnswers += ok(onboarded = true, revision = 12, analysis = 2)
            advanceUntilIdle()
            assertEquals(oats, model.unsaved)
        }

    // An amount, and a quick add

    private val saved = LogFixtures.DELETED.copy(kind = MacroReceipts.SAVED, name = "Oats", undo = null)

    @Test
    fun anAmountIsAskedForNow() =
        runTest {
            val model = readyModel()
            fake.amountAnswers += BridgeResult.Ok(AmountFixtures.CUPS)
            fake.quickAddAnswers += BridgeResult.Ok(AmountFixtures.LUNCH_READ)
            assertEquals(BridgeResult.Ok(AmountFixtures.CUPS), model.amount(AmountFixtures.HALF))
            assertEquals(BridgeResult.Ok(AmountFixtures.LUNCH_READ), model.quickAdd(AmountFixtures.LUNCH))
            val now = fake.statusCalls.last()
            assertEquals(listOf(AmountFixtures.HALF to now), fake.amountCalls)
            assertEquals(listOf(AmountFixtures.LUNCH to now), fake.quickAddCalls)
        }

    @Test
    fun theLoggerIsAskedForNow() =
        runTest {
            val model = readyModel()
            fake.loggerAnswers += BridgeResult.Ok(LoggerFixtures.TYPED)
            fake.loggerTimeAnswers += BridgeResult.Ok(LoggerFixtures.AN_HOUR_AGO)
            assertEquals(BridgeResult.Ok(LoggerFixtures.TYPED), model.logger(LoggerFixtures.PICKED))
            assertEquals(BridgeResult.Ok(LoggerFixtures.AN_HOUR_AGO), model.loggerTime(LoggerFixtures.TIME))
            val now = fake.statusCalls.last()
            assertEquals(listOf(LoggerFixtures.PICKED to now), fake.loggerCalls)
            assertEquals(listOf(LoggerFixtures.TIME to now), fake.loggerTimeCalls)
        }

    /** Return with nothing found for the words is no answer to the + that failed. Trying that again is the same tap, and whoever made it hears. */
    @Test
    fun aFailedAddIsTriedAgainAsItWas() =
        runTest {
            val model = readyModel()
            val nothing = LogFixtures.DELETED.copy(kind = MacroReceipts.NOTHING, undo = null)
            val logged = receipt(revision = 4)
            fake.receipts += listOf(STORAGE, BridgeResult.Ok(nothing), logged)
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            val heard = mutableListOf<MacroReceipt>()
            model.loggerAdd(LoggerFixtures.ADD, about = "the logger", OATS) { heard += it }
            assertEquals(oats, model.unsaved)
            assertTrue(heard.isEmpty(), "it had no answer")
            val another = LoggerFixtures.ADD.copy(action = "return")
            model.loggerAdd(another, about = "the logger", name = null) { heard += it }
            assertEquals(oats, model.unsaved)
            assertNull(model.receipt)
            model.tryAgain()
            runCurrent()
            assertEquals(listOf<Any>(LoggerFixtures.ADD, another, LoggerFixtures.ADD), fake.writes.map { it.first })
            assertEquals(listOf(nothing, logged.value), heard)
            assertNull(model.problem.value)
            assertEquals(logged.value, model.receipt)
        }

    /** Its row says it. What was logged before is still on screen, with an Undo that still works. */
    @Test
    fun anAmountSavedIsntNews() =
        runTest {
            val model = readyModel()
            val after = ok(onboarded = true, revision = 5).value
            fake.receipts += listOf(receipt(revision = 4), BridgeResult.Ok(saved.copy(status = after)))
            fake.settleAnswers += ok(onboarded = true, revision = 5, analysis = 2)
            model.logAgain(tap, OATS)
            val logged = assertNotNull(model.news.value)
            model.saveAmount(AmountFixtures.ADD, "Oats")
            assertSame(logged, model.news.value)
            assertEquals(MacroAppState.Ready(after), model.state.value)
        }

    /** The sheet has a way of its own to try again. What was said of the same before is over all the same once it's in. */
    @Test
    fun whatASheetCouldntSaveIsTheSheetsToSay() =
        runTest {
            val model = readyModel()
            val tooLate = BridgeResult.Ok(saved.copy(kind = MacroReceipts.TOO_LATE, canRetry = false))
            fake.receipts += listOf(STORAGE, tooLate, STORAGE, BridgeResult.Ok(saved), BridgeResult.Ok(saved))
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            assertEquals(STORAGE, model.saveAmount(AmountFixtures.ADD, "the oats"))
            assertEquals(tooLate, model.saveAmount(AmountFixtures.ADD, "the oats"))
            assertEquals(STORAGE, model.saveQuickAdd(AmountFixtures.ADD_LUNCH, "a lunch"))
            assertNull(model.problem.value)

            model.say(MacroProblem("the oats", BridgeProblem.Storage, oats) {})
            model.saveAmount(AmountFixtures.ADD, "the rice")
            assertEquals(oats, model.unsaved)
            model.saveAmount(AmountFixtures.ADD, "the oats")
            assertNull(model.problem.value)
        }

    /** What it was for is done, or still to be, when it's over in any other way. */
    @Test
    fun onlyTheirOwnDismissLetsGoOfIt() =
        runTest {
            val model = readyModel()
            var letGo = 0

            fun problem() = MacroProblem("the oats", BridgeProblem.Storage, oats, letGo = { letGo += 1 }) {}
            val first = problem()
            model.say(first)
            model.say(problem())
            model.dismiss(first)
            assertNotNull(model.problem.value, "A newer one has its place")
            model.settle("the oats")
            val dropped = problem().also(model::say)
            model.drop(first)
            assertNotNull(model.problem.value)
            model.drop(dropped)
            assertNull(model.problem.value)
            assertEquals(0, letGo)
            val dismissed = problem().also(model::say)
            model.dismiss(dismissed)
            model.dismiss(dismissed)
            assertEquals(1, letGo)
        }

    // Trying again, and letting go

    /** The same request with the same action: Swift knows it by that, and logs it once if the first was in after all. */
    @Test
    fun tryingAgainSendsTheVerySameRequest() =
        runTest {
            val model = readyModel()
            fake.receipts += listOf(STORAGE, receipt(revision = 4))
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            assertEquals(STORAGE, model.logAgain(tap, OATS))
            model.tryAgain()
            runCurrent()
            assertEquals(listOf<Any>(tap, tap), fake.writes.map { it.first })
            assertNull(model.problem.value, "it's in")
            assertEquals(receipt(revision = 4).value, model.receipt)
            assertEquals(MacroAppState.Ready(ok(onboarded = true, revision = 4).value), model.state.value)
        }

    /** One food by its name in full and several by their number, as iOS says it. Trying again is the same tap. */
    @Test
    fun whatFitsThatFailedIsSaidByItsFoods() =
        runTest {
            val model = readyModel()
            val row = WeightFixtures.MORE.upNext.single { it.kind == MacroUpNextKinds.WHAT_FITS }
            fake.receipts += listOf(STORAGE, receipt(revision = 4), STORAGE)
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            model.logFits("the dinner", row)
            assertEquals("Couldn't save 2 foods", said(model))
            model.tryAgain()
            runCurrent()
            assertNull(model.problem.value)
            model.logFits("the snack", row.copy(foods = row.foods.take(1)))
            assertEquals("Couldn't save Yogurt, Greek, plain, nonfat", said(model))
            val sent = listOf("the dinner", "the dinner", "the snack").map { MacroFitsRequest(it, row.id) }
            assertEquals<List<Any>>(sent, fake.writes.map { it.first })
        }

    private fun said(model: MacroAppModel) =
        ReceiptText.failed(assertNotNull(model.problem.value), planShows = true, XmlStrings())

    @Test
    fun deletingAndUndoingAreTriedAgainAsTheyWere() =
        runTest {
            val model = readyModel()
            fake.receipts += listOf(STORAGE, receipt(revision = 4), STORAGE, receipt(revision = 5))
            fake.settleAnswers += ok(onboarded = true, revision = 5, analysis = 2)
            model.deleteFoods(LogFixtures.TWO_FOODS, "Breakfast")
            assertEquals(MacroTap(MacroDoing.DELETE, "Breakfast"), model.unsaved)
            model.tryAgain()
            runCurrent()
            assertNull(model.problem.value)
            model.undo(8)
            assertEquals(MacroTap(MacroDoing.UNDO, null), model.unsaved)
            model.tryAgain()
            runCurrent()
            assertNull(model.problem.value)
            assertEquals(listOf(LogFixtures.TWO_FOODS, LogFixtures.TWO_FOODS, 8, 8), fake.writes.map { it.first })
        }

    /** It's still said while it's tried, and said anew when that fails too, so the second isn't taken for a success. */
    @Test
    fun failingAgainIsAnotherFailureInTheFirstsPlace() =
        runTest {
            val model = readyModel()
            fake.receipts += listOf(STORAGE, STORAGE)
            model.logAgain(tap, OATS)
            val first = assertNotNull(model.problem.value)
            val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
            model.tryAgain()
            runCurrent()
            assertSame(first, model.problem.value)
            hold.complete(Unit)
            runCurrent()
            assertNotSame(first, model.problem.value)
            assertEquals(oats, model.unsaved)
            // A press made on the first words, as the second came.
            model.tryAgain(first)
            model.dismiss(first)
            runCurrent()
            assertEquals(2, fake.writes.size)
            assertEquals(oats, model.unsaved)
            model.dismiss()
            assertNull(model.problem.value, "there's one of it")
        }

    /** Two presses on Try again before the first is answered: one action, which Swift does once, and it's said once. */
    @Test
    fun tryingAgainTwiceAtOnceIsOneAction() =
        runTest {
            val model = readyModel()
            val done = receipt(revision = 4).value
            fake.receipts += listOf(STORAGE, BridgeResult.Ok(done), BridgeResult.Ok(done.copy(repeated = true)))
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            model.logAgain(tap, OATS)
            val holds =
                List(2) {
                    CompletableDeferred<Unit>().also { hold ->
                        fake.writeHold = hold
                        model.tryAgain()
                        runCurrent()
                    }
                }
            assertEquals(listOf<Any>(tap, tap, tap), fake.writes.map { it.first })
            holds[0].complete(Unit)
            runCurrent()
            assertNull(model.problem.value)
            assertEquals(done, model.receipt)
            model.shown(assertNotNull(model.news.value))
            holds[1].complete(Unit)
            advanceUntilIdle()
            assertNull(model.news.value)
        }

    /** What's out can't be called back. That it's in is news as ever, with its Undo. */
    @Test
    fun whatIsDismissedAsItsTriedAgainIsSaidWhenItsIn() =
        runTest {
            val model = readyModel()
            fake.receipts += listOf(STORAGE, receipt(revision = 4))
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            model.logAgain(tap, OATS)
            val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
            model.tryAgain()
            runCurrent()
            model.dismiss()
            assertNull(model.problem.value)
            hold.complete(Unit)
            runCurrent()
            assertNull(model.problem.value)
            assertEquals(receipt(revision = 4).value, model.receipt)
        }

    /** And that it failed again is said again: they let go of the first failure, and not of what they'd just asked for. */
    @Test
    fun whatIsDismissedAsItsTriedAgainAndFailsIsSaidAgain() =
        runTest {
            val model = readyModel()
            fake.receipts += listOf(STORAGE, STORAGE)
            model.logAgain(tap, OATS)
            val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
            model.tryAgain()
            runCurrent()
            model.dismiss()
            hold.complete(Unit)
            runCurrent()
            assertEquals(oats, model.unsaved)
        }

    /** Each tap on + logs another, so neither stands for the other. Each has words of its own and is tried again alone. */
    @Test
    fun twoTapsThatFailedAreSaidOneAfterTheOther() =
        runTest {
            val model = readyModel()
            val second = tap.copy(action = "another")
            fake.receipts += listOf(STORAGE, STORAGE, receipt(revision = 4), receipt(revision = 5))
            fake.settleAnswers += ok(onboarded = true, revision = 5, analysis = 2)
            model.logAgain(tap, OATS)
            model.logAgain(second, "Soup")
            assertEquals(MacroTap(MacroDoing.SAVE, "Soup"), model.unsaved)
            model.tryAgain()
            runCurrent()
            assertEquals(oats, model.unsaved)
            model.tryAgain()
            runCurrent()
            assertNull(model.problem.value)
            assertEquals(listOf<Any>(tap, second, second, tap), fake.writes.map { it.first })
        }

    /** What failed last is what the person has just seen fail, though it failed once before the other did. */
    @Test
    fun whatFailedLastIsSaidFirst() =
        runTest {
            val model = readyModel()
            fake.receipts += listOf(STORAGE, STORAGE, STORAGE)
            model.logAgain(tap, OATS)
            val first = assertNotNull(model.problem.value)
            model.logAgain(tap.copy(action = "another"), "Soup")
            model.tryAgain(first)
            runCurrent()
            assertEquals(oats, model.unsaved)
            model.dismiss()
            assertEquals(MacroTap(MacroDoing.SAVE, "Soup"), model.unsaved)
        }

    /**
     * A usual meal is caught up once, some foods are deleted once and an action is taken back once: a new tap is about the same, on
     * whichever visit, and puts the first right. For a usual meal that's its row, the same day and time, though Swift may
     * offer it there under another id by now; for the whole day it's the day, though some of it may be in.
     */
    @Test
    fun anotherTapOnWhatIsDoneOnceIsAboutTheSame() =
        runTest {
            val model = readyModel()
            val usual = tap.copy(kind = MacroAgain.USUAL)
            val all = tap.copy(kind = MacroAgain.ALL_USUAL)

            suspend fun again(tap: suspend (action: String) -> Unit) {
                fake.receipts += listOf(STORAGE, receipt(revision = 4))
                tap("one")
                assertNotNull(model.problem.value)
                tap("another")
                assertNull(model.problem.value)
            }
            again { model.logAgain(usual.copy(action = it), "Lunch") }
            again { model.logAgain(usual.copy(action = it, visit = it.length), "Lunch") }
            again { model.logAgain(usual.copy(action = it, ids = listOf(it)), "Lunch") }
            again { model.logAgain(all.copy(action = it, visit = it.length), null) }
            again { model.logAgain(all.copy(action = it, ids = listOf(it)), null) }
            again { model.deleteFoods(LogFixtures.TWO_FOODS.copy(action = it), "Breakfast") }
            again { model.undo(8) }
            val move = MealFixtures.PLACE.copy(intent = MacroPlaceIntents.MOVE)
            again { model.placeFoods(move.copy(action = it, days = listOf(it)), OATS) }
            val turned = mapOf("one" to move.ids, "another" to move.ids.reversed())
            again { model.placeFoods(move.copy(action = it, ids = turned.getValue(it)), OATS) }
            for (kind in listOf(MacroMealChanges.RENAME, MacroMealChanges.UPDATE, MacroMealChanges.DELETE)) {
                again { model.changeMeal(MealFixtures.CHANGE.copy(action = it, kind = kind, name = it), "Sandwich") }
            }
            // The same foods keep their record from one Save to the next, until one is in (NewMealRecords).
            val save = MealFixtures.CHANGE.copy(kind = MacroMealChanges.SAVE, meal = null)
            again { model.changeMeal(save.copy(action = it, name = it), "Sandwich") }
            val remove = MealFixtures.CHANGE.copy(kind = MacroMealChanges.REMOVE, amount = null)
            again { model.changeMeal(remove.copy(action = it), OATS) }
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            advanceUntilIdle()
        }

    /** The meal of another row or another day, and the rest of the day, leave a failure as it is: that meal isn't in. */
    @Test
    fun aTapOnAnotherMealDoesntSettleAFailure() =
        runTest {
            val model = readyModel()
            val lunch = 1_797_183_000_000
            val usual = tap.copy(kind = MacroAgain.USUAL, day = "2026-12-13", toMillis = lunch)
            val all = tap.copy(kind = MacroAgain.ALL_USUAL, day = "2026-12-13")
            fake.receipts += listOf(STORAGE, STORAGE)
            model.logAgain(all, null)
            model.logAgain(usual, "Lunch")
            val others =
                listOf(
                    usual.copy(toMillis = lunch + 5 * 60_000),
                    usual.copy(day = "2026-12-12"),
                    all.copy(day = "2026-12-12"),
                )
            for (other in others) {
                fake.receipts += receipt(revision = 4)
                model.logAgain(other.copy(action = "another"), "Lunch")
                assertEquals(MacroTap(MacroDoing.SAVE, "Lunch"), model.unsaved)
            }
            model.dismiss()
            assertEquals(MacroTap(MacroDoing.SAVE, null), model.unsaved, "and the day's is still there")
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            advanceUntilIdle()
        }

    /**
     * Copied to another day or logged on one, or the same once more, isn't what failed; nor is another food of the meal, or something else
     * done to it. Of two that failed, both are there to try again.
     */
    @Test
    fun somethingLikeItDoesntSettleAFailure() =
        runTest {
            val model = readyModel()

            suspend fun stays(
                failed: suspend () -> Unit,
                other: suspend () -> Unit,
            ) {
                fake.receipts += listOf(STORAGE, receipt(revision = 4), STORAGE)
                failed()
                val said = assertNotNull(model.problem.value)
                other()
                assertSame(said, model.problem.value)
                other()
                assertNotSame(said, model.problem.value)
                model.dismiss()
                assertSame(said, model.problem.value)
                model.dismiss()
                assertNull(model.problem.value)
            }
            val copy = MealFixtures.PLACE.copy(toMillis = null, days = listOf("2026-12-15"))
            val wednesday = copy.copy(action = "another", days = listOf("2026-12-16"))
            stays({ model.placeFoods(copy, null) }) { model.placeFoods(wednesday, null) }
            stays({ model.placeFoods(copy, null) }) { model.placeFoods(copy.copy(action = "another"), null) }
            val move = copy.copy(intent = MacroPlaceIntents.MOVE)
            stays({ model.placeFoods(move, null) }) { model.placeFoods(move.copy(ids = move.ids.take(1)), null) }
            stays({ model.placeFoods(move, null) }) { model.placeFoods(copy.copy(action = "another"), null) }

            val log = MealFixtures.CHANGE.copy(amount = null)
            stays(
                { model.changeMeal(log, "Lunch") },
            ) { model.changeMeal(log.copy(action = "another", day = null), "Lunch") }
            val remove = log.copy(kind = MacroMealChanges.REMOVE)
            stays(
                { model.changeMeal(remove, OATS) },
            ) { model.changeMeal(remove.copy(foods = listOf("cheese")), "Cheese") }
            val rename = log.copy(kind = MacroMealChanges.RENAME)
            stays({ model.changeMeal(rename, "Lunch") }) {
                model.changeMeal(rename.copy(kind = MacroMealChanges.UPDATE), "Lunch")
            }
            stays(
                { model.changeMeal(remove, OATS) },
            ) { model.changeMeal(rename, "Lunch") }
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            advanceUntilIdle()
        }

    /** The page it was tapped on can tell, and takes the same tap for that one again. */
    @Test
    fun aMoveOrAMealsChangeThatFailedIsKnownByItsAction() =
        runTest {
            val model = readyModel()

            suspend fun known(
                action: String,
                tap: suspend () -> Unit,
            ) {
                fake.receipts += listOf(STORAGE, receipt(revision = 4))
                tap()
                assertTrue(model.canTryAgain(action))
                val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
                model.tryAgain()
                runCurrent()
                assertTrue(model.isTryingAgain(action))
                hold.complete(Unit)
                runCurrent()
                assertFalse(model.isTryingAgain(action) || model.canTryAgain(action))
            }
            known(MealFixtures.PLACE.action) { model.placeFoods(MealFixtures.PLACE, null) }
            known(MealFixtures.CHANGE.action) { model.changeMeal(MealFixtures.CHANGE, "Sandwich") }
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            advanceUntilIdle()
        }

    @Test
    fun whatIsDismissedIsNeverSent() =
        runTest {
            val model = readyModel()
            fake.receipts += STORAGE
            model.logAgain(tap, OATS)
            assertEquals(oats, model.unsaved)
            val said = assertNotNull(model.problem.value)
            model.dismiss()
            assertNull(model.problem.value)
            model.tryAgain(said)
            advanceUntilIdle()
            assertEquals(1, fake.writes.size)
        }

    /** What the person did comes first, whichever failed last, and the read is said once that's out of the way. */
    @Test
    fun aFailedReadDoesntTakeThePlaceOfWhatWasntSaved() =
        runTest {
            val model = readyModel()
            fake.receipts += STORAGE
            model.logAgain(tap, OATS)
            fake.statusAnswers += STORAGE
            model.refresh()
            advanceUntilIdle()
            assertEquals(oats, model.unsaved)
            model.dismiss()
            assertNotNull(model.problem.value)
            assertNull(model.unsaved)
            model.dismiss()
            assertNull(model.problem.value)
        }

    // Receipts

    @Test
    fun theNewestReceiptTakesTheOldersPlace() =
        runTest {
            val model = readyModel()
            fake.receipts += listOf(receipt(revision = 4), receipt(revision = 5))
            fake.settleAnswers += ok(onboarded = true, revision = 5, analysis = 2)
            model.logAgain(tap, OATS)
            val first = assertNotNull(model.news.value)
            model.logAgain(tap.copy(action = "another"), OATS)
            val second = assertNotNull(model.news.value)
            assertEquals(5, second.receipt.status.revision)
            model.shown(first)
            assertSame(second, model.news.value, "it's the first that has been said")
            model.shown(second)
            assertNull(model.news.value)
        }

    /** At once, and not when Swift has answered: the line with a spent Undo doesn't stand there. A newer one's is left. */
    @Test
    fun takingItsUndoIsTheEndOfAReceipt() =
        runTest {
            val model = readyModel()
            val undone = LogFixtures.DELETED.copy(kind = MacroReceipts.UNDONE, undo = null)
            fake.receipts += listOf(receipt(revision = 4), BridgeResult.Ok(undone), BridgeResult.Ok(undone))
            fake.settleAnswers += ok(onboarded = true, revision = 5, analysis = 2)
            model.logAgain(tap, OATS)
            model.undo(7)
            assertEquals(8, model.receipt?.undo)
            val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
            launch { model.undo(8) }
            runCurrent()
            assertNull(model.news.value)
            hold.complete(Unit)
            advanceUntilIdle()
            assertNull(model.news.value, "the page shows that it's back")
        }

    /** The first one's Undo is on screen until the second's receipt is there. Pressed in between, it's the first that comes back. */
    @Test
    fun anUndoPressedAsTheNextActionGoesInIsOfItsOwn() =
        runTest {
            val model = readyModel()
            val undone = LogFixtures.DELETED.copy(kind = MacroReceipts.UNDONE, undo = null)
            val second = LogFixtures.DELETED.copy(undo = 9)
            fake.receipts += listOf(receipt(revision = 4), BridgeResult.Ok(second), BridgeResult.Ok(undone))
            fake.settleAnswers += ok(onboarded = true, revision = 6, analysis = 2)
            model.deleteFoods(LogFixtures.TWO_FOODS, "Breakfast")
            val offered = assertNotNull(model.news.value)
            val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
            launch { model.deleteFoods(LogFixtures.TWO_FOODS.copy(ids = listOf("another")), "Lunch") }
            runCurrent()
            model.undo(offered)
            runCurrent()
            assertEquals(8, fake.writes.last().first)
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals(9, model.receipt?.undo, "and the second can be taken back after it")
            assertNull(model.unsaved)
        }

    /** Each is of its own action, so neither the next delete nor its Undo is the end of the one that failed. */
    @Test
    fun anUndoThatFailedIsTriedAgainAfterOthers() =
        runTest {
            val model = readyModel()
            val undone = LogFixtures.DELETED.copy(kind = MacroReceipts.UNDONE, undo = null)
            fake.receipts +=
                listOf(
                    STORAGE,
                    BridgeResult.Ok(LogFixtures.DELETED.copy(undo = 9)),
                    STORAGE,
                    BridgeResult.Ok(undone),
                    BridgeResult.Ok(undone),
                )
            fake.settleAnswers += ok(onboarded = true, revision = 6, analysis = 2)
            model.undo(8)
            model.deleteFoods(LogFixtures.TWO_FOODS, "Breakfast")
            assertNotNull(model.unsaved, "still not taken back")
            model.undo(9)
            model.tryAgain()
            runCurrent()
            assertEquals(9, fake.writes.last().first)
            model.tryAgain()
            advanceUntilIdle()
            assertEquals(8, fake.writes.last().first)
            assertNull(model.problem.value)
        }

    /** A move's is two writes: its foods may be back, with the copies still there. The page shows that, and the rest is there to try again. */
    @Test
    fun anUndoThatFailedReadsTheStatus() =
        runTest {
            val model = readyModel()
            val reads = fake.statusCalls.size
            fake.receipts += STORAGE
            fake.statusAnswers += ok(onboarded = true, revision = 5)
            model.undo(8)
            runCurrent()
            assertEquals(reads + 1, fake.statusCalls.size)
            assertEquals(MacroAppState.Ready(ok(onboarded = true, revision = 5).value), model.state.value)
            assertEquals(MacroTap(MacroDoing.UNDO, null), model.unsaved)
        }

    /** The failure was of something else, and the last thing done can still be taken back. */
    @Test
    fun aFailureLeavesTheReceiptThereIs() =
        runTest {
            val model = readyModel()
            fake.receipts += listOf(receipt(revision = 4), STORAGE)
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            model.logAgain(tap, OATS)
            model.deleteFoods(LogFixtures.TWO_FOODS, "Breakfast")
            assertNotNull(model.unsaved)
            assertEquals(8, model.receipt?.undo)
            advanceUntilIdle()
        }

    /** Nothing was done, so the last thing that was can still be taken back. */
    @Test
    fun nothingDoneLeavesTheReceiptThereIs() =
        runTest {
            val model = readyModel()
            val nothing = LogFixtures.DELETED.copy(kind = MacroReceipts.NOTHING, undo = null)
            fake.receipts += listOf(receipt(revision = 4), BridgeResult.Ok(nothing))
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            model.logAgain(tap, OATS)
            model.deleteFoods(LogFixtures.TWO_FOODS, "Breakfast")
            assertEquals(8, model.receipt?.undo)
            advanceUntilIdle()
        }

    @Test
    fun anUndoThatLeftSomeOutIsSaid() =
        runTest {
            val model = readyModel()
            val undone = LogFixtures.DELETED.copy(kind = MacroReceipts.UNDONE, undo = null, unsaved = 1)
            fake.receipts += BridgeResult.Ok(undone)
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            model.undo(8)
            assertEquals(undone, model.receipt)
            advanceUntilIdle()
        }

    // Refusals: Swift has answered, and didn't do it

    /** An answer that says it wasn't done: the store took none of it, or it can't be done any more. */
    private fun refusal(
        kind: String,
        canRetry: Boolean = false,
    ) = LogFixtures.DELETED
        .copy(kind = kind, undo = null, canRetry = canRetry, status = ok(onboarded = true, revision = 3).value)

    /** It isn't news, which the next thing done would take the place of and time would end. Nor does it take the place of an Undo. */
    @Test
    fun aRefusalStaysBesideWhatWasDone() =
        runTest {
            val model = readyModel()
            val refused = refusal(MacroReceipts.NOT_SAVED)
            fake.receipts += listOf(receipt(revision = 4), BridgeResult.Ok(refused), receipt(revision = 5))
            fake.settleAnswers += ok(onboarded = true, revision = 5, analysis = 2)
            model.logAgain(tap, "Eggs")
            val eggs = assertNotNull(model.news.value)
            assertEquals(BridgeResult.Ok(refused), model.logAgain(tap.copy(action = "soup"), "Soup"))
            assertSame(eggs, model.news.value, "it can still be taken back")
            val problem = assertNotNull(model.problem.value)
            assertEquals(MacroTap(MacroDoing.SAVE, "Soup"), problem.tap)
            assertEquals(refused, problem.refusal)
            assertNull(problem.problem)

            model.logAgain(tap.copy(action = "oats"), OATS)
            advanceUntilIdle()
            assertEquals(5, model.receipt?.status?.revision)
            assertSame(problem, model.problem.value)
            model.dismiss()
            assertNull(model.problem.value)
        }

    /** Trying again wouldn't change it, so there's no way to: a press from before it was known sends nothing. */
    @Test
    fun whatCantBeTriedAgainOnlyHasDismiss() =
        runTest {
            for (kind in listOf(MacroReceipts.NOT_SAVED, MacroReceipts.TOO_LATE)) {
                val model = readyModel()
                fake.writes.clear()
                fake.receipts += BridgeResult.Ok(refusal(kind))
                fake.settleAnswers += ok(onboarded = true, revision = 3)
                model.logAgain(tap, OATS)
                assertNull(assertNotNull(model.problem.value, kind).again)
                model.tryAgain()
                advanceUntilIdle()
                assertEquals(1, fake.writes.size)
                assertEquals(oats, model.unsaved)
                model.dismiss()
                assertNull(model.problem.value)
            }
        }

    /** The same food refused twice is two taps, and the second is said though the words are the same. */
    @Test
    fun eachRefusalIsAProblemOfItsOwn() =
        runTest {
            val model = readyModel()
            val refused = BridgeResult.Ok(refusal(MacroReceipts.NOT_SAVED))
            fake.receipts += listOf(refused, refused)
            fake.settleAnswers += ok(onboarded = true, revision = 3)
            model.logAgain(tap, OATS)
            val first = assertNotNull(model.problem.value)
            model.logAgain(tap.copy(action = "another"), OATS)
            assertNotSame(first, model.problem.value)
            model.dismiss()
            assertSame(first, model.problem.value)
            advanceUntilIdle()
        }

    /** The store has a later copy than the one an Undo would bring back, and may have an older one by the next try. */
    @Test
    fun anUndoTheStoreRefusedIsTriedAgainWithItsToken() =
        runTest {
            val model = readyModel()
            val refused = refusal(MacroReceipts.NOT_UNDONE, canRetry = true)
            val undone = LogFixtures.DELETED.copy(kind = MacroReceipts.UNDONE, undo = null)
            fake.receipts +=
                listOf(
                    receipt(revision = 4),
                    BridgeResult.Ok(refused),
                    BridgeResult.Ok(refused),
                    BridgeResult.Ok(undone),
                )
            fake.settleAnswers += ok(onboarded = true, revision = 5, analysis = 2)
            model.deleteFoods(LogFixtures.TWO_FOODS, "Breakfast")
            model.undo(8)
            val first = assertNotNull(model.problem.value)
            assertEquals(MacroTap(MacroDoing.UNDO, null), first.tap)
            model.tryAgain()
            runCurrent()
            assertNotSame(first, assertNotNull(model.problem.value))
            model.tryAgain()
            advanceUntilIdle()
            assertNull(model.problem.value)
            assertEquals(listOf(LogFixtures.TWO_FOODS, 8, 8, 8), fake.writes.map { it.first })
        }

    /**
     * Each was said to have failed, and by the time it's tried again it can't be done: the chip or the food has gone, or something
     * newer has been logged than what an Undo was for. It's still said, since nothing was stored, and has only Dismiss.
     */
    @Test
    fun aFailureThatCantBeDoneAnyMoreIsStillSaid() =
        runTest {
            val taps: List<suspend (MacroAppModel) -> Unit> =
                listOf(
                    { it.logAgain(tap, OATS) },
                    { it.logAgain(tap.copy(kind = MacroAgain.FOOD), OATS) },
                    { it.undo(8) },
                )
            for (made in taps) {
                val model = readyModel()
                fake.receipts += listOf(STORAGE, BridgeResult.Ok(refusal(MacroReceipts.TOO_LATE)))
                fake.settleAnswers += ok(onboarded = true, revision = 3)
                made(model)
                val failed = assertNotNull(model.problem.value)
                model.tryAgain()
                advanceUntilIdle()
                val late = assertNotNull(model.problem.value)
                assertNotSame(failed, late)
                assertEquals(failed.tap, late.tap)
                assertNull(late.again)
                assertNull(model.news.value)
                model.dismiss()
                assertNull(model.problem.value, "there's one of it")
            }
        }

    /** It was in, gone or taken back after all, so what was said of it is over, and there's nothing to add. */
    @Test
    fun aFailureWithNothingLeftToDoIsOver() =
        runTest {
            val model = readyModel()
            val nothing = LogFixtures.DELETED.copy(kind = MacroReceipts.NOTHING, undo = null)
            fake.receipts += listOf(STORAGE, BridgeResult.Ok(nothing))
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            model.deleteFoods(LogFixtures.TWO_FOODS, "Breakfast")
            model.tryAgain()
            advanceUntilIdle()
            assertNull(model.problem.value)
            assertNull(model.news.value)
        }

    /** Tapped as something newer was logged: the Undo is refused, and the newer one's is still there. */
    @Test
    fun anUndoOvertakenLeavesTheNewerOne() =
        runTest {
            val model = readyModel()
            fake.receipts +=
                listOf(receipt(revision = 4), receipt(revision = 5), BridgeResult.Ok(refusal(MacroReceipts.TOO_LATE)))
            fake.settleAnswers += ok(onboarded = true, revision = 5, analysis = 2)
            model.deleteFoods(LogFixtures.TWO_FOODS, "Breakfast")
            model.logAgain(tap, OATS)
            val newer = assertNotNull(model.news.value)
            model.undo(7)
            advanceUntilIdle()
            assertSame(newer, model.news.value)
            assertEquals(MacroTap(MacroDoing.UNDO, null), model.unsaved)
        }

    /** The plan's sheets let go of what was refused about a start, and of nothing else. */
    @Test
    fun aSheetLeavesOtherRefusalsBe() =
        runTest {
            val model = readyModel()
            fake.receipts += listOf(receipt(revision = 4), BridgeResult.Ok(refusal(MacroReceipts.TOO_LATE)))
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            model.deleteFoods(LogFixtures.TWO_FOODS, "Breakfast")
            model.undo(7)
            advanceUntilIdle()
            val refused = assertNotNull(model.problem.value)
            assertNotNull(refused.refusal)
            model.dismissRefusals(MacroStartingPlan)
            assertSame(refused, model.problem.value)
        }

    /** Two taps that sent one action are one food logged, and are said once. */
    @Test
    fun anActionSentTwiceIsSaidOnce() =
        runTest {
            val model = readyModel()
            val first = receipt(revision = 4).value
            fake.receipts += listOf(BridgeResult.Ok(first), BridgeResult.Ok(first.copy(repeated = true)))
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            model.logAgain(tap, OATS)
            model.shown(assertNotNull(model.news.value))
            assertEquals(BridgeResult.Ok(first.copy(repeated = true)), model.logAgain(tap, OATS))
            assertNull(model.news.value)
            advanceUntilIdle()
        }

    /** The first was in, and only its answer was lost: all that was said of it is that it failed. */
    @Test
    fun anAnswerThatWasLostIsSaidWhenItsTriedAgain() =
        runTest {
            val model = readyModel()
            val late = receipt(revision = 4).value.copy(repeated = true)
            fake.receipts += listOf(BridgeResult.Failed(BridgeProblem.Unexpected), BridgeResult.Ok(late))
            fake.settleAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            model.logAgain(tap, OATS)
            model.tryAgain()
            runCurrent()
            assertNull(model.problem.value)
            assertEquals(late, model.receipt)
        }

    /** A page made again asks the model which visit it is, and isn't given the morning's chips under the first visit's number. */
    @Test
    fun aVisitIsCountedAsLongAsTheModelLives() =
        runTest {
            val model = readyModel()
            val first = model.logVisit
            model.endLogVisit()
            model.endLogVisit()
            assertEquals(first + 2, model.logVisit)
        }

    /**
     * Midnight ends the visit. It has ended by the time anyone sees the new day, or the Log tab would ask for that with the evening's
     * number.
     */
    @Test
    fun aNewDayIsANewVisit() =
        runTest {
            answerTheDay()
            base = Instant.parse("2026-12-13T22:59:30Z").toEpochMilli()
            val model = model()
            runCurrent()
            val seen = mutableListOf<Pair<String?, Int>>()
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                model.state.collect { seen += model.today to model.logVisit }
            }
            val following = follow(model)
            advanceTimeBy(30_000)
            runCurrent()
            advanceTimeBy(60_000)
            runCurrent()
            assertEquals(listOf<Pair<String?, Int>>("2026-12-13" to 1, "2026-12-14" to 2), seen)
            assertEquals(2, model.logVisit, "once, and not with each read after it")
            following.cancelAndJoin()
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
            fake.statusOf =
                {
                    MacroAppStatus(
                        onboarded = true,
                        revision = 4,
                        analysis = 1,
                        today = "2026-12-13",
                        supplements = false,
                    )
                }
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
    fun anAnalysisThatFailsKeepsReadyAndIsAReadToTryAgain() =
        runTest {
            val model = readyModel()
            fake.receipts += receipt(revision = 4)
            fake.settleAnswers += STORAGE
            model.logAgain(tap, OATS)
            advanceUntilIdle()
            assertEquals(MacroAppState.Ready(ok(onboarded = true, revision = 4).value), model.state.value)
            assertEquals(BridgeProblem.Storage, model.problem.value?.problem)
            assertNull(model.unsaved, "what was logged is in")
            fake.statusAnswers += ok(onboarded = true, revision = 4, analysis = 2)
            model.tryAgain()
            advanceUntilIdle()
            assertNull(model.problem.value)
            assertEquals(MacroAppState.Ready(ok(onboarded = true, revision = 4, analysis = 2).value), model.state.value)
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
            assertNull(model.news.value)
            assertEquals(emptyList(), fake.settleCalls)
        }

    /** Its store is closed: a failure has nothing to be tried again on, and what a screen still shows sends nothing. */
    @Test
    fun aModelLetGoSaysNothingAndTriesNothing() =
        runTest {
            val model = readyModel()
            fake.receipts += listOf(STORAGE, STORAGE)
            model.logAgain(tap, OATS)
            val shown = assertNotNull(model.problem.value)
            val hold = CompletableDeferred<Unit>().also { fake.writeHold = it }
            launch { model.deleteFoods(LogFixtures.TWO_FOODS, "Breakfast") }
            runCurrent()
            model.close()
            hold.complete(Unit)
            advanceUntilIdle()
            assertSame(shown, model.problem.value)
            model.tryAgain(shown)
            advanceUntilIdle()
            assertEquals(2, fake.writes.size)
            // Nor for anyone who makes calls of their own and says what came of them.
            model.say(MacroProblem("a sheet", BridgeProblem.Storage, oats) {})
            assertSame(shown, model.problem.value)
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
    fun todaysRestAndTheWeighInAreForTheMomentAndTheZone() =
        runTest {
            val model = readyModel()
            fake.moreAnswers += BridgeResult.Ok(WeightFixtures.MORE)
            fake.weighInAnswers += BridgeResult.Ok(WeightFixtures.SHEET)
            advanceTimeBy(2_000)
            assertEquals(BridgeResult.Ok(WeightFixtures.MORE), model.todayMore())
            assertEquals(BridgeResult.Ok(WeightFixtures.SHEET), model.weighIn(WeightFixtures.STEP))
            val moment = CallMoment(base + 2_000, OSLO)
            assertEquals(listOf(moment), fake.moreCalls)
            assertEquals(listOf(WeightFixtures.STEP to moment), fake.weighInCalls)
        }

    /** The mark can be in with another device's still beside it, so the pages are asked again; and it's the day's, whatever is marked next. */
    @Test
    fun aMarkThatFailedIsSaidUntilTheDayIsMarked() =
        runTest {
            val model = readyModel()
            val marked =
                receipt(
                    revision = 5,
                ).value.copy(kind = MacroReceipts.SAVED, name = null, foods = 0, undo = null)
            fake.receipts += listOf(STORAGE, BridgeResult.Ok(marked))
            fake.statusAnswers += ok(onboarded = true, revision = 4)
            model.markDay("2026-12-13", "partial")
            runCurrent()
            assertEquals(MacroDoing.MARK, assertNotNull(model.problem.value).tap?.doing)
            assertEquals(4, (model.state.value as MacroAppState.Ready).status.revision)
            model.markDay("2026-12-13", null)
            runCurrent()
            assertNull(model.problem.value)
            assertNull(model.news.value, "The mark's own row shows it")
            assertEquals(
                listOf(MacroDayStateRequest("2026-12-13", "partial"), MacroDayStateRequest("2026-12-13", null)),
                fake.writes.map { it.first },
            )
            fake.settleAnswers += ok(onboarded = true, revision = 5, analysis = 2)
            advanceUntilIdle()
        }

    @Test
    fun plansPagesAreForTheMomentAndTheZone() =
        runTest {
            val model = readyModel()
            fake.planAnswers += BridgeResult.Ok(PlanFixtures.RUNNING)
            fake.replanAnswers += List(2) { BridgeResult.Ok(PlanFixtures.REPLAN) }
            fake.chooserAnswers += BridgeResult.Ok(PlanFixtures.CHOOSER)
            fake.checkInsAnswers += BridgeResult.Ok(PlanFixtures.CHECK_INS)
            advanceTimeBy(2_000)
            assertEquals(BridgeResult.Ok(PlanFixtures.RUNNING), model.plan())
            val offer = checkNotNull(PlanFixtures.REPLAN.offer).id
            assertEquals(BridgeResult.Ok(PlanFixtures.REPLAN), model.replan(held = null))
            assertEquals(BridgeResult.Ok(PlanFixtures.REPLAN), model.replan(held = offer))
            assertEquals(BridgeResult.Ok(PlanFixtures.CHOOSER), model.phaseChooser(over = offer))
            assertEquals(BridgeResult.Ok(PlanFixtures.CHECK_INS), model.checkIns())

            val moment = CallMoment(base + 2_000, OSLO)
            assertEquals(listOf(moment), fake.planCalls)
            assertEquals(
                listOf(MacroReplanRequest(null) to moment, MacroReplanRequest(offer) to moment),
                fake.replanCalls,
            )
            assertEquals(listOf(MacroChooserRequest(offer) to moment), fake.chooserCalls)
            assertEquals(listOf(moment), fake.checkInsCalls)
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
            ownFoods = false,
            checkIn = false,
            managedCut = false,
            cutDecision = false,
            finishLine = false,
            goalsChanged = false,
            planCheck = false,
            trip = false,
            phase = null,
            supplements = false,
            overLimit = false,
            mealTiming = false,
            fast = false,
            reminders = false,
            remindersAt = null,
            longHistoryYears = null,
        )

    // Starting a plan

    private val starting = PlanFixtures.START_MINI_CUT

    private fun started(
        result: String,
        revision: Long = 4,
        finished: List<String> = emptyList(),
    ): BridgeResult.Ok<MacroPlanResult> {
        val status = ok(onboarded = true, revision = revision).value
        return BridgeResult.Ok(PlanFixtures.STARTED.copy(result = result, finished = finished, status = status))
    }

    @Test
    fun startingAPlanIsForTheMomentAndTheZoneAndIsTheStateAfter() =
        runTest {
            val model = readyModel()
            fake.startAnswers += started(MacroPlanResults.SAVED)
            fake.settleAnswers += ok(onboarded = true, revision = 4)
            assertEquals(started(MacroPlanResults.SAVED), model.startPlan(starting))
            assertEquals(listOf(starting to CallMoment(base + currentTime, OSLO)), fake.startCalls)
            assertEquals(MacroAppState.Ready(ok(onboarded = true, revision = 4).value), model.state.value)
            assertNull(model.problem.value)
            assertNull(model.news.value, "the page shows it")
        }

    /** The plan may be in force, so the page reads itself again; and only the request that failed saves the rest. */
    @Test
    fun aStartThatFailedReadsTheStatusAndIsTriedAgainAsItWas() =
        runTest {
            val model = readyModel()
            val reads = fake.statusCalls.size
            fake.startAnswers += listOf(STORAGE, started(MacroPlanResults.SAVED, revision = 6))
            fake.statusAnswers += ok(onboarded = true, revision = 5)
            fake.settleAnswers += ok(onboarded = true, revision = 6)
            assertEquals(STORAGE, model.startPlan(starting))
            runCurrent()
            assertEquals(reads + 1, fake.statusCalls.size)
            assertEquals(MacroAppState.Ready(ok(onboarded = true, revision = 5).value), model.state.value)
            val said = assertNotNull(model.problem.value)
            assertEquals(MacroStartingPlan, said.about)
            assertEquals(MacroTap(MacroDoing.START, null), said.tap)
            model.tryAgain()
            runCurrent()
            assertEquals(listOf(starting, starting), fake.startCalls.map { it.first })
            assertNull(model.problem.value)
            assertEquals(MacroAppState.Ready(ok(onboarded = true, revision = 6).value), model.state.value)
        }

    /** Another tap that finds nothing to start doesn't save what the first left, so that one is still there to try again. */
    @Test
    fun onlyAStartThatsInPutsAnotherRight() =
        runTest {
            val answers = listOf(MacroPlanResults.NOTHING, MacroPlanResults.CHANGED, MacroPlanResults.NOT_SAVED)
            val model = readyModel()
            fake.startAnswers += STORAGE
            model.startPlan(starting)
            runCurrent()
            val said = assertNotNull(model.problem.value)
            for (answer in answers) {
                fake.startAnswers += started(answer)
                model.startPlan(starting.copy(action = answer))
                if (answer != MacroPlanResults.NOTHING) {
                    assertRefused(answer, model.problem.value)
                    model.dismiss()
                }
                assertSame(said, model.problem.value, answer)
            }
            fake.startAnswers += started(MacroPlanResults.SAVED)
            fake.settleAnswers += ok(onboarded = true, revision = 4)
            model.startPlan(starting.copy(action = "another"))
            assertNull(model.problem.value, "another plan is in, and Swift has let go of the first's rest")
        }

    /** What the plan's refusal is held as: with its answer, and nothing to try again. */
    private fun assertRefused(
        answer: String,
        problem: MacroProblem?,
    ) {
        assertNotNull(problem, answer)
        assertEquals(started(answer).value, problem.refusal)
        assertEquals(MacroStartingPlan, problem.about)
        assertEquals(MacroTap(MacroDoing.START, null), problem.tap)
        assertNull(problem.problem)
        assertNull(problem.again, "it would come to the same")
    }

    /** Nothing left to do is the end of it. A refusal isn't: they'd be left thinking it had started, or with a button that can't work. */
    @Test
    fun whatTryingAgainComesTo() =
        runTest {
            for (answer in listOf(MacroPlanResults.NOTHING, MacroPlanResults.CHANGED, MacroPlanResults.NOT_SAVED)) {
                val model = readyModel()
                fake.startAnswers += listOf(STORAGE, started(answer))
                fake.settleAnswers += ok(onboarded = true, revision = 4)
                model.startPlan(starting)
                runCurrent()
                model.tryAgain()
                advanceUntilIdle()
                if (answer == MacroPlanResults.NOTHING) {
                    assertNull(model.problem.value)
                } else {
                    assertRefused(answer, model.problem.value)
                    model.dismiss()
                    assertNull(model.problem.value, "there's one of it")
                }
                model.close()
            }
        }

    /** Whoever asked has the answer too, to stay open by, and may have gone before it came. */
    @Test
    fun aRefusedStartIsSaid() =
        runTest {
            for (answer in listOf(MacroPlanResults.CHANGED, MacroPlanResults.NOT_SAVED)) {
                val model = readyModel()
                fake.startAnswers += List(2) { started(answer) }
                fake.settleAnswers += List(2) { ok(onboarded = true, revision = 4) }
                assertEquals(started(answer), model.startPlan(starting))
                advanceUntilIdle()
                assertRefused(answer, model.problem.value)
                model.dismiss()

                val hold = CompletableDeferred<Unit>().also { fake.startHold = it }
                val sheet = launch { model.startPlan(starting.copy(action = "another")) }
                runCurrent()
                sheet.cancelAndJoin()
                assertNull(model.problem.value)
                hold.complete(Unit)
                advanceUntilIdle()
                assertRefused(answer, model.problem.value)
                model.close()
            }
        }

    /** The root is behind an open sheet, so one of the two says it: the sheet for as long as it's there, and what's its own alone. */
    @Test
    fun whatAnOpenSheetSaysTheRootDoesnt() =
        runTest {
            val model = readyModel()
            fake.startAnswers += listOf(STORAGE, started(MacroPlanResults.CHANGED))
            fake.settleAnswers += ok(onboarded = true, revision = 4)
            val inSheet = mutableListOf<MacroProblem?>()
            val sheet = launch { model.sheetProblem(MacroStartingPlan).collect(inSheet::add) }
            runCurrent()
            assertEquals(listOf<MacroProblem?>(null), inSheet)
            model.startPlan(starting)
            runCurrent()
            val failed = assertNotNull(inSheet.last())
            assertNull(model.problem.value)
            model.startPlan(starting.copy(action = "another"))
            runCurrent()
            assertRefused(MacroPlanResults.CHANGED, inSheet.last())

            fake.statusAnswers += STORAGE
            model.refresh()
            runCurrent()
            assertNull(assertNotNull(model.problem.value).tap, "Another thing, which the sheet knows nothing of")
            assertEquals(3, inSheet.size)

            model.dismissRefusals(MacroStartingPlan)
            runCurrent()
            assertSame(failed, inSheet.last(), "There's something left to do about it")
            sheet.cancelAndJoin()
            assertSame(failed, model.problem.value)
            model.dismiss(failed)
            assertNotNull(model.problem.value, "What couldn't be read")
        }

    /** The system makes an activity's screen again before it lets go of the one before. */
    @Test
    fun theSheetOfTheScreenBeforeTakesNothingFromTheOneThatsOpen() =
        runTest {
            val model = readyModel()
            fake.startAnswers += STORAGE
            val before = launch { model.sheetProblem(MacroStartingPlan).collect {} }
            val after = launch { model.sheetProblem(MacroStartingPlan).collect {} }
            runCurrent()
            before.cancelAndJoin()
            model.startPlan(starting)
            runCurrent()
            assertNull(model.problem.value)
            after.cancelAndJoin()
            assertNotNull(model.problem.value)
        }

    /** A start that failed and can be tried again, and after it another tap's refusal. */
    private suspend fun TestScope.failedThenRefused(model: MacroAppModel): Pair<MacroProblem, MacroProblem> {
        fake.startAnswers += listOf(STORAGE, started(MacroPlanResults.CHANGED))
        fake.settleAnswers += ok(onboarded = true, revision = 4)
        model.startPlan(starting)
        runCurrent()
        val failed = assertNotNull(model.problem.value)
        model.startPlan(starting.copy(action = "another"))
        advanceUntilIdle()
        return failed to assertNotNull(model.problem.value)
    }

    /** Neither tap goes without a word: the refusal is said first, and then what only its own Try again can save. */
    @Test
    fun aRefusalIsSaidBeforeWhatCanBeTriedAgain() =
        runTest {
            val model = readyModel()
            val (failed, refused) = failedThenRefused(model)
            assertRefused(MacroPlanResults.CHANGED, refused)
            model.dismiss(refused)
            assertSame(failed, model.problem.value)
            fake.startAnswers += started(MacroPlanResults.SAVED)
            fake.settleAnswers += ok(onboarded = true, revision = 5)
            model.tryAgain()
            advanceUntilIdle()
            assertEquals(starting, fake.startCalls.last().first)
            assertNull(model.problem.value)
        }

    /** A plan that's in is the answer to both. One with nothing left to do is the end of its own only. */
    @Test
    fun aStartThatsInSettlesTheRefusalToo() =
        runTest {
            val model = readyModel()
            failedThenRefused(model)
            fake.startAnswers += started(MacroPlanResults.SAVED)
            fake.settleAnswers += ok(onboarded = true, revision = 5)
            model.startPlan(starting.copy(action = "a third"))
            assertNull(model.problem.value)
            model.close()

            val other = readyModel()
            val (failed, refused) = failedThenRefused(other)
            fake.startAnswers += started(MacroPlanResults.NOTHING)
            fake.settleAnswers += ok(onboarded = true, revision = 5)
            other.tryAgain(failed)
            advanceUntilIdle()
            assertSame(refused, other.problem.value)
            other.dismiss(refused)
            assertNull(other.problem.value)
        }

    /** What an open sheet closes by after Try again: the problem goes from the model in each of these, and only two are the end of it. */
    @Test
    fun aProblemKnowsHowItEnded() =
        runTest {
            val ends =
                listOf(
                    started(MacroPlanResults.SAVED) to true,
                    started(MacroPlanResults.NOTHING) to true,
                    started(MacroPlanResults.CHANGED) to false,
                    started(MacroPlanResults.NOT_SAVED) to false,
                    STORAGE to false,
                )
            for ((answer, isPutRight) in ends) {
                val model = readyModel()
                fake.startAnswers += listOf(STORAGE, answer)
                fake.settleAnswers += ok(onboarded = true, revision = 4)
                model.startPlan(starting)
                runCurrent()
                val said = assertNotNull(model.problem.value)
                val end = async { said.putRight() }
                runCurrent()
                assertTrue(end.isActive, "it's still said")
                model.tryAgain(said)
                advanceUntilIdle()
                assertEquals(isPutRight, end.await(), "$answer")
                model.close()
            }
            val model = readyModel()
            fake.startAnswers += STORAGE
            model.startPlan(starting)
            runCurrent()
            val said = assertNotNull(model.problem.value)
            model.dismiss(said)
            assertFalse(said.putRight(), "they let go of it")
        }

    /** Whoever had asked: it's in force, and the page shows it. */
    @Test
    fun aStartThatsInHasNothingToSayOnceTheSheetHasGone() =
        runTest {
            for (answer in listOf(MacroPlanResults.SAVED, MacroPlanResults.NOTHING)) {
                val model = readyModel()
                fake.startAnswers += started(answer)
                fake.settleAnswers += ok(onboarded = true, revision = 4)
                val hold = CompletableDeferred<Unit>().also { fake.startHold = it }
                val sheet = launch { model.startPlan(starting) }
                runCurrent()
                sheet.cancelAndJoin()
                hold.complete(Unit)
                advanceUntilIdle()
                assertNull(model.problem.value, answer)
                model.close()
            }
        }

    // Plan's cards, and the week's questions

    private val keeping = PlanFixtures.KEEP_PLAN
    private val hungry = PlanFixtures.HUNGRY

    /** A tap that changes something: how it's sent, what it asks for, and what it's said by when it fails. */
    private inner class Tapped(
        val request: Any,
        val about: Any,
        val doing: MacroDoing,
        private val call: suspend (MacroAppModel) -> BridgeResult<MacroPlanResult>,
    ) {
        suspend fun send(model: MacroAppModel): BridgeResult<MacroPlanResult> = call(model)
    }

    private fun tapped(request: MacroPlanChange) =
        Tapped(request, MacroChangingPlan(request.kind, request.of), MacroDoing.CHANGE) { it.changePlan(request) }

    private fun tapped(request: MacroWeekAnswer) =
        Tapped(request, MacroAnsweringWeek(request.checkIn, request.question), MacroDoing.ANSWER) {
            it.answerWeek(request)
        }

    @Test
    fun aCardsButtonIsForTheMomentAndTheZoneAndIsTheStateAfter() =
        runTest {
            for (tap in listOf(tapped(keeping), tapped(hungry))) {
                val model = readyModel()
                fake.changeCalls.clear()
                fake.changeAnswers += started(MacroPlanResults.SAVED)
                fake.settleAnswers += ok(onboarded = true, revision = 4)
                assertEquals(started(MacroPlanResults.SAVED), tap.send(model))
                assertEquals(listOf(tap.request to CallMoment(base + currentTime, OSLO)), fake.changeCalls)
                assertEquals(MacroAppState.Ready(ok(onboarded = true, revision = 4).value), model.state.value)
                assertNull(model.problem.value)
                val settled = fake.settleCalls.size
                advanceUntilIdle()
                assertEquals(settled + 1, fake.settleCalls.size, "a No is in the plan then")
                model.close()
            }
        }

    /** Half of it may be in, so the page reads itself again; and only the request that failed saves the rest. */
    @Test
    fun aCardsButtonThatFailedIsTriedAgainAsItWas() =
        runTest {
            for (tap in listOf(tapped(keeping), tapped(hungry))) {
                val model = readyModel()
                fake.changeCalls.clear()
                val reads = fake.statusCalls.size
                fake.changeAnswers += listOf(STORAGE, started(MacroPlanResults.SAVED, revision = 6))
                fake.statusAnswers += ok(onboarded = true, revision = 5)
                fake.settleAnswers += ok(onboarded = true, revision = 6)
                assertEquals(STORAGE, tap.send(model))
                runCurrent()
                assertEquals(reads + 1, fake.statusCalls.size)
                val said = assertNotNull(model.problem.value)
                assertEquals(tap.about, said.about)
                assertEquals(MacroTap(tap.doing, null), said.tap)
                model.tryAgain()
                advanceUntilIdle()
                assertEquals(listOf(tap.request, tap.request), fake.changeCalls.map { it.first })
                assertNull(model.problem.value)
                model.close()
            }
        }

    /** Swift can hold the rest of each of these at once, so each is said until it's put right itself. */
    @Test
    fun whatFailedIsOnlyPutRightByTheSame() =
        runTest {
            val model = readyModel()
            fake.startAnswers += STORAGE
            fake.changeAnswers += listOf(STORAGE, STORAGE)
            model.startPlan(starting)
            tapped(keeping).send(model)
            tapped(hungry).send(model)
            runCurrent()
            val others =
                listOf(
                    tapped(keeping.copy(action = "b", kind = MacroPlanChanges.GOT_IT)),
                    tapped(keeping.copy(action = "c", of = "next week's")),
                    tapped(hungry.copy(action = "d", question = "tiredness", choice = "fine")),
                    tapped(hungry.copy(action = "e", checkIn = "next week's")),
                )
            fake.changeAnswers += others.map { started(MacroPlanResults.SAVED) }
            fake.settleAnswers += ok(onboarded = true, revision = 4)
            for (other in others) other.send(model)
            advanceUntilIdle()
            // An answer that's there already leaves a check-in that isn't put away yet. Another answer to the same is in its place.
            fake.changeAnswers += listOf(MacroPlanResults.NOTHING, MacroPlanResults.SAVED).map { started(it) }
            fake.settleAnswers += ok(onboarded = true, revision = 4)
            tapped(hungry.copy(action = "f")).send(model)
            assertEquals(MacroAnsweringWeek(hungry.checkIn, "hunger"), model.problem.value?.about)
            tapped(hungry.copy(action = "g", choice = "some")).send(model)
            assertEquals(MacroChangingPlan(keeping.kind, keeping.of), model.problem.value?.about)
            model.dismiss()
            assertEquals(MacroStartingPlan, model.problem.value?.about)
            advanceUntilIdle()
        }

    private val half = starting.copy(action = "half saved")

    /** Swift finishes a start before the next change, whatever becomes of that one, and its answer names it. */
    @Test
    fun aLaterChangeThatFinishedAStartEndsItsFailure() =
        runTest {
            for (tap in listOf(tapped(keeping), tapped(hungry))) {
                for (answer in listOf(MacroPlanResults.SAVED, MacroPlanResults.NOTHING, MacroPlanResults.CHANGED)) {
                    val model = readyModel()
                    fake.startAnswers += STORAGE
                    model.startPlan(half)
                    runCurrent()
                    val failed = assertNotNull(model.problem.value)
                    fake.changeAnswers += started(answer, finished = listOf(half.action))
                    fake.settleAnswers += ok(onboarded = true, revision = 4)
                    tap.send(model)
                    assertTrue(failed.putRight(), answer)
                    if (answer == MacroPlanResults.CHANGED) {
                        assertEquals(tap.about, model.problem.value?.about, "what was tapped is refused all the same")
                        model.dismiss()
                    }
                    assertNull(model.problem.value, answer)
                    advanceUntilIdle()
                    model.close()
                }
            }
        }

    /** Dismissed, it's finished all the same, and there's nothing to say of it. Another start that failed since is another matter. */
    @Test
    fun onlyWhatWasFinishedIsOver() =
        runTest {
            val model = readyModel()
            fake.startAnswers += listOf(STORAGE, STORAGE)
            model.startPlan(half)
            model.startPlan(starting.copy(action = "another"))
            runCurrent()
            val second = assertNotNull(model.problem.value)
            fake.changeAnswers += List(2) { started(MacroPlanResults.SAVED, finished = listOf(half.action)) }
            fake.settleAnswers += List(2) { ok(onboarded = true, revision = 4) }
            tapped(keeping).send(model)
            assertSame(second, model.problem.value)
            model.dismiss()
            tapped(keeping.copy(action = "c")).send(model)
            assertNull(model.problem.value)
            advanceUntilIdle()
        }

    /** Got it puts away what a half-saved Keep my plan had left to, and so does a start. */
    @Test
    fun whatFinishedAButtonEndsItsFailure() =
        runTest {
            val answer = started(MacroPlanResults.SAVED, finished = listOf(keeping.action))
            for (starts in listOf(false, true)) {
                val model = readyModel()
                fake.changeAnswers += STORAGE
                fake.settleAnswers += ok(onboarded = true, revision = 4)
                tapped(keeping).send(model)
                runCurrent()
                assertNotNull(model.problem.value)
                if (starts) {
                    fake.startAnswers += answer
                    model.startPlan(half)
                } else {
                    fake.changeAnswers += answer
                    tapped(keeping.copy(action = "b", kind = MacroPlanChanges.GOT_IT)).send(model)
                }
                assertNull(model.problem.value, "by a start: $starts")
                advanceUntilIdle()
                model.close()
            }
        }

    /** What's tapped is on a page, with no words of its own: whoever waits, the model says it, once. */
    @Test
    fun aRefusedButtonIsSaidByTheModel() =
        runTest {
            for (tap in listOf(tapped(keeping), tapped(hungry))) {
                for (answer in listOf(MacroPlanResults.CHANGED, MacroPlanResults.NOT_SAVED)) {
                    val model = readyModel()
                    fake.changeAnswers += List(2) { started(answer) }
                    fake.settleAnswers += List(2) { ok(onboarded = true, revision = 4) }
                    assertEquals(started(answer), tap.send(model))
                    val said = assertNotNull(model.problem.value, answer)
                    assertEquals(started(answer).value, said.refusal)
                    assertEquals(tap.about, said.about)
                    assertEquals(MacroTap(tap.doing, null), said.tap)
                    assertNull(said.again, "it would come to the same")
                    model.dismiss()
                    assertNull(model.problem.value)
                    advanceUntilIdle()

                    // The page has gone before its answer: said as it comes, and not once more after.
                    val hold = CompletableDeferred<Unit>().also { fake.changeHold = it }
                    val page = launch { tap.send(model) }
                    runCurrent()
                    page.cancelAndJoin()
                    val heard = mutableListOf<MacroProblem>()
                    val watching =
                        launch(UnconfinedTestDispatcher(testScheduler)) {
                            model.problem.filterNotNull().toList(heard)
                        }
                    hold.complete(Unit)
                    advanceUntilIdle()
                    watching.cancelAndJoin()
                    assertEquals(1, heard.size, answer)
                    model.close()
                }
            }
        }

    /** Another tap's refusal doesn't take the button with it that saves what the first left half done. */
    @Test
    fun aRefusedButtonIsSaidBeforeWhatCanBeTriedAgain() =
        runTest {
            val model = readyModel()
            fake.changeAnswers += listOf(STORAGE, started(MacroPlanResults.CHANGED))
            fake.settleAnswers += ok(onboarded = true, revision = 4)
            tapped(keeping).send(model)
            runCurrent()
            val failed = assertNotNull(model.problem.value)
            tapped(keeping.copy(action = "another")).send(model)
            val refused = assertNotNull(model.problem.value)
            assertEquals(started(MacroPlanResults.CHANGED).value, refused.refusal)
            model.dismiss(refused)
            assertSame(failed, model.problem.value)
            // Trying that again is refused too: the end of it, said in its place.
            fake.changeAnswers += started(MacroPlanResults.CHANGED)
            model.tryAgain()
            advanceUntilIdle()
            assertNull(assertNotNull(model.problem.value).again)
            model.dismiss()
            assertNull(model.problem.value)
        }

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

    /** The activity reads the status as it comes to the front, and the store opens: that isn't what the launch asked for. */
    @Test
    fun seedingThatFailsStaysOnScreen() =
        runTest {
            fake.statusAnswers += listOf(ok(onboarded = false), ok(onboarded = false), ok(onboarded = false))
            fake.seedAnswers += BridgeResult.Failed(BridgeProblem.InvalidInput)
            val model = model()
            advanceUntilIdle()
            // One read is under way as the seed fails, and one comes after it.
            val hold = CompletableDeferred<Unit>().also { fake.statusHold = it }
            model.refresh()
            runCurrent()
            model.debugSeed(seed)
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals(MacroAppState.Failed(BridgeProblem.InvalidInput), model.state.value)
            model.refresh()
            advanceUntilIdle()
            assertEquals(MacroAppState.Failed(BridgeProblem.InvalidInput), model.state.value)
        }

    /** `-skipOnboarding` beside it would leave a profile in the store, and the next launch's seed leaves somebody's store alone. */
    @Test
    fun skippingAfterASeedThatFailedSavesNothing() =
        runTest {
            fake.statusAnswers += ok(onboarded = false)
            fake.seedAnswers += BridgeResult.Failed(BridgeProblem.InvalidInput)
            fake.onboardingAnswers += BridgeResult.Ok(OnboardingFixtures.screen("welcome", OnboardingFixtures.FRESH))
            fake.completeAnswers += ok(onboarded = true, revision = 2)
            val model = model()
            advanceUntilIdle()
            model.debugSeed(seed)
            model.skipOnboarding()
            assertEquals(emptyList(), fake.completeCalls)
            assertEquals(MacroAppState.Failed(BridgeProblem.InvalidInput), model.state.value)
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
        MacroModels { choice, _ ->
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

    /** The app is out of sight. A store nobody has read isn't opened to have it let go of nothing, and one that's closed isn't asked. */
    @Test
    fun outOfSightTheModelLetsGoOfWhatItCanFindAgain() =
        runTest {
            val built = mutableListOf<Built>()
            val models = models(built)
            models.releaseMemory()
            val model = models.model(MacroStoreChoice.File, freshLaunch = true)
            models.releaseMemory()
            runCurrent()
            assertEquals(0, built.single().bridge.released)
            assertIs<MacroAppState.Ready>(model.state.value)
            models.releaseMemory()
            runCurrent()
            assertEquals(1, built.single().bridge.released)

            val _ = models.model(MacroStoreChoice.InMemory, freshLaunch = true)
            model.releaseMemory()
            runCurrent()
            assertEquals(listOf(1, 0), built.map { it.bridge.released })
        }

    private companion object {
        const val OSLO = "Europe/Oslo"

        /** What the page calls the food tapped. */
        const val OATS = "Oats"

        val STORAGE = BridgeResult.Failed(BridgeProblem.Storage)
    }
}
