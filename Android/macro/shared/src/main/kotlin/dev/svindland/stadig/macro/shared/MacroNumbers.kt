package dev.svindland.stadig.macro.shared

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
}
