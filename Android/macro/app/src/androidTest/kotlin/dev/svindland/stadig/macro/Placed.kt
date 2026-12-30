package dev.svindland.stadig.macro

import androidx.compose.ui.test.SemanticsMatcher

/**
 * What's on the page. A lazy list makes a row before it's needed and keeps one for a while after, and places neither: a test finds it, takes
 * it for one in sight, and taps what's there instead. Scrolling goes by it too, so what a list is to be scrolled to says this as well.
 */
internal val isPlaced = SemanticsMatcher("is placed") { it.layoutInfo.isPlaced }
