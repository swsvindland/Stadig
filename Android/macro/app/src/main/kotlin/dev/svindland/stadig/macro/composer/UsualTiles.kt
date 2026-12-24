package dev.svindland.stadig.macro.composer

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.STACKED_FONT_SCALE
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.ComposerText
import dev.svindland.stadig.macro.shared.MacroComposerState
import dev.svindland.stadig.macro.shared.MacroTile

/** How many there are, as on iOS: two rows of two. */
private const val MOST = 4

private val CARD = RoundedCornerShape(18.dp)

/** Today's usual foods, over an empty field that has the keyboard: one tap logs one, at its usual amount. */
@Composable
internal fun UsualTiles(
    state: MacroComposerState,
    tag: String,
    onLog: (MacroTile) -> Unit,
    modifier: Modifier = Modifier,
) {
    val tiles = state.tiles.take(MOST)
    if (tiles.isEmpty()) return
    val strings = strings()
    val title = ComposerText.tiles(state.goesWith, strings)
    val across = if (LocalDensity.current.fontScale >= STACKED_FONT_SCALE) 1 else 2
    Column(
        modifier
            .atTheFoot()
            .verticalScroll(rememberScrollState())
            .padding(top = 10.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        FlowRow(
            Modifier.fillMaxWidth().padding(horizontal = 4.dp),
            horizontalArrangement = Arrangement.SpaceBetween,
            itemVerticalAlignment = Alignment.CenterVertically,
        ) {
            Eyebrow(
                title,
                Modifier.testTag("$tag.usual").clearAndSetSemantics {
                    text = AnnotatedString(title)
                    heading()
                },
            )
            BasicText(
                stringResource(R.string.composer_one_tap),
                style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text3.resolve()),
            )
        }
        for (row in tiles.withIndex().chunked(across)) {
            Row(Modifier.height(IntrinsicSize.Max), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                for ((index, tile) in row) {
                    Tile(tile, onLog, Modifier.weight(1f).fillMaxHeight().testTag("$tag.usual.$index"))
                }
                if (row.size < across) Box(Modifier.weight(1f))
            }
        }
    }
}

@Composable
private fun Tile(
    tile: MacroTile,
    onLog: (MacroTile) -> Unit,
    modifier: Modifier = Modifier,
) {
    val strings = strings()
    val numbers = numberLocale()
    Row(
        modifier
            .heightIn(min = 58.dp)
            .clip(CARD)
            .background(Ink.surface.resolve())
            .clickable(role = Role.Button) { onLog(tile) }
            .spokenAs(ComposerText.spokenTile(tile, strings, numbers))
            .padding(start = 9.dp, end = 12.dp, top = 8.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Marker(tile.marker, Ink.raised)
        Column(verticalArrangement = Arrangement.spacedBy(1.dp)) {
            BasicText(
                tile.name,
                style =
                    TextStyle(
                        fontSize = 15.sp,
                        lineHeight = 20.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Ink.text.resolve(),
                    ),
            )
            BasicText(
                ComposerText.tile(tile, strings, numbers),
                style =
                    TextStyle(
                        fontSize = 12.sp,
                        lineHeight = 16.sp,
                        fontFeatureSettings = "tnum",
                        color = Ink.text3.resolve(),
                    ),
            )
        }
    }
}
