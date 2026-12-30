package dev.svindland.stadig.macro.plan

import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.Ruler
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.MacroAssessment
import dev.svindland.stadig.macro.shared.PlanText

/** The assessment while it runs: how far along it is, what to do meanwhile, and what it has learned. */
@Composable
internal fun AssessmentCard(
    assessment: MacroAssessment,
    onSetTargets: () -> Unit,
    modifier: Modifier = Modifier,
) {
    PlanCard(spacing = 12.dp, modifier.testTag("plan.assessment")) {
        LineOrStack {
            CardTitle(stringResource(R.string.plan_assessment))
            BasicText(
                PlanText.day(assessment, strings()),
                modifier = Modifier.testTag("plan.assessmentDay"),
                style = bodyStyle().copy(fontFeatureSettings = "tnum", color = Ink.text2.resolve()),
            )
        }
        // "Day 9 of 21" above says how far along.
        Ruler(
            assessment.fraction.toFloat(),
            LocalAccent.current.resolve(),
            Modifier.clearAndSetSemantics {},
            height = 12.dp,
            divisions = 3,
        )
        BasicText(
            stringResource(if (assessment.own) R.string.plan_assessment_own else R.string.plan_assessment_usual),
            style = bodyStyle().copy(color = Ink.text.resolve()),
        )
        Bullets(assessment.learned, spacing = 6.dp)
        // A coach's or a dietitian's numbers instead, while it learns.
        if (!assessment.own) WordButton(stringResource(R.string.targets_set_own), "plan.setOwnTargets", onSetTargets)
    }
}
