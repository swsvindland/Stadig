package dev.svindland.stadig.design

import androidx.compose.material3.SnackbarData
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarVisuals
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.AccessibilityManager
import androidx.compose.ui.platform.LocalAccessibilityManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.clearAndSetSemantics
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import android.view.accessibility.AccessibilityManager as AndroidAccessibilityManager

/**
 * What the last action did and the way back, for [RootPage] to say, as iOS's toast has it: [words], with [undo] on a button, or null
 * where there's nothing to take back. [dismiss] is on another when it waits to be answered.
 *
 * [about] is the app's own record of what was done, and tells one message from the next: the same words about another are a new message,
 * with a time and an Undo of its own, and one about the same is the one that's up. So each needs an id of its own: what Undo goes by
 * won't do, since a record with nothing to take back has none, and two of those would be one. The app keeps the newest until it's told
 * that it has gone, and makes this of it wherever that's convenient: drawn again it's the same message, and a recreated activity says it
 * again.
 *
 * [onUndo] is called at the tap; what it does is the app's to run, and nothing here stops it. [onGone] is called when it has been
 * answered or its time is up, and not when the app itself says something newer, or nothing. It's for the app to let go of [about], if
 * that is still what it keeps.
 *
 * [row] is the id of the row that went from a list, where that's what was done: the one [RowsFocus.leave] was told of. A screen reader's
 * focus goes back to the list from the message's buttons by it.
 *
 * [undoFromARow] is Undo as an action of any row ([LocalUndoAction]), where the message's own words aren't beside it to say of what. With null
 * no row has one.
 */
class UndoMessage(
    val about: Any,
    val words: String,
    val undo: String?,
    val dismiss: String,
    val onUndo: () -> Unit,
    val onGone: () -> Unit,
    val row: String? = null,
    val undoFromARow: String? = undo,
)

/** A message that's up: as it was last made, and whether it [waits] to be answered. Once it's no longer [open], a press is too late. */
private class Showing(
    val latest: State<UndoMessage>,
    val waits: Boolean,
) : SnackbarVisuals {
    var open by mutableStateOf(true)

    override val message get() = latest.value.words
    override val actionLabel get() = latest.value.undo
    override val withDismissAction = false

    // Material's own timer never ends it: UndoSnackbarHost does.
    override val duration = SnackbarDuration.Indefinite
}

/**
 * Shows the message of the [places], one at a time: a newer one takes the place of the one that's up, and null takes it down. They're
 * told as one of its buttons is pressed and takes a screen reader's focus with it, before anything comes of it, and have its Undo to press
 * for as long as it's up.
 *
 * It comes up once it's [seen], and goes by itself after [timeToAct] in sight. While something covers it no time runs, and then it has
 * all of it again: nobody knows how much of the first was seen.
 *
 * Where the time has no end it has a Dismiss: Undo would be the only way to be rid of it. Both are settled as it comes, so turning the
 * reader off can't leave a message that neither goes nor can be sent away. Material's host says the words to a reader as they come, so
 * they have no live region of their own: they would be said twice.
 *
 * A tap made as it comes isn't for its buttons: it was for what is under it, or for the one before it.
 */
