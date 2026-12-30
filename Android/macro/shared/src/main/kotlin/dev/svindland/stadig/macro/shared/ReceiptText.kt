package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale

/**
 * How the page writes a day within a sentence, "tomorrow" or "Sat, Dec 12", a time, "12:30" or "12:30 PM", and a time that may be on
 * another day, "Mon 12:30 PM", as the phone has them.
 */
class ReceiptMoments(
    val day: (MacroRelativeDay) -> String,
    val time: (Long) -> String,
    val moment: (MacroMoment) -> String,
)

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
     * the plan is here as it stands today only where it is, which is what [planShows] says: on the Plan tab, and in a sheet.
     */
    fun failed(
        problem: MacroProblem,
        planShows: Boolean,
        strings: Strings,
    ): String? {
        val refusal = problem.refusal
        // Food the store wouldn't take is known by its name or its number, as iOS says it. For the rest there's what was tapped.
        if (refusal is MacroReceipt && refusal.kind == MacroReceipts.NOT_SAVED && refusal.foods > 0) {
            return named(refusal, R.string.receipt_not_saved, R.plurals.receipt_not_saved_foods, strings)
        }
        if (refusal is MacroPlanResult) return refused(refusal, problem.tap?.doing, planShows, strings)
        return problem.tap?.let { failed(it, strings) }
    }

    private fun refused(
        answer: MacroPlanResult,
        doing: MacroDoing?,
        planShows: Boolean,
        strings: Strings,
    ): String {
        val onAPage = doing in listOf(MacroDoing.CHANGE, MacroDoing.ANSWER, MacroDoing.DELETE)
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
    ): String =
        when (tap.doing) {
            MacroDoing.SAVE -> notSaved(tap, strings)

            MacroDoing.DELETE -> strings.named(tap.name, R.string.receipt_not_deleted, R.string.receipt_not_deleted_any)

            // What was taken back has gone from the page, and its name with it.
            MacroDoing.UNDO -> strings.get(R.string.receipt_not_undone)

            // It may be running already, with something left to save.
            MacroDoing.START -> strings.get(R.string.receipt_plan_not_started)

            MacroDoing.CHANGE -> strings.get(R.string.receipt_change_not_finished)

            MacroDoing.ANSWER -> strings.get(R.string.receipt_answer_not_finished)

            MacroDoing.MARK -> strings.get(R.string.receipt_day_not_marked)

            MacroDoing.PUT_AWAY -> strings.get(R.string.receipt_not_put_away)
        }

    private fun notSaved(
        tap: MacroTap,
        strings: Strings,
    ): String =
        tap.foods?.let { strings.plural(R.plurals.receipt_not_saved_foods, it, it) }
            ?: strings.named(tap.name, R.string.receipt_not_saved, R.string.receipt_not_saved_any)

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
        moments: ReceiptMoments,
    ): String? {
        val unsaved = receipt.unsaved ?: return done(receipt, strings, locale, moments)
        if (receipt.kind == MacroReceipts.UNDONE) {
            val all = receipt.foods + unsaved
            return strings.plural(R.plurals.receipt_not_undone_foods, all, unsaved, all)
        }
        val not = strings.plural(R.plurals.receipt_not_saved_foods, unsaved, unsaved)
        val done = done(receipt, strings, locale, moments) ?: return not
        return strings.get(R.string.receipt_some_not_saved, done, not)
    }

    /**
     * What Undo does, on a row that's near what was deleted and has nothing else to say so: "Undo deleting Oats". Null when nothing was
     * deleted, or there's no taking it back: no row has an Undo of a food that was logged, say, which it isn't about.
     */
    fun undoDeleting(
        receipt: MacroReceipt,
        strings: Strings,
    ): String? {
        if (receipt.kind != MacroReceipts.DELETED || receipt.undo == null) return null
        return named(receipt, R.string.receipt_undo_deleted, R.plurals.receipt_undo_deleted_foods, strings)
    }

    private fun done(
        receipt: MacroReceipt,
        strings: Strings,
        locale: Locale,
        moments: ReceiptMoments,
    ): String? =
        when (receipt.kind) {
            MacroReceipts.LOGGED,
            MacroReceipts.LOGGED_AGAIN,
            MacroReceipts.LOGGED_MEAL,
            MacroReceipts.LOGGED_MEALS,
            -> {
                logged(receipt, strings, locale)
            }

            // Counted, and not named, as iOS has it. What was copied is new to its day, so its calories are said too.
            MacroReceipts.MOVED -> {
                val place = place(receipt, strings, moments)
                val moved = strings.plural(R.plurals.receipt_moved, receipt.foods, receipt.foods, place)
                fast(receipt, strings)?.let { strings.get(R.string.receipt_and_fast, moved, it) } ?: moved
            }

            MacroReceipts.COPIED -> {
                val place = place(receipt, strings, moments)
                strings.plural(
                    R.plurals.receipt_copied,
                    receipt.foods,
                    receipt.foods,
                    place,
                    amount(receipt, strings, locale),
                )
            }

            MacroReceipts.DELETED -> {
                named(receipt, R.string.receipt_deleted, R.plurals.receipt_deleted_foods, strings)
            }

            MacroReceipts.MEAL_SAVED -> {
                strings.plural(R.plurals.receipt_meal_saved, receipt.foods, receipt.name.orEmpty(), receipt.foods)
            }

            MacroReceipts.MEAL_UPDATED -> {
                strings.get(R.string.receipt_meal_updated, receipt.name.orEmpty())
            }

            MacroReceipts.MEAL_DELETED -> {
                strings.get(R.string.receipt_deleted, receipt.name.orEmpty())
            }

            MacroReceipts.WEIGHED_IN -> {
                receipt.weight?.let {
                    val weight = strings.get(R.string.number_with_unit, MacroNumbers.marked(it.text, locale), it.unit)
                    strings.get(R.string.receipt_weighed_in, weight)
                }
            }

            MacroReceipts.WATER -> {
                receipt.tracker?.volume?.let {
                    strings.get(R.string.receipt_water, counted(it.value, it.unit, strings, locale))
                }
            }

            MacroReceipts.DOSES_TAKEN -> {
                receipt.tracker?.doses?.let {
                    strings.plural(R.plurals.receipt_doses_taken, it, it, receipt.tracker.time.orEmpty())
                }
            }

            MacroReceipts.EXTRA_TAKEN -> {
                receipt.tracker?.serving?.let {
                    val serving = counted(it.count, it.unit, strings, locale)
                    strings.get(R.string.receipt_extra_taken, receipt.name.orEmpty(), serving)
                }
            }

            MacroReceipts.FAST_STARTED -> {
                val from = receipt.tracker?.from
                val goal = receipt.tracker?.goal
                if (from == null || goal == null) {
                    null
                } else {
                    strings.get(R.string.receipt_fast_started, moments.moment(from), FastText.goal(goal, strings))
                }
            }

            MacroReceipts.FAST_ENDED -> {
                receipt.tracker?.lasted?.let {
                    strings.get(R.string.receipt_fast_ended, FastText.duration(it, strings))
                }
            }

            else -> {
                null
            }
        }

    /** "250 ml" or "2 softgels". */
    private fun counted(
        value: Double,
        unit: String,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.number_with_unit, MacroNumbers.amount(value, locale), unit)

    /** Where foods were taken: "today, 9:00", "tomorrow", "3 days" or "now". */
    private fun place(
        receipt: MacroReceipt,
        strings: Strings,
        moments: ReceiptMoments,
    ): String {
        val days = receipt.toDays
        if (days != null) return strings.plural(R.plurals.receipt_days, days, days)
        val day = receipt.toDay?.let(moments.day) ?: return strings.get(R.string.receipt_now)
        val time = receipt.toMillis?.let(moments.time) ?: return day
        return strings.get(R.string.list_joined, day, time)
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

    /** "165 kcal", or "63 mg caffeine" for a drink with next to none. "Ended your 14 h fast" goes before either. */
    private fun amount(
        receipt: MacroReceipt,
        strings: Strings,
        locale: Locale,
    ): String {
        val caffeine = receipt.caffeine
        return fast(receipt, strings)
            ?: if (caffeine == null) {
                strings.get(R.string.receipt_kcal, MacroNumbers.whole(receipt.kcal, locale))
            } else {
                strings.get(R.string.receipt_caffeine, MacroNumbers.whole(caffeine, locale))
            }
    }

    /** What the food did to a fast: "ended your 14 h fast". */
    private fun fast(
        receipt: MacroReceipt,
        strings: Strings,
    ): String? {
        val change = receipt.fast ?: return null
        return when (change.kind) {
            MacroFastChanges.RUNNING -> strings.get(R.string.receipt_fast_runs)
            else -> change.lasted?.let { strings.get(R.string.receipt_ended_fast, FastText.duration(it, strings)) }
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
