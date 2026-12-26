package dev.svindland.stadig.macro.plan

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.DropdownMenu
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.CoversThePage
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.Mark
import dev.svindland.stadig.design.MenuItem
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.composer.ScrollsByItself
import dev.svindland.stadig.macro.dayPatterns
import dev.svindland.stadig.macro.shared.LifeText
import dev.svindland.stadig.macro.shared.MacroLifeChoices
import dev.svindland.stadig.macro.shared.MacroLifeKinds
import dev.svindland.stadig.macro.shared.MacroLifeRow
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.macro.shared.R as SharedR

/** What can be started here, in iOS's order. An injury is Stadig Lift's to start. */
private val CHOICES =
    listOf(
        MacroLifeChoices.VACATION to SharedR.string.life_mode_vacation,
        MacroLifeChoices.ILL to SharedR.string.life_mode_ill,
        MacroLifeChoices.CRUNCH to SharedR.string.life_mode_crunch,
    )

/**
 * The time away, the illnesses and the crunches that run or are ahead, each opening its sheet, and what starts one. On iOS it's a section
 * of Settings, which Android has yet to get.
 */
@Composable
internal fun LifeCard(
    periods: List<MacroLifeRow>,
    onOpen: (id: String) -> Unit,
    onStart: (choice: String) -> Unit,
    modifier: Modifier = Modifier,
) = PlanCard(spacing = 4.dp, modifier.testTag("plan.life")) {
    CardEyebrow(stringResource(R.string.life_title))
    for (period in periods) {
        key(period.id) { Period(period, onOpen = { onOpen(period.id) }) }
    }
    Start(onStart)
    BasicText(stringResource(R.string.life_note), style = captionStyle().copy(color = Ink.text3.resolve()))
}

@Composable
private fun Period(
    period: MacroLifeRow,
    onOpen: () -> Unit,
) = Row(
    Modifier
        .fillMaxWidth()
        .testTag("settings.lifeMode")
        .clickable(role = Role.Button, onClick = onOpen)
        .heightIn(min = TOUCH_TARGET),
    verticalAlignment = Alignment.CenterVertically,
    horizontalArrangement = Arrangement.spacedBy(12.dp),
) {
    Mark(markOf(period.kind), Ink.text2.resolve(), 20.sp)
    // Its days are at the far end, or under its name where the two don't fit on a line.
    LineOrStack(Modifier.weight(1f)) {
        BasicText(
            period.label,
            style = bodyStyle().copy(fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
        )
        BasicText(
            LifeText.until(period, strings(), dayPatterns(), textLocale()),
            style = bodyStyle().copy(color = Ink.text2.resolve()),
        )
    }
    Mark(DesignR.drawable.ic_chevron_right, Ink.text3.resolve(), 14.sp)
}

/** The whole row opens the menu, not only its words. */
@Composable
private fun Start(onStart: (choice: String) -> Unit) {
    var open by remember { mutableStateOf(false) }
    val accent = Ink.words(LocalAccent.current).resolve()
    Box {
        Row(
            Modifier
                .fillMaxWidth()
                .testTag("settings.startLifeMode")
                .clickable(role = Role.DropdownList) { open = true }
                .heightIn(min = TOUCH_TARGET),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Mark(DesignR.drawable.ic_plus, accent, 20.sp)
            BasicText(
                stringResource(R.string.life_start),
                style = bodyStyle().copy(fontWeight = FontWeight.SemiBold, color = accent),
            )
        }
        if (open) CoversThePage()
        ScrollsByItself {
            DropdownMenu(
                expanded = open,
                onDismissRequest = { open = false },
                containerColor = Ink.surface.resolve(),
            ) {
                for ((choice, words) in CHOICES) {
                    MenuItem(words, "settings.lifeMode.$choice", mark = markOf(choice)) {
                        // Its items stay live while it closes, so only the first press counts.
                        if (open) onStart(choice)
                        open = false
                    }
                }
            }
        }
    }
}

private fun markOf(kind: String): Int =
    when (kind) {
        MacroLifeKinds.VACATION -> DesignR.drawable.ic_airplane
        MacroLifeKinds.CRUNCH -> DesignR.drawable.ic_briefcase
        MacroLifeKinds.INJURY -> DesignR.drawable.ic_bandage
        else -> DesignR.drawable.ic_thermometer
    }