@Composable
internal fun UndoSnackbarHost(
    places: UndoPlaces,
    seen: Boolean,
    modifier: Modifier = Modifier,
) {
    val message = places.message.value
    val state = remember { SnackbarHostState() }
    val reader = rememberReadersFocus()
    val inSight by rememberUpdatedState(seen)
    // Where the reader's focus was as the message came.
    var before by remember { mutableStateOf<String?>(null) }
    if (message != null) {
        val context = LocalContext.current
        val settings = LocalAccessibilityManager.current
        key(message.about) {
            LaunchedEffect(Unit) {
                // One that takes another's place can come with the focus on that one's buttons, and has it go back to the same.
                if (!reader.isIn(THE_MESSAGE)) {
                    before = null
                    before = reader.whereItIs()
                }
                // The rows see to the one that a Delete sends it to.
                if (message.row == null) before?.let { reader.staysClear(it) }
            }
            val latest = rememberUpdatedState(message)
            LaunchedEffect(Unit) {
                snapshotFlow { inSight }.first { it }
                val reader = context.getSystemService(AndroidAccessibilityManager::class.java)
                val time = timeToAct(message.undo != null, reader.isTouchExplorationEnabled, settings)
                val showing = Showing(latest, waits = time == Long.MAX_VALUE)
                places.isAnswered = false
                try {
                    coroutineScope {
                        val up = launch { state.showSnackbar(showing) }
                        val clock =
                            launch {
                                snapshotFlow { inSight }.collectLatest {
                                    if (it) {
                                        delay(time)
                                        up.cancel()
                                    }
                                }
                            }
                        up.join()
                        clock.cancel()
                    }
                    if (showing.open) latest.value.onGone()
                } finally {
                    showing.open = false
                }
            }
        }
    }

    fun answer(
        data: SnackbarData,
        act: (UndoMessage) -> Unit,
    ): Boolean {
        val showing = data.visuals as Showing
        if (!showing.open) return false
        showing.open = false
        places.answers++
        places.isAnswered = true
        val up = showing.latest.value
        act(up)
        up.onGone()
        data.dismiss()
        return true
    }
    DisposableEffect(places) {
        val undo = {
            state.currentSnackbarData?.let { data ->
                val label = (data.visuals as Showing).latest.value.undoFromARow
                label?.let { CustomAccessibilityAction(it) { answer(data) { up -> up.onUndo() } } }
            }
        }
        places.undo = undo
        onDispose { if (places.undo === undo) places.undo = null }
    }
    // Material's host has a timer of its own, and asks Android how long that should run. The time is settled above.
    CompositionLocalProvider(LocalAccessibilityManager provides null) {
        SnackbarHost(state, modifier) { data ->
            val showing = data.visuals as Showing
            val up = showing.latest.value

            fun press(act: (UndoMessage) -> Unit) {
                // Asked before the button goes, and the focus with it. A keyboard can press it with the reader's on something else.
                val goesWithIt = !reader.isOffThe(THE_MESSAGE)
                if (!answer(data, act) || !goesWithIt) return
                val from = before.takeIf { up.row == null }
                from?.let { reader.goBackTo(it, left = THE_MESSAGE) }
                places.press = UndoPress(up.row, from)
            }
            val dismiss = MessageButton(up.dismiss, "toast.dismiss") { press {} }
            val undo = up.undo?.let { label -> MessageButton(label, "toast.undo") { press { it.onUndo() } } }
            Message(
                up.words,
                listOfNotNull(dismiss.takeIf { showing.waits }, undo),
                Modifier
                    .ignoringSecondTap(data)
                    .testTag("toast")
                    .readersPlace(THE_MESSAGE)
                    .goneForAReader(!showing.open),
                Modifier.testTag("toast.message").readersPlace(THE_MESSAGES_WORDS),
            )
        }
    }
}

/**
 * An answered message fades out, and what it brings back can be there before it has. That moves the row a reader is on, which would be off
 * the page for as long as it's under the message, and its focus with it.
 */
private fun Modifier.goneForAReader(isAnswered: Boolean): Modifier = if (isAnswered) clearAndSetSemantics {} else this

private const val THE_MESSAGE = "the message"

/** How long a snackbar stays by itself: Material's long duration. */
private const val TEN_SECONDS = 10_000L

/**
 * How long a message stays, for ever being `Long.MAX_VALUE`: until it's answered, if it can be and a touch says what's under it rather
 * than pressing it ([exploring]), and otherwise what the person's settings make of ten seconds. The first is Compose's own rule for the
 * Androids before 10. Since then it asks Android, whose answer with TalkBack on is the ten seconds there are anyway: too few to hear the
 * words, find the button and press it.
 */
private fun timeToAct(
    canUndo: Boolean,
    exploring: Boolean,
    settings: AccessibilityManager?,
): Long {
    if (canUndo && exploring) return Long.MAX_VALUE
    return settings?.calculateRecommendedTimeoutMillis(
        TEN_SECONDS,
        containsIcons = true,
        containsText = true,
        containsControls = canUndo,
    ) ?: TEN_SECONDS
}
