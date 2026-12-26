package dev.svindland.stadig.design

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp

/** A page's column gets no wider than this, on a tablet or a phone on its side. */
val PAGE_WIDTH = 560.dp

/**
 * What every page is in: its column on the ground, no wider than [PAGE_WIDTH], clear of the system's bars. What's in [bar] stays in its place
 * over [content], which scrolls by itself: a page over another has its way back there ([BackBar]), and a tab's own page says it has none.
 */
@Composable
fun PageFrame(
    tag: String,
    bar: (@Composable () -> Unit)?,
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit,
) {
    Box(modifier.fillMaxSize().background(Ink.ground.resolve()), contentAlignment = Alignment.TopCenter) {
        Column(
            Modifier
                .safeDrawingPadding()
                .widthIn(max = PAGE_WIDTH)
                .fillMaxSize()
                .testTag(tag),
        ) {
            bar?.invoke()
            content()
        }
    }
}

/**
 * Back, for a [PageFrame]'s bar: it's in reach however far down the page they've read, as in iOS's navigation bar. A page that [closes] was
 * opened over something else than a page, and has a cross. What else there is to do with the page is [trailing], at the bar's other end.
 */
@Composable
fun BackBar(
    tag: String,
    onBack: () -> Unit,
    closes: Boolean = false,
    trailing: @Composable () -> Unit = {},
) = Row(
    Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp),
    verticalAlignment = Alignment.CenterVertically,
    horizontalArrangement = Arrangement.SpaceBetween,
) {
    RoundButton(
        icon = if (closes) R.drawable.ic_close else R.drawable.ic_chevron_left,
        description = stringResource(if (closes) R.string.page_close else R.string.page_back),
        tag = tag,
        onClick = onBack,
    )
    trailing()
}
