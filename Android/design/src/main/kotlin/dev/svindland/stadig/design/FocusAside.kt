package dev.svindland.stadig.design

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.focusTarget
import androidx.compose.ui.focus.onFocusChanged

/**
 * A page's own place for a keyboard's focus, for when what had it goes and what should have it next isn't known, or isn't there yet.
 * Android leaves no window without it once no finger is on the screen, and gives it to the first thing there is: a tab beside the page, or
 * a field, which is in use by that.
 *
 * It's the page itself. Nothing is seen or said of it and nothing moves, nothing else can give the focus to it, and the next Tab goes on to
 * what's on the page.
 */
@Stable
class FocusAside {
    private val requester = FocusRequester()
    private var open by mutableStateOf(false)

    /** Goes on what holds the page. */
    val place =
        Modifier
            .focusRequester(requester)
            .onFocusChanged { if (!it.isFocused) open = false }
            .focusProperties { canFocus = open }
            .focusTarget()

    fun take() {
        open = true
        if (!requester.requestFocus()) open = false
    }
}
