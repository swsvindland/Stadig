package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.swift.BridgeProblem

/**
 * What a write came to, for the line that says so ([ReceiptText.line]). The model sends every write's to
 * [MacroAppModel.outcomes], whichever page asked and whether or not it's still there.
 */
sealed interface MacroOutcome {
    /** Swift answered: what was done, and what takes it back, or that the store took none of it. */
    data class Done(
        val receipt: MacroReceipt,
    ) : MacroOutcome

    /** The call failed, so nothing was done. */
    data class Failed(
        val tap: MacroTap,
        val problem: BridgeProblem,
    ) : MacroOutcome
}

/** What a tap asks to have written, in the words the page has for it: all there is to say it by when Swift couldn't answer. */
data class MacroTap(
    val doing: MacroDoing,
    /** The food's or the meal's name; null for what has none, such as a whole day's meals. */
    val name: String?,
)

enum class MacroDoing { SAVE, DELETE, UNDO }
