package dev.svindland.stadig.macro

import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.LocalUndoHeight
import dev.svindland.stadig.design.isReaderOn
import dev.svindland.stadig.design.roomForTheMessage

/**
 * Room at the end of what scrolls under the Undo message, inside of the place that stands in. With a screen reader the message is there until
 * it's answered, and nothing could be scrolled clear of it. It's as high as the message, whose words can take more lines than one, and has
 * room for one of a line before that's there to be measured: a focus goes clear of where it comes. Null without a reader: it's soon gone.
 */
@Composable
internal fun roomUnderTheMessage(): PaddingValues? {
    if (!isReaderOn()) return null
    val line = roomForTheMessage()
    val message = LocalUndoHeight.current
    val density = LocalDensity.current
    return remember(line, message, density) { MessageRoom(message, line, density) }
}

private class MessageRoom(
    private val message: () -> Int,
    private val line: Dp,
    private val density: Density,
) : PaddingValues {
    override fun calculateBottomPadding() = maxOf(line, with(density) { message().toDp() })

    override fun calculateTopPadding() = 0.dp

    override fun calculateLeftPadding(layoutDirection: LayoutDirection) = 0.dp

    override fun calculateRightPadding(layoutDirection: LayoutDirection) = 0.dp
}
