package dev.svindland.stadig.macro.log

import androidx.annotation.DrawableRes
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.MacroSelection
import dev.svindland.stadig.macro.shared.SelectionText
import dev.svindland.stadig.design.R as DesignR

/** What a + of the page says, at a [time] as the page writes it: that it logs then, or takes the foods that are picked out there. */
@Composable
internal fun MacroSelection.placeWords(
    time: String,
    format: LogFormat,
): String = if (isEmpty) stringResource(R.string.log_at, time) else SelectionText.here(this, time, format.strings)

/** Its mark: a +, or an arrow or a copy to where it is. */
@get:DrawableRes
internal val MacroSelection.placeMark: Int
    get() =
        when {
            isEmpty -> DesignR.drawable.ic_plus
            moves -> R.drawable.ic_move_here
            else -> R.drawable.ic_copy_here
        }

/** Before a food while some are picked out: whether it's one of them. The row says so to a reader. */
@Composable
internal fun PickedMark(
    isPicked: Boolean,
    modifier: Modifier = Modifier,
) = Image(
    painterResource(if (isPicked) R.drawable.ic_picked else R.drawable.ic_not_picked),
    contentDescription = null,
    colorFilter = ColorFilter.tint((if (isPicked) LocalAccent.current else Ink.text3).resolve()),
    modifier = modifier.size(22.dp),
)
