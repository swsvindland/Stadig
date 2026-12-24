package dev.svindland.stadig.macro.shared

import java.text.NumberFormat
import java.util.Locale

/** Numbers as every screen writes them. Swift has rounded them; here they get the locale's digits and separators. */
object MacroNumbers {
    /** A whole number as the locale writes it, "2,670": iOS's `Format.whole`. */
    fun whole(
        value: Int,
        locale: Locale,
    ): String = NumberFormat.getIntegerInstance(locale).format(value)
}
