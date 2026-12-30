package dev.svindland.stadig.macro

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.LocalWindow
import dev.svindland.stadig.design.Window
import dev.svindland.stadig.design.windowShape

/** [content] in a window [size] dp across and down, drawn small enough to be all there. Without one it's the emulator's own. */
@Composable
internal fun InAWindow(
    size: Pair<Int, Int>?,
    content: @Composable () -> Unit,
) {
    val own = LocalWindow.current
    val base = LocalDensity.current
    val (across, down) = size?.let { (across, down) -> across.dp to down.dp } ?: (own.width to own.height)
    val small = minOf(1f, own.width / across, own.height / down)
    CompositionLocalProvider(
        LocalWindow provides Window(across, down, windowShape(across, down), fold = null),
        LocalDensity provides Density(base.density * small, base.fontScale),
    ) { Box(Modifier.size(across, down)) { content() } }
}
