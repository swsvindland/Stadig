package dev.svindland.stadig.macro

import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkColor
import dev.svindland.stadig.macro.shared.MacroVerdicts

/** The colour of how the weight's trend sits against the plan, one of [MacroVerdicts], wherever it's said. */
internal fun paceColor(verdict: String): InkColor =
    when (verdict) {
        MacroVerdicts.ON_PACE -> Ink.good
        MacroVerdicts.OFF_COURSE -> Ink.bad
        else -> Ink.ok
    }
