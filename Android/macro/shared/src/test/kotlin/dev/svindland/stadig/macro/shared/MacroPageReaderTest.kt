package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** What a page asks for by itself. When it's asked for by being shown is Plan's to say (MacroPlanViewModelTest), as the first on it. */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroPageReaderTest {
    private val fake = FakeMacroAppBridge()
    private val answers = ArrayDeque<CompletableDeferred<BridgeResult<String>>>()

    private fun TestScope.reader(): MacroPageReader<String> {
        fake.statusAnswers +=
            BridgeResult.Ok(MacroAppStatus(true, revision = 1, analysis = 1, today = "2026-12-16", supplements = false))
        val model = MacroAppModel(fake, { 7L }, MutableStateFlow("Europe/Oslo"), {}, backgroundScope)
        return MacroPageReader(backgroundScope, model) {
            CompletableDeferred<BridgeResult<String>>().also(answers::add).await()
        }
    }

    /** A page that has changed what it asks for waits for the answer to that. */
    @Test
    fun askingEndsWithItsAnswer() =
        runTest(UnconfinedTestDispatcher()) {
            val reader = reader()
            val asking = reader.pull()
            assertFalse(asking.isCompleted)
            answers[0].complete(BridgeResult.Ok("a month"))
            assertTrue(asking.isCompleted)
            assertEquals(MacroPageState("a month", null), reader.state.value)

            // Though nothing has moved.
            reader.pull()
            answers[1].complete(BridgeResult.Failed(BridgeProblem.Storage))
            assertEquals(MacroPageState("a month", BridgeProblem.Storage), reader.state.value)
        }

    @Test
    fun anAnswerToAnOlderQuestionIsDropped() =
        runTest(UnconfinedTestDispatcher()) {
            val reader = reader()
            val month = reader.pull()
            val year = reader.pull()
            answers[1].complete(BridgeResult.Ok("a year"))
            answers[0].complete(BridgeResult.Ok("a month"))
            assertTrue(month.isCompleted && year.isCompleted)
            assertEquals(MacroPageState("a year", null), reader.state.value)
        }
}
