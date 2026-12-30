package dev.svindland.stadig.lift.settings

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.ActionRow
import dev.svindland.stadig.design.BackBar
import dev.svindland.stadig.design.CardRow
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Footnote
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.OpensMark
import dev.svindland.stadig.design.STACKED_FONT_SCALE
import dev.svindland.stadig.design.SheetCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.plan.Caption
import dev.svindland.stadig.lift.plan.PlanColumn
import dev.svindland.stadig.lift.shared.PageState
import dev.svindland.stadig.lift.today.PageHeading
import dev.svindland.stadig.lift.shared.R as SharedR

/**
 * Settings, or a page of it, for [state]: Back over it, and its [title] under [eyebrow], the app or page it's in. [detail] is what it's for.
 * [step] is [PlanColumn]'s.
 */
@Composable
internal fun SettingsColumn(
    tag: String,
    eyebrow: String,
    title: String,
    state: PageState<*>,
    onBack: () -> Unit,
    onRetry: () -> Unit,
    modifier: Modifier = Modifier,
    detail: String? = null,
    step: Any? = null,
    problemWords: String = stringResource(SharedR.string.settings_problem),
    content: @Composable ColumnScope.() -> Unit,
) {
    PlanColumn(tag, state, bar = { BackBar("settings.back", onBack) }, modifier, step) {
        PageHeading(eyebrow, title)
        if (detail != null) {
            BasicText(
                detail,
                Modifier.padding(horizontal = 4.dp),
                style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.text2.resolve()),
            )
        }
        if (state.problem != null) {
            BasicText(
                problemWords,
                modifier = Modifier.testTag("settings.problem").semantics { liveRegion = LiveRegionMode.Polite },
                style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
            )
            InkButton(
                stringResource(SharedR.string.try_again),
                enabled = true,
                testTag = "settings.retry",
                onClick = onRetry,
            )
        }
        content()
    }
}

/** A section: its rows on a card, under their eyebrow and over what's to be said of them. */
@Composable
internal fun SettingsSection(
    title: String?,
    vararg notes: String,
    rows: @Composable ColumnScope.() -> Unit,
) = Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
    if (title != null) Eyebrow(title, Modifier.padding(start = 4.dp, top = 8.dp).semantics { heading() })
    SheetCard(ofRows = true, content = rows)
    for (note in notes) Footnote(note)
}

/** A row that opens a page: what it is, and what's set there now under it. */
@Composable
internal fun PageRow(
    title: String,
    caption: String,
    tag: String,
    onOpen: () -> Unit,
) = ActionRow(tag, onOpen) {
    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        BasicText(title, style = TextStyle(fontSize = 17.sp, color = Ink.text.resolve()))
        Caption(caption)
    }
    OpensMark()
}

/** A row with nothing to tap: the [label], and what's so of it at its end, or under it at large text. Said again when that changes. */
@Composable
internal fun FactRow(
    label: String,
    value: String,
    tag: String,
) {
    val stacks = LocalDensity.current.fontScale >= STACKED_FONT_SCALE
    CardRow(
        Modifier.testTag(tag).semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
        minHeight = 56.dp,
    ) {
        val name = @Composable { BasicText(label, style = TextStyle(fontSize = 17.sp, color = Ink.text.resolve())) }
        val style = TextStyle(fontSize = 17.sp, color = Ink.text2.resolve())
        if (stacks) {
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                name()
                BasicText(value, style = style)
            }
        } else {
            name()
            BasicText(value, Modifier.weight(1f), style = style.copy(textAlign = TextAlign.End))
        }
    }
}

/** What's the matter, on a card of rows, over the row that leads to where it's put right. */
@Composable
internal fun MatterRow(
    title: String,
    detail: String,
    tag: String,
) = CardRow(Modifier.testTag(tag).semantics(mergeDescendants = true) {}) {
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        BasicText(title, style = TextStyle(fontSize = 17.sp, color = Ink.text.resolve()))
        Caption(detail)
    }
}

/** A row that does one thing, by its [words]: opens a page outside the app, say. */
@Composable
internal fun WayRow(
    words: String,
    tag: String,
    onOpen: () -> Unit,
) = ActionRow(tag, onOpen) {
    BasicText(words, Modifier.weight(1f), style = TextStyle(fontSize = 17.sp, color = Ink.text.resolve()))
}

/** What a tap couldn't do, under the card it was on. */
@Composable
internal fun Shut(
    words: String,
    tag: String,
) = BasicText(
    words,
    Modifier.padding(horizontal = 4.dp).testTag(tag).semantics { liveRegion = LiveRegionMode.Polite },
    style = TextStyle(fontSize = 13.sp, lineHeight = 17.sp, color = Ink.bad.resolve()),
)

/** Chips two by two, both of a row as tall as the taller, or one under the other at large text. [chip] is drawn at the place it's given. */
@Composable
internal fun <Item> ChipGrid(
    items: List<Item>,
    chip: @Composable (item: Item, place: Modifier) -> Unit,
) {
    val across = if (LocalDensity.current.fontScale >= STACKED_FONT_SCALE) 1 else 2
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        for (row in items.chunked(across)) {
            Row(Modifier.height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                for (item in row) chip(item, Modifier.weight(1f).fillMaxHeight())
                if (row.size < across) Spacer(Modifier.weight(1f))
            }
        }
    }
}
