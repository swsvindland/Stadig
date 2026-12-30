package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.swift.BridgeProblem
import kotlinx.coroutines.CompletableDeferred

/**
 * Something that failed while the app was open. [MacroAppModel.problem] holds it until it's put right or the person dismisses it, so
 * it outlives the page, a rotation and whatever has gone well since.
 */
class MacroProblem(
    /** What it's about: what the person did, or what was read. A newer failure about the same takes this one's place. */
    val about: Any,
    /** What went wrong, for the few kinds a screen tells apart. Null when Swift answered, and refused ([refusal]). */
    val problem: BridgeProblem?,
    /** What the person did that wasn't saved, to say it by ([ReceiptText.failed]). Null when it was only a read that failed. */
    val tap: MacroTap?,
    /** Swift's answer when it refused. */
    val refusal: MacroRefusal? = null,
    /**
     * The id of the action that failed, when a later one can finish it and say so ([MacroPlanResult.finished]), or the same tap made
     * again is that one ([MacroAppModel.canTryAgain]).
     */
    internal val action: String? = null,
    /**
     * The person let go of it ([MacroAppModel.dismiss]): whatever of it was still to be sent isn't. Not when it's over in any other way,
     * put right or with a newer one in its place, since what it was for is then done, or still to be.
     */
    internal val letGo: () -> Unit = {},
    /**
     * What trying again does: sends the very same request with the action it had, or reads again. Null when Swift has said that it
     * wouldn't change anything, and all there is to do is let go of it.
     */
    val again: (() -> Unit)?,
) {
    private val end = CompletableDeferred<Boolean>()

    /**
     * Waits for the end of it. True once it has been put right: what was tapped is in, or trying again found nothing left to do. A
     * sheet that stayed open over it closes by that, since [MacroAppModel.problem] goes the same way however one ends. False when the
     * person let go of it, and when something else is said in its place: trying again failed once more, or was refused.
     */
    suspend fun putRight(): Boolean = end.await()

    internal fun ended(putRight: Boolean) {
        end.complete(putRight)
    }
}

/**
 * An answer that can be a refusal: a write to the log's with [MacroReceipt.canRetry], and a change to the plan's that's
 * [MacroPlanResults.CHANGED] or [MacroPlanResults.NOT_SAVED].
 */
sealed interface MacroRefusal

/**
 * A receipt there is to say of something done, with its Undo if it has one. It's another one each time, whether or not the receipts
 * are equal.
 */
class MacroNews(
    val receipt: MacroReceipt,
    /** The food that was deleted, by its id, or the first of those that were as they were asked for: the page's row, which has gone. */
    val row: String? = null,
)

/** What a tap asks to have written, in the words the page has for it: all there is to say it by when it wasn't, as a rule. */
data class MacroTap(
    val doing: MacroDoing,
    /** The food's or the meal's name; null for what has none, such as a whole day's meals. */
    val name: String?,
    /** How many foods it is, for several that are said by their number. */
    val foods: Int? = null,
)

/**
 * [START] is a plan's, [CHANGE] what a card's button does to the plan or the week's check-in ([MacroPlanChanges]), and [ANSWER] an
 * answer to the week. They have no name, and may have stopped half way. So may [MARK], a day marked or its mark taken back. [PUT_AWAY] is
 * "Not now", which writes nothing to the store.
 */
enum class MacroDoing { SAVE, DELETE, UNDO, START, CHANGE, ANSWER, MARK, PUT_AWAY }
