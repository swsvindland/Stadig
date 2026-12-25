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
 * it, dimmed while the offer is [sent], and [onChoose]'s under it, if there's one. An early look can't be started yet.
 */
@Composable
internal fun OfferCard(
    offer: MacroOffer,
    sent: Boolean,
    onStart: () -> Unit,
    onChoose: (() -> Unit)?,
    modifier: Modifier = Modifier,
) {
    PlanCard(spacing = 12.dp, modifier.testTag("plan.offer")) {
        CardEyebrow(PlanText.offer(offer.kind, strings()), color = LocalAccent.current)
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
        Chips(offer.phases)
        offer.arc?.let { BasicText(it, style = bodyStyle().copy(color = Ink.text2.resolve())) }
        WhyDisclosure(offer.reasons, offer.confidence, testTag = "plan.offer.why")
        if (offer.kind == MacroOffers.EARLY) {
            BasicText(
                stringResource(R.string.plan_offer_early_note),
                style = noteStyle().copy(color = Ink.text2.resolve()),
            )
        } else {
            if (offer.givesWay) Note(R.drawable.ic_sliders, stringResource(R.string.plan_offer_gives_way))
            InkButton(PlanText.start(offer, strings()), enabled = !sent, testTag = "plan.start", onClick = onStart)
            if (onChoose != null) ChooseAnother(onChoose)
        }
    }
}

/** A word to press rather than a second button: what's recommended is the one to look at. */
@Composable
private fun ChooseAnother(onChoose: () -> Unit) =
    Box(
        Modifier
            .fillMaxWidth()
            .heightIn(min = TOUCH_TARGET)
            .testTag("plan.choosePhase")
            .clickable(role = Role.Button, onClick = onChoose),
        contentAlignment = Alignment.Center,
    ) {
        BasicText(
            stringResource(R.string.plan_offer_choose),
            style = bodyStyle().copy(color = Ink.words(LocalAccent.current).resolve(), textAlign = TextAlign.Center),
        )
    }

/** The phases in order, side by side for as far as they go. */
@Composable
private fun Chips(phases: List<MacroPhaseChip>) =
    ScrollsByItself {
        Row(
            Modifier.testTag("plan.offer.phases").horizontalScroll(rememberScrollState()),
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
