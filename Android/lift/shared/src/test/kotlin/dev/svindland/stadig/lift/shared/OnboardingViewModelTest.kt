package dev.svindland.stadig.lift.shared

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
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** Onboarding's ViewModel over a fake bridge: what each call sends, that quick taps are kept, and what a failure leaves. */
@OptIn(ExperimentalCoroutinesApi::class)
class OnboardingViewModelTest {
    private val fake = FakeLiftAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()
    private var locale = "en-GB"

    @BeforeTest
    fun setMain() {
        Dispatchers.setMain(dispatcher)
        fake.statusAnswers +=
            BridgeResult.Ok(AppStatus(onboarded = false, revision = 0, summary = null, today = "2026-12-12"))
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private val appModel by lazy {
        LiftAppModel(
            fake,
            { 0L },
            MutableStateFlow("Europe/Oslo"),
            {},
            CoroutineScope(dispatcher),
            FakeRestAlarm(),
            { true },
        )
    }

    private fun viewModel(firstStep: String?) = OnboardingViewModel(appModel, firstStep, { locale })

    /** A tap on the way on, as the step shown now draws it. */
    private fun OnboardingViewModel.tapNext() =
        next(
            from =
                state.value.screen
                    ?.step
                    .orEmpty(),
        )

    private fun shows(
        step: String,
        goals: List<String> = emptyList(),
        isLast: Boolean = false,
    ) = BridgeResult.Ok(screen(step, ANSWERS.copy(goals = goals), isLast))

    @Test
    fun theFirstRequestIsTheStepAskedFor() =
        runTest {
            fake.onboardingAnswers += shows("goals")
            viewModel("goals")
            assertEquals(
                listOf(OnboardingRequest("goals", 0, null, null, healthAvailable = false, localeID = "en-GB")),
                fake.onboardingCalls,
            )
        }

    @Test
    fun noStepAskedForStartsAtTheWelcome() =
        runTest {
            fake.onboardingAnswers += shows("welcome")
            viewModel(null)
            assertEquals("welcome", fake.onboardingCalls.single().step)
        }

    /** Whether the phone has Health Connect is told a moment after the app opens, and it's a step more or less in the count. */
    @Test
    fun theStepIsAskedForAgainOnceHealthConnectIsKnown() =
        runTest {
            val health = MutableStateFlow(false)
            fake.onboardingAnswers += shows("goals")
            val model = OnboardingViewModel(appModel, "goals", { locale }, health)
            assertEquals(listOf(false), fake.onboardingCalls.map { it.healthAvailable })
            fake.onboardingAnswers += shows("goals", goals = listOf("leaner"))
            model.change { it.copy(goals = it.goals + "leaner") }
            fake.onboardingAnswers += shows("goals", goals = listOf("leaner"))
            health.value = true
            val sent = fake.onboardingCalls.last()
            assertEquals(3, fake.onboardingCalls.size)
            assertEquals(listOf("goals", 0, listOf("leaner")), sent.what(), "The step stays, and so do the answers")
            assertTrue(sent.healthAvailable)
        }

    private fun OnboardingRequest.what() = listOf(step, move, answers?.goals)

    /** Told during a move, whose answer goes by what wasn't known yet. */
    @Test
    fun healthConnectKnownDuringAMoveIsAskedForAfterIt() =
        runTest {
            val health = MutableStateFlow(false)
            fake.onboardingAnswers += shows("goals", goals = listOf("stronger"))
            val model = OnboardingViewModel(appModel, "goals", { locale }, health)
            val hold = CompletableDeferred<Unit>()
            fake.onboardingHold = hold
            fake.onboardingAnswers += shows("focus", goals = listOf("stronger"))
            fake.onboardingAnswers += shows("focus", goals = listOf("stronger"))
            model.tapNext()
            health.value = true
            assertEquals(2, fake.onboardingCalls.size, "The move goes first")
            hold.complete(Unit)
            assertEquals(listOf("focus", 0, listOf("stronger")), fake.onboardingCalls.last().what())
            assertEquals(listOf(false, false, true), fake.onboardingCalls.map { it.healthAvailable })
        }

    @Test
    fun quickTapsAreBothKept() =
        runTest {
            fake.onboardingAnswers += shows("goals")
            val model = viewModel("goals")
            // Swift answers each call with the answers it was sent, as it does.
            fake.onboardingAnswers += shows("goals", goals = listOf("leaner"))
            fake.onboardingAnswers += shows("goals", goals = listOf("leaner", "stronger"))
            fake.onboardingHold = CompletableDeferred()
            val hold = fake.onboardingHold

            model.change { it.copy(goals = it.goals + "leaner") }
            model.change { it.copy(goals = it.goals + "stronger") }
            assertTrue(model.state.value.busy)
            hold?.complete(Unit)

            // The second request was built on the first tap's draft, not on what Swift had last said.
            assertEquals(
                listOf("leaner", "stronger"),
                fake.onboardingCalls
                    .last()
                    .answers
                    ?.goals,
            )
            // The first answer, which doesn't know of the second, was dropped.
            assertEquals(
                listOf("leaner", "stronger"),
                model.state.value.screen
                    ?.answers
                    ?.goals,
            )
            assertFalse(model.state.value.busy)
        }

    @Test
    fun backOnTheWelcomeLeaves() =
        runTest {
            fake.onboardingAnswers += shows("welcome")
            val model = viewModel(null)
            assertFalse(model.back())
            assertEquals(1, fake.onboardingCalls.size)
        }

    @Test
    fun backElsewhereSendsMinusOne() =
        runTest {
            fake.onboardingAnswers += shows("focus")
            val model = viewModel("focus")
            fake.onboardingAnswers += shows("goals")
            assertTrue(model.back())
            val sent = fake.onboardingCalls.last()
            assertEquals("focus", sent.step)
            assertEquals(-1, sent.move)
            assertEquals(
                "goals",
                model.state.value.screen
                    ?.step,
            )
        }

    @Test
    fun nextSendsPlusOneFromTheStepShown() =
        runTest {
            fake.onboardingAnswers += shows("goals", goals = listOf("stronger"))
            val model = viewModel("goals")
            fake.onboardingAnswers += shows("focus", goals = listOf("stronger"))
            model.tapNext()
            val sent = fake.onboardingCalls.last()
            assertEquals(1, sent.move)
            assertEquals(listOf("stronger"), sent.answers?.goals)
            assertEquals(
                "focus",
                model.state.value.screen
                    ?.step,
            )
        }

    @Test
    fun aSecondNextWhileOneIsUnderWayIsIgnored() =
        runTest {
            fake.onboardingAnswers += shows("goals", goals = listOf("stronger"))
            val model = viewModel("goals")
            fake.onboardingAnswers += shows("focus", goals = listOf("stronger"))
            fake.onboardingHold = CompletableDeferred()
            val hold = fake.onboardingHold
            model.tapNext()
            model.tapNext()
            model.change { it.copy(goals = emptyList()) }
            assertEquals(2, fake.onboardingCalls.size)
            hold?.complete(Unit)
            assertEquals(
                "focus",
                model.state.value.screen
                    ?.step,
            )
        }

    /**
     * The second tap of a double tap, let go of after Swift's answer and before the step it brought is drawn: it was on the step
     * before, whose button is still what's there.
     */
    @Test
    fun aTapOnTheStepBeforeIsDropped() =
        runTest {
            fake.onboardingAnswers += shows("phase", goals = listOf("stronger"))
            val model = viewModel("phase")
            fake.onboardingAnswers += shows("ready", goals = listOf("stronger"), isLast = true)
            model.next(from = "phase")
            assertEquals(
                "ready",
                model.state.value.screen
                    ?.step,
            )
            model.next(from = "phase")
            assertEquals(emptyList(), fake.completeCalls)
            assertEquals(2, fake.onboardingCalls.size)

            // The last step's own button does what it says.
            fake.completeAnswers += BridgeResult.Ok(onboarded)
            model.next(from = "ready")
            assertEquals(1, fake.completeCalls.size)
        }

    /** Both taps wait for the text typed just before them, and still are taps on the step they were made on. */
    @Test
    fun aDoubleTapBehindTypedTextMovesOneStep() =
        runTest {
            fake.onboardingAnswers += shows("body")
            val model = viewModel("body")
            fake.onboardingAnswers += shows("body")
            fake.onboardingAnswers += shows("phase")
            fake.onboardingAnswers += shows("ready", isLast = true)
            fake.onboardingHold = CompletableDeferred()
            val hold = fake.onboardingHold
            model.typed("bodyweight", "80")
            model.next(from = "body")
            model.next(from = "body")
            hold?.complete(Unit)
            assertEquals(listOf(0, 0, 1), fake.onboardingCalls.map { it.move })
            assertEquals(
                "phase",
                model.state.value.screen
                    ?.step,
            )
        }

    @Test
    fun aFailedCallKeepsTheScreenAndSaysSo() =
        runTest {
            fake.onboardingAnswers += shows("goals")
            val model = viewModel("goals")
            val before = model.state.value.screen
            fake.onboardingAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            model.change { it.copy(goals = listOf("fitter")) }
            assertEquals(BridgeProblem.Unexpected, model.state.value.problem)
            assertEquals(before, model.state.value.screen)
            assertFalse(model.state.value.busy)

            fake.onboardingAnswers += shows("goals", goals = listOf("fitter"))
            model.retry()
            val sent = fake.onboardingCalls.takeLast(2)
            assertEquals(sent[0], sent[1])
            assertNull(model.state.value.problem)
            assertEquals(
                listOf("fitter"),
                model.state.value.screen
                    ?.answers
                    ?.goals,
            )
        }

    @Test
    fun aFailedNewestKeepsTheNewestAnswerReceived() =
        runTest {
            fake.onboardingAnswers += shows("goals")
            val model = viewModel("goals")
            fake.onboardingAnswers += shows("goals", goals = listOf("leaner"))
            fake.onboardingAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            fake.onboardingHold = CompletableDeferred()
            val hold = fake.onboardingHold

            model.change { it.copy(goals = it.goals + "leaner") }
            model.change { it.copy(goals = it.goals + "stronger") }
            // The newest failed while the first was still out.
            assertEquals(BridgeProblem.Unexpected, model.state.value.problem)
            hold?.complete(Unit)

            // The first answer came late and is what the person sees, not the screen from before both taps.
            assertEquals(
                listOf("leaner"),
                model.state.value.screen
                    ?.answers
                    ?.goals,
            )
            assertEquals(BridgeProblem.Unexpected, model.state.value.problem)
            assertFalse(model.state.value.busy)
        }

    @Test
    fun retryWithNothingFailedSendsNothing() =
        runTest {
            fake.onboardingAnswers += shows("goals")
            val model = viewModel("goals")
            model.retry()
            assertEquals(1, fake.onboardingCalls.size)
        }

    @Test
    fun typedSendsTheText() =
        runTest {
            fake.onboardingAnswers += shows("body")
            val model = viewModel("body")
            fake.onboardingAnswers += shows("body")
            model.typed("bodyweight", "80,5")
            val sent = fake.onboardingCalls.last()
            assertEquals(TypedText("bodyweight", "80,5"), sent.typed)
            assertEquals(0, sent.move)
            assertEquals("body", sent.step)
        }

    @Test
    fun theLocaleIsReadAtEachRequest() =
        runTest {
            fake.onboardingAnswers += shows("goals")
            val model = viewModel("goals")
            locale = "nb-NO"
            fake.onboardingAnswers += shows("goals")
            model.change { it.copy(daysPerWeek = 4) }
            assertEquals(listOf("en-GB", "nb-NO"), fake.onboardingCalls.map { it.localeID })
        }

    private fun onReady(): OnboardingViewModel {
        fake.onboardingAnswers += shows("ready", goals = listOf("stronger"), isLast = true)
        return viewModel("ready")
    }

    private val onboarded = AppStatus(onboarded = true, revision = 3, summary = null, today = "2026-12-12")

    @Test
    fun finishSendsTheAnswersOnce() =
        runTest {
            val model = onReady()
            fake.completeAnswers += BridgeResult.Ok(onboarded)
            model.tapNext()
            model.tapNext()
            assertEquals(listOf(ANSWERS.copy(goals = listOf("stronger"))), fake.completeCalls)
            // No step move was sent: the finish is its own call, and the model's state moves the root on.
            assertEquals(1, fake.onboardingCalls.size)
            assertEquals(AppState.Ready(onboarded), appModel.state.value)
            assertNull(model.state.value.problem)
            assertFalse(model.state.value.busy)
        }

    @Test
    fun finishWhileBusyIsIgnored() =
        runTest {
            val model = onReady()
            fake.completeAnswers += BridgeResult.Ok(onboarded)
            fake.completeHold = CompletableDeferred()
            val hold = fake.completeHold
            model.tapNext()
            model.tapNext()
            model.change { it.copy(goals = emptyList()) }
            assertTrue(model.state.value.busy)
            assertEquals(1, fake.completeCalls.size)
            assertEquals(1, fake.onboardingCalls.size)
            hold?.complete(Unit)
            assertEquals(1, fake.completeCalls.size)
            assertFalse(model.state.value.busy)
        }

    @Test
    fun aFailedFinishStaysOnReadyAndSaysSo() =
        runTest {
            val model = onReady()
            fake.completeAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            model.tapNext()
            assertEquals(BridgeProblem.Unexpected, model.state.value.problem)
            assertEquals(
                "ready",
                model.state.value.screen
                    ?.step,
            )
            assertFalse(model.state.value.busy)
            // The status stays what it was: not onboarded, so the root stays on onboarding.
            assertEquals(false, (appModel.state.value as AppState.Ready).status.onboarded)

            // Retry repeats the finish (not the step before it).
            fake.completeAnswers += BridgeResult.Ok(onboarded)
            model.retry()
            assertEquals(2, fake.completeCalls.size)
            assertEquals(1, fake.onboardingCalls.size)
            assertNull(model.state.value.problem)
            assertEquals(AppState.Ready(onboarded), appModel.state.value)
        }

    @Test
    fun aRefusedTextIsKeptUntilThatFieldIsTypedAgain() =
        runTest {
            fake.onboardingAnswers += shows("body")
            val model = viewModel("body")
            fake.onboardingAnswers += BridgeResult.Ok(screen("body", ANSWERS, false).copy(typedInvalid = true))
            model.typed("bodyweight", "80kg")
            assertEquals("bodyweight", model.state.value.typedProblem)
            assertEquals(mapOf("bodyweight" to "80kg"), model.state.value.refused)

            // Another field typed fine, then a step away and back: the refusal and the person's text stay.
            fake.onboardingAnswers += BridgeResult.Ok(screen("body", ANSWERS, false))
            model.typed("height", "180")
            assertEquals(mapOf("bodyweight" to "80kg"), model.state.value.refused)
            fake.onboardingAnswers += shows("phase")
            model.tapNext()
            fake.onboardingAnswers += shows("body")
            model.back()
            assertEquals(mapOf("bodyweight" to "80kg"), model.state.value.refused)

            // Typed again, and Swift keeps it: the refusal ends.
            fake.onboardingAnswers += BridgeResult.Ok(screen("body", ANSWERS.copy(bodyweightKg = 80.0), false))
            model.typed("bodyweight", "80")
            assertNull(model.state.value.typedProblem)
            assertTrue(
                model.state.value.refused
                    .isEmpty(),
            )
        }

    @Test
    fun aRefusedHeightIsReadAgainInTheUnitPickedNext() =
        runTest {
            val inches = ANSWERS.copy(lengthUnit = "inch")
            fake.onboardingAnswers += BridgeResult.Ok(screen("equipment", inches, false))
            val model = viewModel("equipment")
            fake.onboardingAnswers += BridgeResult.Ok(screen("equipment", inches, false).copy(typedInvalid = true))
            model.typed("height", "180")
            assertEquals(mapOf("height" to "180"), model.state.value.refused)

            // Another edit leaves it as it is.
            fake.onboardingAnswers += BridgeResult.Ok(screen("equipment", inches.copy(sex = "male"), false))
            model.change { it.copy(sex = "male") }
            assertEquals(3, fake.onboardingCalls.size)
            assertEquals(mapOf("height" to "180"), model.state.value.refused)

            val metric = ANSWERS.copy(lengthUnit = "cm", sex = "male")
            fake.onboardingAnswers += BridgeResult.Ok(screen("equipment", metric, false))
            fake.onboardingAnswers += BridgeResult.Ok(screen("equipment", metric.copy(heightCm = 180.0), false))
            model.change { it.copy(lengthUnit = "cm") }
            val again = fake.onboardingCalls.last()
            assertEquals(TypedText("height", "180"), again.typed)
            assertEquals("cm", again.answers?.lengthUnit)
            assertTrue(
                model.state.value.refused
                    .isEmpty(),
            )
            assertEquals(
                180.0,
                model.state.value.screen
                    ?.answers
                    ?.heightCm,
            )
        }

    @Test
    fun anOlderAnswerCantEndANewerRefusal() =
        runTest {
            fake.onboardingAnswers += shows("body")
            val model = viewModel("body")
            // An edit goes out first and is held; its answer carries a height. The refused typing goes out after it.
            fake.onboardingAnswers += BridgeResult.Ok(screen("body", ANSWERS.copy(heightCm = 180.0), false))
            fake.onboardingAnswers += BridgeResult.Ok(screen("body", ANSWERS, false).copy(typedInvalid = true))
            fake.onboardingHold = CompletableDeferred()
            val hold = fake.onboardingHold
            model.change { it.copy(sex = "female") }
            model.typed("height", "18o")
            assertEquals(mapOf("height" to "18o"), model.state.value.refused)
            hold?.complete(Unit)
            assertEquals(mapOf("height" to "18o"), model.state.value.refused)
        }

    @Test
    fun editsAfterAFinishAreIgnored() =
        runTest {
            val model = onReady()
            fake.completeAnswers += BridgeResult.Ok(onboarded)
            model.tapNext()
            model.change { it.copy(goals = emptyList()) }
            assertEquals(1, fake.onboardingCalls.size)
        }

    @Test
    fun aRefusalFollowsTheNewerTextForTheSameField() =
        runTest {
            fake.onboardingAnswers += shows("body")
            val model = viewModel("body")
            fake.onboardingAnswers += BridgeResult.Ok(screen("body", ANSWERS, false).copy(typedInvalid = true))
            fake.onboardingAnswers += BridgeResult.Ok(screen("body", ANSWERS.copy(heightCm = 180.0), false))
            fake.onboardingHold = CompletableDeferred()
            val hold = fake.onboardingHold
            model.typed("height", "18o")
            model.typed("height", "180")
            hold?.complete(Unit)
            // The older answer (refused) arrives after the newer text was typed: it doesn't bring the refusal back.
            assertTrue(
                model.state.value.refused
                    .isEmpty(),
            )
        }

    @Test
    fun aFailedFirstCallHasNoScreenAndRetryLoadsTheStep() =
        runTest {
            fake.onboardingAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            val model = viewModel("goals")
            assertNull(model.state.value.screen)
            assertEquals(BridgeProblem.Unexpected, model.state.value.problem)
            assertFalse(model.state.value.busy)

            fake.onboardingAnswers += shows("goals")
            model.retry()
            assertEquals(2, fake.onboardingCalls.size)
            assertEquals(fake.onboardingCalls[0], fake.onboardingCalls[1])
            assertEquals(
                "goals",
                model.state.value.screen
                    ?.step,
            )
            assertNull(model.state.value.problem)
        }

    @Test
    fun aChangeSentWhileTypedTextIsOutKeepsTheTypedValue() =
        runTest {
            fake.onboardingAnswers += shows("body")
            val model = viewModel("body")
            fake.onboardingAnswers += BridgeResult.Ok(screen("body", ANSWERS.copy(bodyweightKg = 80.0), false))
            fake.onboardingAnswers +=
                BridgeResult.Ok(screen("body", ANSWERS.copy(bodyweightKg = 80.0, sex = "female"), false))
            fake.onboardingHold = CompletableDeferred()
            val hold = fake.onboardingHold

            model.typed("bodyweight", "80")
            model.change { it.copy(sex = "female") }
            // The change waits for Swift to read the text: sent now, it would carry no weight and its answer would drop it.
            assertEquals(2, fake.onboardingCalls.size)
            hold?.complete(Unit)

            val sent = fake.onboardingCalls.last()
            assertEquals(3, fake.onboardingCalls.size)
            assertNull(sent.typed)
            assertEquals(80.0, sent.answers?.bodyweightKg)
            assertEquals("female", sent.answers?.sex)
            assertEquals(
                80.0,
                model.state.value.screen
                    ?.answers
                    ?.bodyweightKg,
            )
            assertEquals(
                "female",
                model.state.value.screen
                    ?.answers
                    ?.sex,
            )
        }

    @Test
    fun twoFieldsTypedInQuickSuccessionBothReachSwift() =
        runTest {
            fake.onboardingAnswers += shows("body")
            val model = viewModel("body")
            fake.onboardingAnswers += BridgeResult.Ok(screen("body", ANSWERS.copy(heightCm = 180.0), false))
            fake.onboardingAnswers +=
                BridgeResult.Ok(screen("body", ANSWERS.copy(heightCm = 180.0, bodyweightKg = 80.0), false))
            fake.onboardingHold = CompletableDeferred()
            val hold = fake.onboardingHold

            model.typed("height", "180")
            model.typed("bodyweight", "80")
            hold?.complete(Unit)

            val sent = fake.onboardingCalls.last()
            assertEquals(TypedText("bodyweight", "80"), sent.typed)
            assertEquals(180.0, sent.answers?.heightCm)
            val shown =
                model.state.value.screen
                    ?.answers
            assertEquals(180.0, shown?.heightCm)
            assertEquals(80.0, shown?.bodyweightKg)
        }

    @Test
    fun theSameFieldTypedAgainWhileOutSendsOnlyTheLastText() =
        runTest {
            fake.onboardingAnswers += shows("body")
            val model = viewModel("body")
            fake.onboardingAnswers += shows("body")
            fake.onboardingAnswers += shows("body")
            fake.onboardingHold = CompletableDeferred()
            val hold = fake.onboardingHold

            model.typed("height", "1")
            model.typed("height", "18")
            model.typed("height", "180")
            hold?.complete(Unit)

            assertEquals(
                listOf(null, "1", "180"),
                fake.onboardingCalls.map { it.typed?.text },
            )
        }

    @Test
    fun aFailedTypedRequestHoldsTheRestUntilRetryHasSentIt() =
        runTest {
            fake.onboardingAnswers += shows("body")
            val model = viewModel("body")
            fake.onboardingAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            model.typed("bodyweight", "80")
            model.change { it.copy(sex = "female") }
            assertEquals(2, fake.onboardingCalls.size)
            assertEquals(BridgeProblem.Unexpected, model.state.value.problem)

            fake.onboardingAnswers += BridgeResult.Ok(screen("body", ANSWERS.copy(bodyweightKg = 80.0), false))
            fake.onboardingAnswers +=
                BridgeResult.Ok(screen("body", ANSWERS.copy(bodyweightKg = 80.0, sex = "female"), false))
            model.retry()

            assertEquals(listOf(null, "bodyweight", "bodyweight", null), fake.onboardingCalls.map { it.typed?.field })
            val sent = fake.onboardingCalls.last()
            assertEquals(80.0, sent.answers?.bodyweightKg)
            assertEquals("female", sent.answers?.sex)
        }

    @Test
    fun theNewActivityIdIsSpentOnceAChangeUsedIt() =
        runTest {
            val fresh = RecurringAnswer("id2", "bjj", listOf(2), 60, 8, "evening")
            fake.onboardingAnswers += shows("outside")
            val model = viewModel("outside")
            val added = RecurringAnswer("id", "bjj", listOf(2), 60, 8, "evening")
            assertTrue(
                model.state.value.draftActivityIds
                    .isEmpty(),
            )

            fake.onboardingAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            model.change { it.copy(recurring = it.recurring + added) }
            // The screen is the one before, whose new-activity id the failed change used: Add must wait.
            assertEquals(
                "id",
                model.state.value.screen
                    ?.newActivity
                    ?.id,
            )
            assertTrue("id" in model.state.value.draftActivityIds)

            fake.onboardingAnswers +=
                BridgeResult.Ok(
                    screen("outside", ANSWERS.copy(recurring = listOf(added)), false).copy(newActivity = fresh),
                )
            model.retry()
            val state = model.state.value
            assertEquals("id2", state.screen?.newActivity?.id)
            assertFalse(state.screen?.newActivity?.id in state.draftActivityIds)
        }

    private fun screen(
        step: String,
        answers: OnboardingAnswers,
        isLast: Boolean,
    ) = OnboardingScreen(
        step = step,
        position = 1,
        count = 9,
        canContinue = true,
        isLast = isLast,
        reusedProfile = false,
        answers = answers,
        goals = emptyList(),
        pickedGoalLabels = emptyList(),
        focus = emptyList(),
        focusFull = false,
        dayOptions = emptyList(),
        minuteOptions = emptyList(),
        sessionLength = "",
        equipment = emptyList(),
        rooms = emptyList(),
        experience = emptyList(),
        phases = emptyList(),
        sexes = emptyList(),
        activities = emptyList(),
        timesOfDay = emptyList(),
        newActivity = RecurringAnswer("id", "bjj", listOf(2), 60, 8, "evening"),
        activityMinutes = Bounds(15, 240, 15),
        intensity = Bounds(1, 10, 1),
        birthYears = Bounds(1926, 2016, 1),
        heights = Bounds(50, 300, 1),
        typedInvalid = false,
        shown = ShownMeasures(null, null, null, null),
        assessmentWeeks = 4,
    )

    private companion object {
        val ANSWERS =
            OnboardingAnswers(
                goals = emptyList(),
                focus = emptyList(),
                daysPerWeek = 3,
                minutesPerSession = 45,
                preferredDays = emptyList(),
                equipment = "fullGym",
                weightUnit = "kg",
                lengthUnit = "cm",
                rooms = emptyList(),
                experience = "novice",
                recurring = emptyList(),
                sex = "male",
                birthYear = null,
                heightCm = null,
                bodyweightKg = null,
                waistCm = null,
                shouldersCm = null,
                phase = null,
            )
    }
}
