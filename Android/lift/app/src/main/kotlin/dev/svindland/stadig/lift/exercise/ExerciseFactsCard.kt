package dev.svindland.stadig.lift.exercise

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.session.largeText
import dev.svindland.stadig.lift.shared.ExerciseFact
import dev.svindland.stadig.lift.shared.ExerciseFactsView
import dev.svindland.stadig.lift.shared.ExerciseText
import dev.svindland.stadig.lift.shared.R as SharedR

/** What the library knows of it: the joints it loads, by how hard, and a line for each thing else. */
@Composable
internal fun ExerciseFactsCard(
    facts: ExerciseFactsView,
    modifier: Modifier = Modifier,
) {
    val strings = strings()
    val lines = ExerciseText.facts(facts, strings)
    if (facts.joints.isEmpty() && lines.isEmpty()) return
    Column(
        modifier
            .fillMaxWidth()
            .inkCard()
            .padding(16.dp)
            .testTag("library.facts"),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        if (facts.joints.isNotEmpty()) {
            Column(
                Modifier.semantics(mergeDescendants = true) {},
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                BasicText(
                    stringResource(SharedR.string.exercise_joints),
                    style = TextStyle(fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Ink.text2.resolve()),
                )
                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    for (joint in facts.joints) {
                        val colour =
                            when (joint.stress) {
                                "high" -> Ink.bad
                                "moderate" -> Ink.ok
                                else -> Ink.text2
                            }.resolve()
                        Capsule(ExerciseText.joint(joint, strings), colour, colour.copy(alpha = PILL_WASH), 24.dp, 9.dp)
                    }
                }
            }
        }
        if (lines.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(6.dp)) { lines.forEach { Fact(it) } }
    }
}

private const val PILL_WASH = 0.14f

/** What it is and what the library says of it: side by side, or one over the other where the text is large. */
@Composable
internal fun Fact(
    fact: ExerciseFact,
    tag: String = "library.fact",
) {
    val title: @Composable (Modifier) -> Unit = {
        BasicText(
            fact.title,
            modifier = it,
            style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text2.resolve()),
        )
    }
    val value: @Composable (Modifier) -> Unit = {
        BasicText(
            fact.value,
            modifier = it,
            style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text.resolve()),
        )
    }
    val row = Modifier.fillMaxWidth().testTag(tag).semantics(mergeDescendants = true) {}
    if (largeText()) {
        Column(row) {
            title(Modifier)
            value(Modifier)
        }
    } else {
        Row(row, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            title(Modifier.weight(TITLE_SHARE))
            value(Modifier.weight(1 - TITLE_SHARE))
        }
    }
}

/** "Whole-body cost" on one line on a phone, and the longest value, a lift's reps, on two. */
private const val TITLE_SHARE = 0.42f

/** A word or two in a capsule at least [height] tall. */
@Composable
internal fun Capsule(
    text: String,
    ink: Color,
    fill: Color,
    height: Dp,
    padding: Dp,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier
            .heightIn(min = height)
            .clip(CircleShape)
            .background(fill)
            .padding(horizontal = padding, vertical = 3.dp),
        contentAlignment = Alignment.Center,
    ) {
        BasicText(text, style = TextStyle(fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = ink))
    }
}
