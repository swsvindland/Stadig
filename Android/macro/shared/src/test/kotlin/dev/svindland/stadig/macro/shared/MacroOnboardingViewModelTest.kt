package dev.svindland.stadig.macro.shared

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
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** Setup's ViewModel over a fake bridge: what each call sends, that quick taps and typing are kept, and what a failure leaves. */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroOnboardingViewModelTest {
    private val fake = FakeMacroAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()

    @BeforeTest
    fun setMain() {
        Dispatchers.setMain(dispatcher)
        fake.statusAnswers += BridgeResult.Ok(MacroAppStatus(onboarded = false, revision = 0, today = "2026-12-14"))
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private val appModel by lazy {
        MacroAppModel(fake, { 0L }, MutableStateFlow("Europe/Oslo"), {}, CoroutineScope(dispatcher))
    }

    private val onboarded = BridgeResult.Ok(MacroAppStatus(onboarded = true, revision = 3, today = "2026-12-14"))

    /** Swift's next answer: the step's screen over [answers]. */
    private fun answer(
        step: String,
        answers: MacroOnboardingAnswers = OnboardingFixtures.FRESH,
        finishes: Boolean = false,
    ) {
        fake.onboardingAnswers += BridgeResult.Ok(OnboardingFixtures.screen(step, answers, finishes))
    }

    /** A ViewModel whose first answer is [step]'s screen over [answers]. */
    private fun at(
        step: String,
        answers: MacroOnboardingAnswers = OnboardingFixtures.FRESH,
        finishes: Boolean = false,
    ): MacroOnboardingViewModel {
        answer(step, answers, finishes)
        return MacroOnboardingViewModel(appModel, step, { "nb-NO" })
    }

    private val MacroOnboardingViewModel.now get() = state.value

    @Test
    fun theFirstRequestIsForTheWelcomeOrTheStepAskedFor() {
        answer("welcome")
        val model = MacroOnboardingViewModel(appModel, null, { "nb-NO" })
        assertEquals(listOf(MacroOnboardingRequest("welcome", 0, null, "nb-NO")), fake.onboardingCalls)
        assertEquals("welcome", model.now.screen?.step)
        assertEquals(OnboardingFixtures.FRESH, model.now.answers)

        at("weight")
        assertEquals("weight", fake.onboardingCalls.last().step)
    }

    @Test
    fun quickTapsAreBothKept() {
        val model = at("about")
        val leaner = OnboardingFixtures.FRESH.copy(goals = listOf("leaner"))
        val both = OnboardingFixtures.FRESH.copy(goals = listOf("leaner", "stronger"))
        answer("about", leaner)
        answer("about", both)
        val hold = CompletableDeferred<Unit>().also { fake.onboardingHold = it }

        model.change { it.copy(goals = it.goals + "leaner") }
        assertEquals(leaner, model.now.answers, "shown at once, before Swift answers")
        model.change { it.copy(goals = it.goals + "stronger") }
        assertEquals(both, fake.onboardingCalls.last().answers, "built on the first tap, not on Swift's last word")
        hold.complete(Unit)

        // The first answer came last and doesn't know of the second tap.
        assertEquals(both, model.now.answers)
        assertEquals(both, model.now.screen?.answers)
        assertFalse(model.now.busy)
    }

    @Test
    fun typingIsNotOverwrittenByAnOlderAnswer() {
        val model = at("weight", finishes = true)
        answer("weight", OnboardingFixtures.FRESH.copy(weightText = "8"))
        val hold = CompletableDeferred<Unit>().also { fake.onboardingHold = it }
        model.change { it.copy(weightText = "8") }
        val second = CompletableDeferred<Unit>().also { fake.onboardingHold = it }
        answer("weight", OnboardingFixtures.FRESH.copy(weightText = "82"))
        model.change { it.copy(weightText = "82") }

        hold.complete(Unit)
        assertEquals("82", model.now.answers?.weightText)
        assertTrue(model.now.busy, "the newest is still out")
        second.complete(Unit)
        assertEquals("82", model.now.answers?.weightText)
        assertFalse(model.now.busy)
    }

    @Test
    fun nextAndBackMoveAndCarryTheAnswers() {
        val model = at("about", OnboardingFixtures.ANSWERS)
        answer("weight", OnboardingFixtures.ANSWERS)
        model.next()
        assertEquals(
            MacroOnboardingRequest("about", 1, OnboardingFixtures.ANSWERS, "nb-NO"),
            fake.onboardingCalls.last(),
        )
        assertEquals("weight", model.now.screen?.step)

        answer("about", OnboardingFixtures.ANSWERS)
        assertTrue(model.back())
        assertEquals(
            MacroOnboardingRequest("weight", -1, OnboardingFixtures.ANSWERS, "nb-NO"),
            fake.onboardingCalls.last(),
        )
        assertEquals("about", model.now.screen?.step)
    }

    @Test
    fun backOnTheWelcomeLeaves() {
        val model = at("welcome")
        assertFalse(model.back())
        assertEquals(1, fake.onboardingCalls.size)
    }

    @Test
    fun whileAMoveIsUnderWayTheRestWaitsForItsStep() {
        val model = at("about", OnboardingFixtures.ANSWERS)
        answer("weight", OnboardingFixtures.ANSWERS)
        val hold = CompletableDeferred<Unit>().also { fake.onboardingHold = it }
        model.next()
        model.next()
        model.change { it.copy(goals = emptyList()) }
        assertTrue(model.back(), "taken, so it doesn't leave the app")
        assertEquals(2, fake.onboardingCalls.size)
        hold.complete(Unit)
        assertEquals("weight", model.now.screen?.step)
        assertEquals(OnboardingFixtures.ANSWERS, model.now.answers)
    }

    @Test
    fun theButtonThatFinishesFinishes() {
        val model = at("start", OnboardingFixtures.ANSWERS, finishes = true)
        fake.completeAnswers += onboarded
        model.next()
        assertEquals(listOf(OnboardingFixtures.ANSWERS), fake.completeCalls)
        assertEquals(MacroAppState.Ready(onboarded.value), appModel.state.value)
        assertFalse(model.now.busy)

        // Done: the screen is on its way out, and nothing it sends counts.
        model.next()
        model.change { it.copy(goals = emptyList()) }
        assertTrue(model.back())
        assertEquals(1, fake.completeCalls.size)
        assertEquals(1, fake.onboardingCalls.size)
    }

    /** With no weight setup ends there; typed a moment before the button, a weight isn't in the screen shown yet, so Swift is asked. */
    @Test
    fun aWeightTypedJustBeforeTheButtonIsNotSkipped() {
        val model = at("weight", finishes = true)
        val typed = OnboardingFixtures.FRESH.copy(weightText = "82")
        answer("weight", typed)
        answer("start", typed, finishes = true)
        val hold = CompletableDeferred<Unit>().also { fake.onboardingHold = it }
        model.change { it.copy(weightText = "82") }
        model.next()
        hold.complete(Unit)
        assertEquals(emptyList(), fake.completeCalls)
        assertEquals(MacroOnboardingRequest("weight", 1, typed, "nb-NO"), fake.onboardingCalls.last())
        assertEquals("start", model.now.screen?.step)
    }

    /** Cleared a moment before the button: Swift stays on the step, where the button now ends setup, so the tap does. */
    @Test
    fun aWeightClearedJustBeforeTheButtonFinishes() {
        val model = at("weight", OnboardingFixtures.ANSWERS)
        val cleared = OnboardingFixtures.ANSWERS.copy(weightText = "")
        answer("weight", cleared, finishes = true)
        answer("weight", cleared, finishes = true)
        fake.completeAnswers += onboarded
        val hold = CompletableDeferred<Unit>().also { fake.onboardingHold = it }
        model.change { it.copy(weightText = "") }
        model.next()
        hold.complete(Unit)
        assertEquals(listOf(cleared), fake.completeCalls)
        assertEquals(MacroAppState.Ready(onboarded.value), appModel.state.value)
        assertFalse(model.now.busy)
    }

    @Test
    fun aRefusedWeightTypedJustBeforeTheButtonStays() {
        val model = at("weight", finishes = true)
        val refused = OnboardingFixtures.FRESH.copy(weightText = "8")
        answer("weight", refused)
        answer("weight", refused)
        val hold = CompletableDeferred<Unit>().also { fake.onboardingHold = it }
        model.change { it.copy(weightText = "8") }
        model.next()
        hold.complete(Unit)
        assertEquals(emptyList(), fake.completeCalls)
        assertEquals("weight", model.now.screen?.step)
        assertFalse(model.now.busy)
    }

    @Test
    fun aSecondFinishWhileOneRunsIsIgnored() {
        val model = at("start", OnboardingFixtures.ANSWERS, finishes = true)
        fake.completeAnswers += onboarded
        val hold = CompletableDeferred<Unit>().also { fake.completeHold = it }
        model.next()
        assertTrue(model.now.busy)
        model.next()
        model.retry()
        hold.complete(Unit)
        assertEquals(1, fake.completeCalls.size)
        assertEquals(MacroAppState.Ready(onboarded.value), appModel.state.value)
    }

    @Test
    fun aFinishThatFailsSaysSoAndCanBeTriedAgain() {
        val model = at("start", OnboardingFixtures.ANSWERS, finishes = true)
        fake.completeAnswers += BridgeResult.Failed(BridgeProblem.Storage)
        model.next()
        assertEquals(BridgeProblem.Storage, model.now.problem)
        assertEquals("start", model.now.screen?.step)
        assertFalse(model.now.busy)

        fake.completeAnswers += BridgeResult.Failed(BridgeProblem.Storage)
        model.retry()
        // The button itself works too.
        fake.completeAnswers += onboarded
        model.next()
        assertNull(model.now.problem)
        assertEquals(List(3) { OnboardingFixtures.ANSWERS }, fake.completeCalls)
        assertEquals(MacroAppState.Ready(onboarded.value), appModel.state.value)
    }

    @Test
    fun aScreenThatFailsKeepsWhatWasPickedAndIsSentAgain() {
        val model = at("about")
        val picked = OnboardingFixtures.FRESH.copy(goals = listOf("leaner"))
        fake.onboardingAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
        model.change { it.copy(goals = listOf("leaner")) }
        assertEquals(BridgeProblem.Unexpected, model.now.problem)
        assertEquals(picked, model.now.answers)
        assertEquals("about", model.now.screen?.step)

        answer("about", picked)
        model.retry()
        assertEquals(picked, fake.onboardingCalls.last().answers)
        assertNull(model.now.problem)
        assertEquals(picked, model.now.screen?.answers)
        // Nothing left to retry.
        model.retry()
        assertEquals(3, fake.onboardingCalls.size)
    }

    @Test
    fun aFirstRequestThatFailsCanBeTriedAgain() {
        fake.onboardingAnswers += BridgeResult.Failed(BridgeProblem.Storage)
        val model = MacroOnboardingViewModel(appModel, null, { "nb-NO" })
        assertNull(model.now.screen)
        assertEquals(BridgeProblem.Storage, model.now.problem)
        model.next()
        model.change { it.copy(goals = listOf("leaner")) }
        assertEquals(1, fake.onboardingCalls.size, "there's nothing to answer yet")
        answer("welcome")
        model.retry()
        assertEquals("welcome", model.now.screen?.step)
        assertNull(model.now.problem)
    }
}
