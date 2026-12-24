package dev.svindland.stadig.macro.plan

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.macro.MAX_CONTENT_WIDTH
import dev.svindland.stadig.macro.PageHeading
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.composer.LocalFootRoom
import dev.svindland.stadig.macro.dayPatterns
import dev.svindland.stadig.macro.shared.MacroPlanPlace
import dev.svindland.stadig.macro.shared.MacroPlanScreen
import dev.svindland.stadig.macro.shared.MacroPlanState
import dev.svindland.stadig.macro.shared.MacroPlanViewModel
import dev.svindland.stadig.macro.shared.PlanText

/** The Plan tab: the assessment while it runs, then a plan to start, then the plan in force. */
@Composable
fun PlanPage(
    model: MacroPlanViewModel,
    modifier: Modifier = Modifier,
) {
    val state by model.state.collectAsStateWithLifecycle()
    PlanContent(state, onRetry = model::retry, modifier = modifier)
}

/** [PlanPage]'s content for a [state]: nothing to look up, so a test or a preview can host it directly. */
@Composable
fun PlanContent(
    state: MacroPlanState,
    onRetry: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier
            .fillMaxSize()
            .background(Ink.ground.resolve()),
        contentAlignment = Alignment.TopCenter,
    ) {
        Column(
            Modifier
                .safeDrawingPadding()
                .widthIn(max = MAX_CONTENT_WIDTH)
                .fillMaxSize()
                .testTag("plan.screen")
                .verticalScroll(rememberScrollState())
                .padding(LocalFootRoom.current)
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            // What has no card of its own stands a little further in than the cards do.
            val inset = Modifier.padding(horizontal = 4.dp)
            val screen = state.screen
            if (screen != null || state.problem != null) Header(screen?.place, inset)
            if (state.problem != null) {
                BasicText(
                    stringResource(R.string.plan_problem),
                    modifier = inset.semantics { liveRegion = LiveRegionMode.Polite },
                    style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
                )
                InkButton(
                    stringResource(R.string.try_again),
                    enabled = true,
                    testTag = "plan.retry",
                    onClick = onRetry,
                )
            }
            if (screen != null) Cards(screen)
        }
    }
}

/** Where the plan is, its phase's dates or how far the assessment is, then "Plan". */
@Composable
private fun Header(
    place: MacroPlanPlace?,
    modifier: Modifier = Modifier,
) {
    val line = PlanText.eyebrow(place, strings(), dayPatterns(), textLocale())
    PageHeading(line, eyebrowTag = "plan.place", stringResource(R.string.plan_title), modifier)
}

/** The cards in iOS's order, which has maintenance last once there's a plan, and before what's recommended until then. */
@Composable
private fun Cards(screen: MacroPlanScreen) {
    if (screen.canReplan) {
        screen.next?.let { OfferCard(it) }
        screen.phase?.let { PhaseCard(it) }
        screen.targets?.let { TargetsCard(it) }
        screen.year?.let { YearCard(it) }
        screen.maintenance?.let { MaintenanceCard(it) }
    } else {
        // The person's own through the assessment, which runs under them all the same.
        screen.targets?.let { TargetsCard(it) }
        screen.assessment?.let { AssessmentCard(it) }
        screen.maintenance?.let { MaintenanceCard(it) }
        screen.recommendation?.let { OfferCard(it) }
    }
}
