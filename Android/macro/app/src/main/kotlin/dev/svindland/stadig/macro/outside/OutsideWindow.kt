package dev.svindland.stadig.macro.outside

import dev.svindland.stadig.macro.shared.MacroOutside
import dev.svindland.stadig.macro.shared.MacroOutsideWindow

/** What Stadig Macro shows outside its window: the [reminders]. */
internal class OutsideWindow(
    private val reminders: Reminders,
) : MacroOutsideWindow {
    override suspend fun take(outside: MacroOutside) = reminders.take(outside.reminders, outside.fast?.id)

    override suspend fun forget() = reminders.forget()
}
