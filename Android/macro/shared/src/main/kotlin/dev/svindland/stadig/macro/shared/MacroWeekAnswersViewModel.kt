package dev.svindland.stadig.macro.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.util.UUID

/** An answer the page on screen may not have from Swift yet. */
data class MacroGivenAnswer(
    /** Null for one that was taken back. */
    val choice: String?,
    /** The [MacroAppStatus.revision] it was saved with: a page of that revision has it. [NOT_SAVED_YET] while it's on its way. */
    val revision: Long,
)

/** A revision no page gets to. */
internal const val NOT_SAVED_YET = Long.MAX_VALUE

/** The questions with what has been [given] since, on a page read at [revision]. */
fun MacroWeekQuestions.with(
    given: Map<MacroAnsweringWeek, MacroGivenAnswer>,
    revision: Long,
): MacroWeekQuestions =
    copy(
        questions =
            questions.map { question ->
                val answer = given[MacroAnsweringWeek(checkIn, question.id)]
                if (answer != null && revision < answer.revision) question.copy(chosen = answer.choice) else question
            },
    )

/**
 * The answers given to the week's questions, wherever they're asked: a chip turns as it's tapped, and goes back if that wasn't saved.
 * It's the activity's own, since the check-in's questions are on more than one page, and one of them can go while an answer is under way.
 */
class MacroWeekAnswersViewModel(
    private val model: MacroAppModel,
) : ViewModel() {
    private val mutableGiven = MutableStateFlow<Map<MacroAnsweringWeek, MacroGivenAnswer>>(emptyMap())

    /** What the chips show over what their page has, by the question ([with]). */
    val given: StateFlow<Map<MacroAnsweringWeek, MacroGivenAnswer>> = mutableGiven.asStateFlow()

    /** The last answer to each that was saved. */
    private val saved = mutableMapOf<MacroAnsweringWeek, MacroGivenAnswer>()

    /** The newest tap on each, by its action: what comes of an earlier one isn't shown. */
    private val newest = mutableMapOf<MacroAnsweringWeek, String>()

    /** One goes at a time, in the order they were tapped. */
    private val turn = Mutex()

    /**
     * A tap on a [choice] of the [question], as it's shown, of the check-in with the id [checkIn]. One on the chosen one takes the answer
     * back. The model says what there is to say of it. A refusal may leave the status as it was, so [onRefused] is to have the page read
     * again.
     */
    fun answer(
        checkIn: String,
        question: MacroWeekQuestion,
        choice: String,
        onRefused: () -> Unit,
    ) {
        val about = MacroAnsweringWeek(checkIn, question.id)
        val wanted = choice.takeIf { it != question.chosen }
        val action = UUID.randomUUID().toString()
        newest[about] = action
        mutableGiven.update { it + (about to MacroGivenAnswer(wanted, NOT_SAVED_YET)) }
        viewModelScope.launch {
            // The model sees a tap through whatever becomes of the screen, and so is one that waits here for its turn.
            withContext(NonCancellable) {
                turn.withLock {
                    val answer = model.answerWeek(MacroWeekAnswer(action, checkIn, question.id, wanted))
                    val result = (answer as? BridgeResult.Ok)?.value
                    val refused = result?.result in REFUSALS
                    if (result != null && !refused) saved[about] = MacroGivenAnswer(wanted, result.status.revision)
                    if (newest[about] == action) {
                        val stands = saved[about]
                        mutableGiven.update { if (stands == null) it - about else it + (about to stands) }
                    }
                    if (refused) onRefused()
                }
            }
        }
    }
}

/** What was tapped isn't there any more, or the store kept a newer copy than this version can write. */
internal val REFUSALS = setOf(MacroPlanResults.CHANGED, MacroPlanResults.NOT_SAVED)
