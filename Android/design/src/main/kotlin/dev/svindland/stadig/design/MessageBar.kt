package dev.svindland.stadig.design

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SnackbarDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.key
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp

/** A button of a message's: its words, its test tag and what it does. */
data class MessageButton(
    val label: String,
    val testTag: String,
    val onClick: () -> Unit,
)

/**
 * Says what failed with the app open (P77) for as long as the model has any of it: until it's put right, or the person dismisses it.
 * It stays while it's tried again, so a second failure isn't taken for a success, and a recreated activity shows it too. The buttons
 * go under the words where both don't fit beside them.
 *
 * [problem] is the failure itself, a new one each time something fails: a screen reader then says it again, and a tap made as it
 * comes, which was meant for what was there before it, isn't taken. What it says can stay for long, so it goes under the page and not
 * over it, and keeps clear of the system bar and the keyboard through [modifier], in the page's place. The page moves under the finger
 * as it comes and goes, so what holds the page takes [ignoringSecondTap] for the same failure: the second tap of a double tap on
 * [dismiss] would land on whatever comes down to it.
 */
@Composable
fun ProblemBar(
    problem: Any,
    words: String,
    testTag: String,
    dismiss: MessageButton,
    tryAgain: MessageButton,
    modifier: Modifier = Modifier,
) {
    key(problem) {
        Message(
            words,
            listOf(dismiss, tryAgain),
            modifier.ignoringSecondTap(problem).testTag(testTag),
            Modifier.semantics { liveRegion = LiveRegionMode.Polite },
        )
    }
}

/** What the app says at the foot of the window, in the ground's colour on ink, with [buttons] after the [words] or under them. */
@Composable
internal fun Message(
    words: String,
    buttons: List<MessageButton>,
    modifier: Modifier = Modifier,
    wordsModifier: Modifier = Modifier,
) {
    val ground = Ink.ground.resolve()
    // Not material3's Snackbar: it sets the first line at one height whatever the text size, which at the largest is against its edge.
    Surface(
        modifier
            .padding(12.dp)
            .widthIn(max = 600.dp)
            .fillMaxWidth(),
        shape = SnackbarDefaults.shape,
        color = Ink.text.resolve(),
        contentColor = ground,
    ) {
        FlowRow(
            Modifier.padding(start = 16.dp, top = 4.dp, end = 4.dp, bottom = 4.dp),
            horizontalArrangement = Arrangement.End,
            itemVerticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                words,
                Modifier
                    .weight(1f)
                    .padding(top = 8.dp, end = 8.dp, bottom = 8.dp)
                    .then(wordsModifier),
                style = MaterialTheme.typography.bodyMedium,
            )
            FlowRow(horizontalArrangement = Arrangement.End) {
                val colors = ButtonDefaults.textButtonColors(contentColor = ground)
                for (button in buttons) {
                    TextButton(button.onClick, Modifier.testTag(button.testTag), colors = colors) { Text(button.label) }
                }
            }
        }
    }
}
