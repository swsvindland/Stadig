package dev.svindland.stadig.lift.plan

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.dayPatterns
import dev.svindland.stadig.lift.shared.PageState
import dev.svindland.stadig.lift.shared.PlanText
import dev.svindland.stadig.lift.shared.PlanViewModel
import dev.svindland.stadig.lift.today.PageHeading
import dev.svindland.stadig.lift.shared.R as SharedR

/** Plan, for [model]: the block running now, by when it ends. [onRetry] is Try again's, for a page that couldn't be read. */
@Composable
internal fun PlanPage(
    model: PlanViewModel,
    modifier: Modifier = Modifier,
    onRetry: () -> Unit = model::retry,
) {
    val state by model.state.collectAsStateWithLifecycle()
    PlanColumn("plan.screen", modifier) {
        if (state != PageState(null, null)) {
            PageHeading(
                eyebrow = state.screen?.block?.let { PlanText.eyebrow(it, strings(), dayPatterns(), textLocale()) },
                title = stringResource(SharedR.string.plan_title),
                eyebrowTag = "plan.eyebrow",
            )
        }
        if (state.problem != null) PlanProblem(onRetry)
    }
}
