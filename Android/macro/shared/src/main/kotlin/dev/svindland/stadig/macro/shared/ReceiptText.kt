package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale

/**
 * The line that says what an action did, in iOS's words. What was done, to what, and which of a drink's numbers says most are
 * Swift's ([MacroReceipt]). `locale` is the phone's, for numbers.
 */
object ReceiptText {
    /** "Logged Greek yogurt · 165 kcal". Null when there's nothing to say: nothing was done, or it was an Undo. */
    fun line(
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

            MacroReceipts.NOT_SAVED -> {
                named(receipt, R.string.receipt_not_saved, R.plurals.receipt_not_saved_foods, strings)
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
            // Some weren't saved: that's the news, whatever they were.
            of != null -> {
                strings.plural(R.plurals.receipt_logged_some, of, foods, of, amount)
            }

            receipt.kind == MacroReceipts.LOGGED_AGAIN -> {
                strings.plural(R.plurals.receipt_logged_again, foods, foods, amount)
            }

            meals != null -> {
                strings.plural(R.plurals.receipt_logged_meals, meals, meals, amount)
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
