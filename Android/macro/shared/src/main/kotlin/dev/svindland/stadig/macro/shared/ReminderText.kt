package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale

/** What a reminder says, word for word as the iPhone's does. */
object ReminderText {
    /** "Fish oil (2 softgels), Magnesium (1 capsule)": the phone's decimal mark goes into the amounts alone. */
    fun doses(
        doses: List<MacroReminderDose>,
        strings: Strings,
        locale: Locale,
    ): String =
        doses
            .map {
                val serving =
                    strings.get(
                        R.string.number_with_unit,
                        MacroNumbers.amount(it.serving.count, locale),
                        it.serving.unit,
                    )
                strings.get(R.string.reminder_dose, it.name, serving)
            }.reduceOrNull { some, next -> strings.get(R.string.list_joined, some, next) }
            .orEmpty()
}
