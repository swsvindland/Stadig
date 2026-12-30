package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals

/** The check-ins' page over a fake bridge: when it asks Swift for them. */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroCheckInsViewModelTest {
    private val fake = FakeMacroAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()
    private val scope = CoroutineScope(dispatcher)
    private val model by lazy {
        fake.statusAnswers += BridgeResult.Ok(status(revision = 1))
        MacroAppModel(fake, { 7L }, MutableStateFlow("Europe/Oslo"), {}, scope)
    }

    @BeforeTest
    fun setMain() {
        Dispatchers.setMain(dispatcher)
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun status(revision: Long) =
        MacroAppStatus(onboarded = true, revision = revision, analysis = 1, today = "2026-12-16", supplements = false)

    private fun MacroCheckInsViewModel.shown() = scope.launch { state.collect {} }

    @Test
    fun aPageThatIsntShownDoesntAsk() =
        runTest {
            val page = MacroCheckInsViewModel(model)
            assertEquals(0, fake.checkInsCalls.size)
            fake.checkInsAnswers += BridgeResult.Ok(PlanFixtures.CHECK_INS)
            page.shown().cancel()
            assertEquals(listOf(CallMoment(7L, "Europe/Oslo")), fake.checkInsCalls)
            assertEquals(MacroPageState(PlanFixtures.CHECK_INS, null), page.state.value)

            fake.statusAnswers += BridgeResult.Ok(status(revision = 2))
            model.refresh()
            assertEquals(1, fake.checkInsCalls.size, "It has been left")
        }

    @Test
    fun aFailureIsAskedForAgain() =
        runTest {
            val page = MacroCheckInsViewModel(model)
            fake.checkInsAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            page.shown()
            assertEquals(MacroPageState<MacroCheckInsScreen>(null, BridgeProblem.Storage), page.state.value)
            fake.checkInsAnswers += BridgeResult.Ok(PlanFixtures.CHECK_INS)
            page.retry()
            assertEquals(MacroPageState(PlanFixtures.CHECK_INS, null), page.state.value)
        }

    /** An answer was refused, and the status is as it was: what's there now is still to be seen. */
    @Test
    fun aRefusalReadsThemAgain() =
        runTest {
            val page = MacroCheckInsViewModel(model)
            val without = PlanFixtures.CHECK_INS.copy(rows = PlanFixtures.CHECK_INS.rows.drop(1))
            fake.checkInsAnswers += BridgeResult.Ok(PlanFixtures.CHECK_INS)
            fake.checkInsAnswers += BridgeResult.Ok(without)
            page.shown()
            page.readAgain()
            assertEquals(without, page.state.value.screen)
        }
}
