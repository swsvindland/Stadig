package dev.svindland.stadig.lift.today

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.RoundButton
import dev.svindland.stadig.design.Ruler
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.AssessmentView
import dev.svindland.stadig.lift.shared.TodayText
import dev.svindland.stadig.lift.shared.TodayViewModel
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.lift.shared.R as SharedR

/**
 * The assessment behind Today's row: which of its weeks this is, what the week is for, and what it has taught so far. It reads Today for
 * itself through [model]. There's nothing here once the block is another one, so then it goes [onBack] by itself.
 */
@Composable
fun AssessmentPage(
    model: TodayViewModel,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val state by model.state.collectAsStateWithLifecycle()
    val screen = state.screen
    val over = screen != null && screen.assessment == null
    LaunchedEffect(over) { if (over) onBack() }
    // As Plan's column, it has the place it was left at back with its first answer.
    val answered = state.screen != null || state.problem != null
    val scrolls = if (answered) Modifier.verticalScroll(rememberScrollState()) else Modifier
    Box(modifier.fillMaxSize().background(Ink.ground.resolve()), contentAlignment = Alignment.TopCenter) {
        Column(
            Modifier
                .safeDrawingPadding()
                .widthIn(max = MAX_CONTENT_WIDTH)
                .fillMaxSize()
                .testTag("today.assessmentPage")
                .then(scrolls)
                .padding(horizontal = 16.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            RoundButton(
                icon = DesignR.drawable.ic_chevron_left,
                description = stringResource(R.string.session_back),
                tag = "today.assessmentBack",
                onClick = onBack,
            )
            PageHeading(stringResource(R.string.today_title), stringResource(SharedR.string.today_assessment))
            if (state.problem != null) TodayProblem(model::retry)
            screen?.assessment?.let { AssessmentCard(it) }
        }
    }
}

@Composable
internal fun AssessmentCard(assessment: AssessmentView) {
    val strings = strings()
    Column(
        Modifier.fillMaxWidth().inkCard().padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Eyebrow(TodayText.assessmentEyebrow(assessment, strings))
            // One phrase to a screen reader, "2 of 3 weeks".
            Row(
                Modifier.semantics(mergeDescendants = true) {},
                horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                NumeralText(
                    TodayText.assessmentWeek(assessment, strings),
                    base = 48.sp,
                    modifier = Modifier.alignByBaseline(),
                    weight = FontWeight.ExtraBold,
                )
                BasicText(
                    TodayText.assessmentWeeks(assessment, strings),
                    modifier = Modifier.weight(1f).alignByBaseline(),
                    style = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = Ink.text2.resolve()),
                )
            }
        }
        // The week over it says how far along.
        Ruler(
            if (assessment.complete) 1f else assessment.progress.toFloat(),
            LocalAccent.current.resolve(),
            Modifier.semantics { hideFromAccessibility() },
            height = 14.dp,
            divisions = assessment.totalWeeks,
        )
        assessment.note?.let {
            BasicText(
                it,
                modifier = Modifier.testTag("today.assessmentNote"),
                style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text.resolve()),
            )
        }
        Eyebrow(stringResource(SharedR.string.today_assessment_learned), Modifier.padding(top = 4.dp))
        for (line in assessment.learned) Learned(line)
        TodayText.assessmentPlan(assessment, strings)?.let {
            BasicText(
                it,
                modifier = Modifier.testTag("today.assessmentPlan"),
                style =
                    TextStyle(
                        fontSize = 15.sp,
                        lineHeight = 20.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Ink.text.resolve(),
                    ),
            )
        }
    }
}

/** A line with a small dot in front of its first line. */
@Composable
private fun Learned(line: String) {
    val ink = Ink.text2.resolve()
    val lift = with(LocalDensity.current) { DOT_LIFT.roundToPx() }
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Box(
            Modifier
                .alignBy { it.measuredHeight + lift }
                .size(5.dp)
                .clip(CircleShape)
                .background(ink),
        )
        BasicText(
            line,
            modifier = Modifier.weight(1f).alignByBaseline(),
            style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = ink),
        )
    }
}

/** From a line's foot to its dot, which sits in the middle of its small letters. */
private val DOT_LIFT = 2.5.sp
