package dev.svindland.stadig.macro.progress

import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.Ruler
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.plan.CardTitle
import dev.svindland.stadig.macro.plan.PlanCard
import dev.svindland.stadig.macro.plan.captionStyle
import dev.svindland.stadig.macro.shared.MacroDisciplineCard
import dev.svindland.stadig.macro.shared.ProgressText

private const val SCORE = 30

/** How much of the plan was kept on the days that were logged, over a ruler with a mark where the zone begins, and how many were. */
@Composable
internal fun DisciplineCard(card: MacroDisciplineCard) {
    val strings = strings()
    PlanCard(10.dp, Modifier.testTag("progress.discipline")) {
        Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}) {
            CardTitle(stringResource(R.string.progress_discipline), Modifier.weight(1f).alignByBaseline())
            NumeralText(
                ProgressText.discipline(card, strings, numberLocale()),
                SCORE.sp,
                Modifier.alignByBaseline(),
                color = (if (card.percent == null) Ink.text3 else Ink.text).resolve(),
            )
        }
        // The number over it says how much, and the line under it what that means.
        Ruler(
            card.share.toFloat(),
            (if (card.below) Ink.ok else Ink.good).resolve(),
            Modifier.clearAndSetSemantics {},
            marker = card.mark.toFloat(),
        )
        BasicText(ProgressText.band(card, strings), style = captionStyle().copy(color = Ink.text2.resolve()))
        ProgressText.logged(card, strings)?.let {
            BasicText(it, style = captionStyle().copy(color = Ink.text3.resolve()))
        }
    }
}
