package dev.svindland.stadig.design

import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.AccessibilityManager
import androidx.compose.ui.platform.LocalAccessibilityManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import android.view.accessibility.AccessibilityManager as AndroidAccessibilityManager

/**
 * What the last action did and the way back, as iOS's toast has it: the words with Undo beside them, or under them where they don't
 * both fit. [state] shows one at a time and holds the next until it has gone. For the newest to take its place, as the apps' do, the
 * caller collects what there is to say with `collectLatest`, which ends the one showing: that one's action can't be taken any more.
 *
 * Pass `SnackbarDuration.Long`, which is ten seconds, or as long as the person has asked Android for to take action. With a screen
 * reader on it stays until it's answered, dismissed or replaced. Material's host says the words to a reader as they come, so they have
 * no live region of their own here: they would be said twice.
 *
 * A tap made as it comes isn't Undo's: it was for what is under it, or for the one before it. [modifier] places it, over the page and
 * clear of the bars.
 */
@Composable
fun UndoSnackbarHost(
    state: SnackbarHostState,
    modifier: Modifier = Modifier,
) {
    CompositionLocalProvider(LocalAccessibilityManager provides withTimeForAReader()) {
        SnackbarHost(state, modifier) { data ->
            val undo = data.visuals.actionLabel?.let { MessageButton(it, "toast.undo", data::performAction) }
            Message(
                data.visuals.message,
                listOfNotNull(undo),
                Modifier.ignoringSecondTap(data).testTag("toast"),
                Modifier.testTag("toast.message"),
            )
        }
    }
}

/**
 * How long something with a button in it stays: until it's answered while a touch says what's under it rather than pressing it, and
 * otherwise what the person's settings say. It's Compose's own rule for the Androids before 10. Since then it asks Android, whose
 * answer with TalkBack on is the ten seconds there are anyway: too few to hear the words, find the button and press it.
 */
@Composable
private fun withTimeForAReader(): AccessibilityManager {
    val context = LocalContext.current
    val settings = LocalAccessibilityManager.current
    return remember(context, settings) {
        val android = context.getSystemService(AndroidAccessibilityManager::class.java)
        object : AccessibilityManager {
            override fun calculateRecommendedTimeoutMillis(
                originalTimeoutMillis: Long,
                containsIcons: Boolean,
                containsText: Boolean,
                containsControls: Boolean,
            ): Long {
                if (containsControls && android.isTouchExplorationEnabled) return Long.MAX_VALUE
                return settings?.calculateRecommendedTimeoutMillis(
                    originalTimeoutMillis,
                    containsIcons,
                    containsText,
                    containsControls,
                ) ?: originalTimeoutMillis
            }
        }
    }
}
