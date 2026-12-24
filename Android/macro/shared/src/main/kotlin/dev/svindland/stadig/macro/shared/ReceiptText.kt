package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale

/**
 * The line that says what an action did, in iOS's words. What was done, to what, and which of a drink's numbers says most are
 * Swift's ([MacroReceipt]). `locale` is the one for numbers (`numberLocale()`).
 */
object ReceiptText {
    /**
     * The kinds with nothing to say, since the page shows it: an Undo that brought all of it back, and nothing done. The refusals
     * aren't receipts to say but problems ([failed]). A kind that's in none of these still needs its words, and ReceiptTextTest
     * lists those.
     */
    val SILENT = setOf(MacroReceipts.SAVED, MacroReceipts.UNDONE, MacroReceipts.NOTHING)

    /**
     * That it failed or was refused: "Couldn't save Oats". Null for a read, which has no tap to say it by. A start's refusal says that
     * the plan is here as it stands today only where it is: on the Plan tab, by [planShows].
     */
    fun failed(
        problem: MacroProblem,
        planShows: Boolean,
        strings: Strings,
    ): String? {
        val refusal = problem.refusal
        // What the store wouldn't take is known by its name or its number, as iOS says it. For the rest there's what was tapped.
        if (refusal is MacroReceipt && refusal.kind == MacroReceipts.NOT_SAVED) {
            return named(refusal, R.string.receipt_not_saved, R.plurals.receipt_not_saved_foods, strings)
        }
        if (refusal is MacroPlanResult) return refused(refusal, problem.tap?.doing, planShows, strings)
        return problem.tap?.let { failed(it, strings) }
    }

    /** What a start's refusal says, on the sheet that asked: [MacroPlanResults.CHANGED], or that it wasn't saved. */
    fun refused(
        answer: MacroPlanResult,
        strings: Strings,
    ): String = refused(answer, MacroDoing.START, planShows = true, strings)

    private fun refused(
        answer: MacroPlanResult,
        doing: MacroDoing?,
        planShows: Boolean,
        strings: Strings,
    ): String {
        val onAPage = doing == MacroDoing.CHANGE || doing == MacroDoing.ANSWER
        val notSaved = answer.result == MacroPlanResults.NOT_SAVED
        return strings.get(
            when {
                notSaved && onAPage -> R.string.receipt_change_not_saved
                notSaved -> R.string.receipt_plan_not_saved
                doing == MacroDoing.CHANGE -> R.string.receipt_change_changed
                doing == MacroDoing.ANSWER -> R.string.receipt_answer_changed
                planShows -> R.string.receipt_plan_changed_here
                else -> R.string.receipt_plan_changed
            },
        )
    }

    private fun failed(
        tap: MacroTap,
        strings: Strings,
    ): String {
        val name = tap.name
        return when (tap.doing) {
            MacroDoing.SAVE -> strings.named(name, R.string.receipt_not_saved, R.string.receipt_not_saved_any)

            MacroDoing.DELETE -> strings.named(name, R.string.receipt_not_deleted, R.string.receipt_not_deleted_any)

            // What was taken back has gone from the page, and its name with it.
            MacroDoing.UNDO -> strings.get(R.string.receipt_not_undone)

            // It may be running already, with something left to save.
            MacroDoing.START -> strings.get(R.string.receipt_plan_not_started)

            MacroDoing.CHANGE -> strings.get(R.string.receipt_change_not_finished)

            MacroDoing.ANSWER -> strings.get(R.string.receipt_answer_not_finished)
        }
    }

    private fun Strings.named(
        name: String?,
        one: Int,
        any: Int,
    ): String = if (name == null) get(any) else get(one, name)

    /**
     * "Logged Greek yogurt · 165 kcal", and how many the store passed over when it took only some, which is said whatever was done.
     * Null when there's nothing to say.
     */
    fun line(
        receipt: MacroReceipt,
        strings: Strings,
        locale: Locale,
    ): String? {
        val unsaved = receipt.unsaved ?: return done(receipt, strings, locale)
        if (receipt.kind == MacroReceipts.UNDONE) {
            val all = receipt.foods + unsaved
            return strings.plural(R.plurals.receipt_not_undone_foods, all, unsaved, all)
        }
        val not = strings.plural(R.plurals.receipt_not_saved_foods, unsaved, unsaved)
        val done = done(receipt, strings, locale) ?: return not
        return strings.get(R.string.receipt_some_not_saved, done, not)
    }

    private fun done(
        receipt: MacroReceipt,
        strings: Strings,
        locale: Locale,
    ): String? =
        when (receipt.kind) {
            MacroReceipts.LOGGED,
            MacroReceipts.LOGGED_AGAIN,
            MacroReceipts.LOGGED_MEAL,
            MacroReceipts.LOGGED_MEALS,
            -> {
                logged(receipt, strings, locale)
            }

            MacroReceipts.DELETED -> {
                named(receipt, R.string.receipt_deleted, R.plurals.receipt_deleted_foods, strings)
            }

            else -> {
                null
            }
        }

    private fun logged(
        receipt: MacroReceipt,
        strings: Strings,
        locale: Locale,
    ): String {
        val amount = amount(receipt, strings, locale)
        val foods = receipt.foods
        val of = receipt.of
        val name = receipt.name
        val meals = receipt.meals
        return when {
            receipt.kind == MacroReceipts.LOGGED_AGAIN -> {
                strings.plural(R.plurals.receipt_logged_again, foods, foods, amount)
            }

            meals != null -> {
                strings.plural(R.plurals.receipt_logged_meals, meals, meals, amount)
            }

            // Some of the meal was left out on purpose. The store may have passed over more of it, which is said after.
            name != null && of != null -> {
                strings.get(R.string.receipt_logged_part, name, foods, of, amount)
            }

            name != null -> {
                strings.get(R.string.receipt_logged, name, amount)
            }

            else -> {
                strings.plural(R.plurals.receipt_logged_foods, foods, foods, amount)
            }
        }
    }

    /** "165 kcal", or "63 mg caffeine" for a drink with next to none. */
    private fun amount(
        receipt: MacroReceipt,
        strings: Strings,
        locale: Locale,
    ): String {
        val caffeine = receipt.caffeine
        return if (caffeine == null) {
            strings.get(R.string.receipt_kcal, MacroNumbers.whole(receipt.kcal, locale))
        } else {
            strings.get(R.string.receipt_caffeine, MacroNumbers.whole(caffeine, locale))
        }
    }

    private fun named(
        receipt: MacroReceipt,
        one: Int,
        several: Int,
        strings: Strings,
    ): String {
        val name = receipt.name ?: return strings.plural(several, receipt.foods, receipt.foods)
        return strings.get(one, name)
    }
}

/** Whether it has nothing to say ([ReceiptText.SILENT]). An Undo that brought only some of it back does. */
internal val MacroReceipt.isSilent: Boolean
    get() = kind in ReceiptText.SILENT && unsaved == null
