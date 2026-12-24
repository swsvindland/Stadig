package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.swift.BridgeProblem

/**
 * Something that failed while the app was open. [MacroAppModel.problem] holds it until it's put right or the person dismisses it, so
 * it outlives the page, a rotation and whatever has gone well since.
 */
class MacroProblem(
    /** What it's about: what the person did, or what was read. A newer failure about the same takes this one's place. */
    val about: Any,
    /** What went wrong, for the few kinds a screen tells apart. */
    val problem: BridgeProblem,
    /** What the person did that wasn't saved, to say it by ([ReceiptText.failed]). Null when it was only a read that failed. */
    val tap: MacroTap?,
    /** What trying again does: sends the very same request with the action it had, or reads again. */
    val again: () -> Unit,
)

/**
 * A receipt there is to say, with its Undo if it has one. It's another one each time: the store refusing the same food twice is said
 * twice, though the two receipts are equal.
 */
class MacroNews(
    val receipt: MacroReceipt,
)

/** What a tap asks to have written, in the words the page has for it: all there is to say it by when Swift couldn't answer. */
data class MacroTap(
    val doing: MacroDoing,
    /** The food's or the meal's name; null for what has none, such as a whole day's meals. */
    val name: String?,
)

/** [START] is a plan's: it has no name, and may have stopped half way. */
enum class MacroDoing { SAVE, DELETE, UNDO, START }
