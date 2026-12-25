package dev.svindland.stadig.macro.plan

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkColor
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.composer.ScrollsByItself
import dev.svindland.stadig.macro.shared.MacroEnergies
import dev.svindland.stadig.macro.shared.MacroOffer
import dev.svindland.stadig.macro.shared.MacroOffers
import dev.svindland.stadig.macro.shared.MacroPhaseChip
import dev.svindland.stadig.macro.shared.PlanText
import dev.svindland.stadig.design.R as DesignR

/**
 * One plan put before the person: what it is, its phases in order, its long view, why, and how sure it is. Then the button that starts
 * it, dimmed while the offer is [sent], and [onChoose]'s under it. An early look can't be started yet.
 */
@Composable
internal fun OfferCard(
    offer: MacroOffer,
    sent: Boolean,
    onStart: () -> Unit,
    onChoose: () -> Unit,
    modifier: Modifier = Modifier,
) {
    PlanCard(spacing = 12.dp, modifier.testTag("plan.offer")) {
        CardEyebrow(PlanText.offer(offer.kind, strings()), color = LocalAccent.current)
        OfferWords(offer, name = "plan.offer")
        if (offer.kind == MacroOffers.EARLY) {
            BasicText(
                stringResource(R.string.plan_offer_early_note),
                style = noteStyle().copy(color = Ink.text2.resolve()),
            )
        } else {
            if (offer.givesWay) GivesWay()
            InkButton(PlanText.start(offer, strings()), enabled = !sent, testTag = "plan.start", onClick = onStart)
            ChooseAnother("plan.choosePhase", onClick = onChoose)
        }
    }
}

/**
 * What a plan is, with the goals it's for when it says them, its phases, its long view and why. [name] is what the test tags
 * begin with.
 */
@Composable
internal fun OfferWords(
    offer: MacroOffer,
    name: String,
) {
    BasicText(
        offer.headline,
        style =
            TextStyle(
                fontSize = 20.sp,
                lineHeight = 26.sp,
                fontWeight = FontWeight.SemiBold,
                color = Ink.text.resolve(),
            ),
    )
    val quiet = bodyStyle().copy(color = Ink.text2.resolve())
    offer.goals?.let { BasicText(it, Modifier.testTag("$name.goals"), style = quiet) }
    PhaseChips(offer.phases, "$name.phases")
    offer.arc?.let { BasicText(it, style = quiet) }
    WhyDisclosure(offer.reasons, offer.confidence, testTag = "$name.why")
}

/** The person's own targets are on, and starting a plan ends that. */
@Composable
internal fun GivesWay() = Note(R.drawable.ic_sliders, stringResource(R.string.plan_offer_gives_way))

/** "Choose a different phase", a word to press rather than a second button: what's recommended is the one to look at. */
@Composable
internal fun ChooseAnother(
    testTag: String,
    enabled: Boolean = true,
    weight: FontWeight = FontWeight.Normal,
    onClick: () -> Unit,
) = Box(
    Modifier
        .fillMaxWidth()
        .heightIn(min = TOUCH_TARGET)
        .alpha(if (enabled) 1f else 0.4f)
        .testTag(testTag)
        .clickable(enabled = enabled, role = Role.Button, onClick = onClick),
    contentAlignment = Alignment.Center,
) {
    BasicText(
        stringResource(R.string.plan_offer_choose),
        style =
            bodyStyle().copy(
                fontWeight = weight,
                color = Ink.words(LocalAccent.current).resolve(),
                textAlign = TextAlign.Center,
            ),
    )
}

/** The phases in order, side by side for as far as they go. */
@Composable
internal fun PhaseChips(
    phases: List<MacroPhaseChip>,
    testTag: String,
) = ScrollsByItself {
    Row(
        Modifier.testTag(testTag).horizontalScroll(rememberScrollState()),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        phases.forEachIndexed { index, phase ->
            if (index > 0) {
                Icon(
                    painterResource(DesignR.drawable.ic_chevron_right),
                    contentDescription = null,
                    modifier = Modifier.size(with(LocalDensity.current) { 10.sp.toDp() }),
                    tint = Ink.text3.resolve(),
                )
            }
            Chip(phase)
        }
    }
}

@Composable
private fun Chip(phase: MacroPhaseChip) =
    Column(
        Modifier
            .background(color(phase.energy).resolve().copy(alpha = 0.15f), RoundedCornerShape(10.dp))
            .semantics(mergeDescendants = true) {}
            .padding(horizontal = 10.dp, vertical = 6.dp),
        verticalArrangement = Arrangement.spacedBy(1.dp),
    ) {
        BasicText(
            phase.label,
            style = captionStyle().copy(fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
        )
        BasicText(
            PlanText.chip(phase, strings(), numberLocale()),
            style = TextStyle(fontSize = 11.sp, lineHeight = 14.sp, color = Ink.text2.resolve()),
        )
    }

private fun color(energy: String): InkColor =
    when (energy) {
        MacroEnergies.DEFICIT -> Ink.ok
        MacroEnergies.SURPLUS -> Ink.carbs
        else -> Ink.good
    }
