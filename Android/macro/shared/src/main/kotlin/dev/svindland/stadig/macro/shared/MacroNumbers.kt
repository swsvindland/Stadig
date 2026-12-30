package dev.svindland.stadig.macro.shared

import java.text.DecimalFormatSymbols
import java.text.NumberFormat
import java.util.Locale

/**
 * Numbers as every screen writes them. Swift has rounded them; here they get the separators of the phone's own locale in English's
 * digits (`numberLocale()`): a Brazilian's "2.670", and no Arabic digits in an English sentence.
 */
object MacroNumbers {
    /** A whole number as the locale writes it, "2,670": iOS's `Format.whole`. */
    fun whole(
        value: Int,
        locale: Locale,
    ): String = NumberFormat.getIntegerInstance(locale).format(value)

    /** An amount that Swift has rounded, with no more decimals than it has left: "2,150", "3.2", "0.45". */
    fun amount(
        value: Double,
        locale: Locale,
    ): String = NumberFormat.getNumberInstance(locale).apply { maximumFractionDigits = 2 }.format(value)

    /** The locale's decimal mark, which Swift reads a quick add's numbers by ([MacroQuickAdd.mark]). */
    fun mark(locale: Locale): String = DecimalFormatSymbols.getInstance(locale).decimalSeparator.toString()

    /**
     * An amount as Swift writes it, "0.5" or "1½", with the locale's own mark for its point: "0,5" in Norwegian. [grouped] puts the
     * thousands apart too, as iOS does in a choice without a unit ([MacroAmountChoice.unit]): "1,200". What's being typed never is, so
     * that a digit doesn't move the ones before it.
     */
    fun marked(
        number: String,
        locale: Locale,
        grouped: Boolean = false,
    ): String {
        val whole = number.takeWhile { it in '0'..'9' }
        val rest = number.drop(whole.length).replace(".", mark(locale))
        val digits = whole.toBigIntegerOrNull() ?: return rest
        val format = NumberFormat.getIntegerInstance(locale).apply { isGroupingUsed = grouped }
        return format.format(digits) + rest
    }
}
