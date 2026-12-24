package dev.svindland.stadig.macro.plan

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.collapse
import androidx.compose.ui.semantics.expand
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.design.R as DesignR

/** The least a finger is given. */
private val TOUCH_TARGET = 48.dp

/**
 * "Why?" as a word to press, for a card that has something else over it, or [before] it on the line. A finger is given more than the word,
 * and the space between the two is part of that. What it opens is the card's, which holds [open].
 */
@Composable
internal fun WhyButton(
    open: Boolean,
    testTag: String,
    onToggle: () -> Unit,
    modifier: Modifier = Modifier,
    before: Dp = 0.dp,
) = Box(
    modifier
        .disclosure(open, testTag, onToggle)
        .sizeIn(minWidth = TOUCH_TARGET, minHeight = TOUCH_TARGET)
        .padding(start = before),
    contentAlignment = if (before > 0.dp) Alignment.CenterEnd else Alignment.CenterStart,
) { Why() }

/** "Why?" across a card, over the [reasons] it opens in place and how sure they are. */
@Composable
internal fun WhyDisclosure(
    reasons: List<String>,
    confidence: String?,
    testTag: String,
    modifier: Modifier = Modifier,
) {
    var open by rememberSaveable { mutableStateOf(false) }
    Column(modifier) {
        Row(
            Modifier
                .disclosure(open, testTag) { open = !open }
                .fillMaxWidth()
                .heightIn(min = TOUCH_TARGET),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Why()
            Icon(
                painterResource(DesignR.drawable.ic_chevron_down),
                contentDescription = null,
                modifier = Modifier.size(with(LocalDensity.current) { 14.sp.toDp() }).rotate(if (open) 180f else 0f),
                tint = Ink.words(LocalAccent.current).resolve(),
            )
        }
        if (open) Reasons(reasons, confidence)
    }
}

/** A press that opens or closes something in place. A screen reader says which it is by the one there is to do. */
private fun Modifier.disclosure(
    open: Boolean,
    testTag: String,
    onToggle: () -> Unit,
): Modifier =
    ignoringSecondTap(step = open, fromTheFirst = false)
        .testTag(testTag)
        .semantics {
            val toggle = {
                onToggle()
                true
            }
            if (open) collapse(action = toggle) else expand(action = toggle)
        }.clickable(role = Role.Button, onClick = onToggle)

@Composable
private fun Why() =
    BasicText(
        stringResource(R.string.plan_why),
        style = bodyStyle().copy(fontWeight = FontWeight.SemiBold, color = Ink.words(LocalAccent.current).resolve()),
    )

/** Why a plan is what it is, and how sure that is. */
@Composable
internal fun Reasons(
    reasons: List<String>,
    confidence: String?,
    modifier: Modifier = Modifier,
) = Column(modifier, verticalArrangement = Arrangement.spacedBy(8.dp)) {
    Bullets(reasons)
    if (confidence != null) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Icon(
                painterResource(R.drawable.ic_info),
                contentDescription = null,
                modifier = Modifier.size(with(LocalDensity.current) { 18.sp.toDp() }),
                tint = Ink.text2.resolve(),
            )
            BasicText(
                confidence,
                style = bodyStyle().copy(fontSize = 13.sp, lineHeight = 18.sp, color = Ink.text2.resolve()),
            )
        }
    }
}
