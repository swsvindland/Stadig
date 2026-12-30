package dev.svindland.stadig.design

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp

/** What was last said to a screen reader, and how many times something was. */
data class Announcement(
    val text: String,
    val count: Int,
) {
    fun say(words: String) = Announcement(words, count + 1)
}

/** Says an [announcement] through a polite live region, once each time it changes; nothing until there is one. */
@Composable
fun Said(
    announcement: Announcement,
    tag: String,
) {
    if (announcement.text.isEmpty()) return
    Box(
        Modifier
            .size(1.dp)
            .testTag(tag)
            // The same words said twice in a row are still a change: a zero-width mark on every other one.
            .semantics {
                liveRegion = LiveRegionMode.Polite
                contentDescription = announcement.text + if (announcement.count % 2 == 0) "​" else ""
            },
    )
}

/**
 * Whether whoever types [text] is done with it: a year is refused three times on its way to four digits, and with a reader each key can
 * take as long as it likes. They're done when the field isn't [focused] any more, and when the keyboard is put away, since a reader that
 * goes on to the next thing leaves the field its focus.
 */
@Composable
fun isDoneTyping(
    text: String,
    focused: Boolean,
): Boolean {
    val keyboard = keyboardShows()
    // Keys of the phone's own never show here, and leave the field by Tab.
    var typedOnIt by remember { mutableStateOf(false) }
    LaunchedEffect(text) { typedOnIt = keyboard }
    return !focused || (typedOnIt && !keyboard)
}

/**
 * Says to a screen reader why [text] was [refused], beside its field, once whoever typed it [is done][isDoneTyping] and Swift has
 * [answered], since what's refused in one unit may be taken in the one just picked. Each number that's typed is said once, and what a
 * page has as it's made isn't. Put right, there's nothing left to say.
 */
@Composable
fun RefusalSaid(
    text: String,
    refused: Boolean,
    answered: Boolean,
    focused: Boolean,
    message: String,
    tag: String,
) {
    var announcement by remember { mutableStateOf(Announcement("", 0)) }
    var said by remember { mutableStateOf<String?>(text) }
    val words by rememberUpdatedState(message)
    val done = isDoneTyping(text, focused) && answered
    LaunchedEffect(text, refused, done) {
        if (!refused || said != text) said = null
        if (!refused) announcement = announcement.copy(text = "")
        if (!refused || !done || said == text) return@LaunchedEffect
        said = text
        announcement = announcement.say(words)
    }
    Said(announcement, tag)
}

@Composable
private fun keyboardShows(): Boolean {
    val keyboard = WindowInsets.ime
    val density = LocalDensity.current
    val shows by remember(keyboard, density) { derivedStateOf { keyboard.getBottom(density) > 0 } }
    return shows
}
