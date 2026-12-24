package dev.svindland.stadig.macro.shared

import java.text.NumberFormat
import java.util.Locale

/**
 * Numbers as every screen writes them. Swift has rounded them; here they get the digits and separators of the text's locale
 * (`textLocale()`): English, as it's written where the phone is. In the phone's own, one sentence could mix two scripts.
 */
object MacroNumbers {
    /** A whole number as the locale writes it, "2,670": iOS's `Format.whole`. */
    fun whole(
        value: Int,
        locale: Locale,
    ): String = NumberFormat.getIntegerInstance(locale).format(value)
}
