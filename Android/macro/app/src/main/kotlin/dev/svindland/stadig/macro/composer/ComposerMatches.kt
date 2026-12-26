package dev.svindland.stadig.macro.composer

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.layout.IntrinsicMeasurable
import androidx.compose.ui.layout.IntrinsicMeasureScope
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasurePolicy
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkColor
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.STACKED_FONT_SCALE
import dev.svindland.stadig.design.nameAndHint
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.ComposerText
import dev.svindland.stadig.macro.shared.MacroComposerScreen
import dev.svindland.stadig.macro.shared.MacroMatch

internal val MATCH_CARD = RoundedCornerShape(18.dp)
private val TILE = RoundedCornerShape(12.dp)

/**
 * What the food being typed could be, coming up over the field: the best nearest it, on a card with the key that logs it. The others
 * scroll where they don't all fit. A tap logs one with the foods typed before it, or opens the logger with words that nothing was found
 * for.
 */
@Composable
internal fun ComposerMatches(
    screen: MacroComposerScreen,
    tag: String,
    onLog: (MacroMatch) -> Unit,
    modifier: Modifier = Modifier,
) {
    if (screen.matches.isEmpty()) return
    Layout(
        content = {
            for ((index, match) in screen.matches.withIndex().reversed()) {
                // Nothing tells one from the last answer's but its place: a finger on it stays on it when the next says the same.
                Match(
                    match,
                    screen.hasCatalog,
                    foods = screen.foods.takeIf { index == 0 },
                    onClick = { onLog(match) },
                    Modifier.testTag("$tag.match.$index"),
                )
            }
        },
        modifier =
            modifier
                .atTheFoot()
                // From the foot up: what's out of sight at first is the last of them.
                .verticalScroll(rememberScrollState(), reverseScrolling = true)
                .padding(top = 10.dp),
        measurePolicy = MatchesLayout,
    )
}

/** One over the other. As little as they can do with is the one at the foot, the best: the others are scrolled to. */
private object MatchesLayout : MeasurePolicy {
    override fun MeasureScope.measure(
        measurables: List<Measurable>,
        constraints: Constraints,
    ): MeasureResult {
        val gap = 4.dp.roundToPx()
        val rows = measurables.map { it.measure(constraints.copy(minHeight = 0)) }
        return layout(constraints.maxWidth, rows.sumOf { it.height } + gap * (rows.size - 1)) {
            var y = 0
            for (row in rows) {
                row.place(0, y)
                y += row.height + gap
            }
        }
    }

    override fun IntrinsicMeasureScope.minIntrinsicHeight(
        measurables: List<IntrinsicMeasurable>,
        width: Int,
    ): Int = measurables.last().minIntrinsicHeight(width)
}

/** One of them. [foods] is how many Return logs, on the best one, and null on the others. */
@Composable
private fun Match(
    match: MacroMatch,
    hasCatalog: Boolean,
    foods: Int?,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val best = foods != null
    val strings = strings()
    val numbers = numberLocale()
    val name = ComposerText.spokenMatch(match, hasCatalog, strings, numbers)
    val hint = foods?.let { ComposerText.spokenKey(match, it, strings) }
    val spoken = if (hint == null) name else nameAndHint(name, hint)
    val card =
        if (best) {
            Modifier
                .background(Ink.surface.resolve(), MATCH_CARD)
                .border(1.5.dp, LocalAccent.current.resolve(), MATCH_CARD)
        } else {
            Modifier
        }
    MatchRow(
        title = ComposerText.title(match, strings, numbers),
        rest = match.rest,
        detail = ComposerText.detail(match, hasCatalog, strings, numbers),
        marker = match.marker,
        key = foods?.let { ComposerText.key(match, it, strings) },
        best,
        modifier
            .fillMaxWidth()
            .clip(MATCH_CARD)
            .then(card)
            .clickable(role = Role.Button, onClick = onClick)
            .spokenAs(spoken),
    )
}

/**
 * What a food that could be meant is: its [marker], its [title] with the [rest] of its name, and what would be logged ([detail]). The
 * [best] one is on a card, and says which [key] logs it. A [tight] one is no higher than a fingertip. One that [isMeal], of several foods,
 * has a fork and a knife for a marker.
 */
@Composable
internal fun MatchRow(
    title: String,
    rest: String?,
    detail: String,
    marker: String?,
    key: String?,
    best: Boolean,
    modifier: Modifier = Modifier,
    tight: Boolean = false,
    isMeal: Boolean = false,
) {
    val stacked = LocalDensity.current.fontScale >= STACKED_FONT_SCALE
    Row(
        modifier
            .heightIn(min = if (tight) 48.dp else 56.dp)
            .padding(horizontal = 10.dp, vertical = if (tight) 4.dp else 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        // On the ground a tile is the card's colour, and on the card the one set in it.
        if (isMeal) MealMarker() else Marker(marker, if (best) Ink.raised else Ink.surface)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            BasicText(
                buildAnnotatedString {
                    append(title)
                    rest?.let {
                        append("  ")
                        withStyle(
                            SpanStyle(fontSize = 12.sp, fontWeight = FontWeight.Normal, color = Ink.text2.resolve()),
                        ) { append(it) }
                    }
                },
                style =
                    TextStyle(
                        fontSize = 15.sp,
                        lineHeight = 20.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Ink.text.resolve(),
                    ),
            )
            BasicText(
                detail,
                style =
                    TextStyle(
                        fontSize = 12.sp,
                        lineHeight = 16.sp,
                        fontFeatureSettings = "tnum",
                        color = Ink.text3.resolve(),
                    ),
            )
            if (key != null && stacked) Key(key)
        }
        if (key != null && !stacked) Key(key)
    }
}

/** A food's emoji on its tile, or "≈" for what isn't one. */
@Composable
internal fun Marker(
    marker: String?,
    ground: InkColor,
) {
    // Its size is the tile's, whatever the text's is: it's a picture.
    val size = with(LocalDensity.current) { 22.dp.toSp() }
    Box(Modifier.size(40.dp).background(ground.resolve(), TILE), Alignment.Center) {
        BasicText(
            marker ?: "≈",
            style = TextStyle(fontSize = size, fontWeight = FontWeight.SemiBold, color = Ink.text2.resolve()),
        )
    }
}

/** iOS's `MealTile`: a list of foods and of these stays in line. */
@Composable
private fun MealMarker() =
    Box(Modifier.size(40.dp).background(Ink.raised.resolve(), TILE), Alignment.Center) {
        Image(
            painterResource(R.drawable.ic_tab_today),
            contentDescription = null,
            colorFilter = ColorFilter.tint(Ink.words(LocalAccent.current).resolve()),
            modifier = Modifier.size(20.dp),
        )
    }

/** The key that logs it: "return". */
@Composable
private fun Key(words: String) {
    val shape = RoundedCornerShape(7.dp)
    Box(
        Modifier
            .heightIn(min = 24.dp)
            .background(Ink.raised.resolve(), shape)
            .border(1.dp, Ink.hairline.resolve(), shape)
            .padding(horizontal = 8.dp, vertical = 2.dp),
        contentAlignment = Alignment.Center,
    ) {
        BasicText(
            words,
            style =
                TextStyle(
                    fontSize = 11.sp,
                    lineHeight = 14.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Ink.text2.resolve(),
                ),
        )
    }
}
