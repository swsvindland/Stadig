package dev.svindland.stadig.lift.settings

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Footnote
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.RoundButton
import dev.svindland.stadig.design.SheetCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.plan.Caption
import dev.svindland.stadig.lift.plan.OpensMark
import dev.svindland.stadig.lift.plan.PlanColumn
import dev.svindland.stadig.lift.plan.PlanRow
import dev.svindland.stadig.lift.shared.PageState
import dev.svindland.stadig.lift.today.PageHeading
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.lift.shared.R as SharedR

/** Settings, or a page of it, for [state]: Back, and its [title] under [eyebrow], the app or page it's in. [detail] is what it's for. */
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
    problemWords: String = stringResource(SharedR.string.settings_problem),
    content: @Composable ColumnScope.() -> Unit,
) {
    PlanColumn(tag, state, modifier) {
        RoundButton(
            icon = DesignR.drawable.ic_chevron_left,
            description = stringResource(R.string.session_back),
            tag = "settings.back",
            onClick = onBack,
        )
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
) = PlanRow(Modifier.testTag(tag).clickable(role = Role.Button, onClick = onOpen)) {
    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        BasicText(title, style = TextStyle(fontSize = 17.sp, color = Ink.text.resolve()))
        Caption(caption)
    }
    OpensMark()
}
