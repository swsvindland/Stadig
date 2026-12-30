package dev.svindland.stadig.design

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier

/** One of [InkTabBar]'s tabs. */
typealias InkTab = InkDestination

/** Stadig Macro's tabs, at the foot in every window, until its main screen has [InkNavigation] as Stadig Lift's does. */
@Composable
fun InkTabBar(
    tabs: List<InkTab>,
    selected: Int,
    onSelect: (Int) -> Unit,
    atRoot: Boolean,
    modifier: Modifier = Modifier,
    row: @Composable () -> Unit,
    pages: @Composable () -> Unit,
) = InkTabs(
    Look.Bar,
    isThere = atRoot,
    modifier = modifier,
    bar = { Bar(tabs, selected, onSelect, wordless = false) },
    side = {},
    row = row,
    content = pages,
)
