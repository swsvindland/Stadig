package dev.svindland.stadig.lift

import androidx.compose.runtime.Composable
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.lifecycle.viewmodel.navigation3.rememberViewModelStoreNavEntryDecorator
import androidx.navigation3.runtime.NavBackStack
import androidx.navigation3.runtime.NavEntry
import androidx.navigation3.runtime.NavKey
import androidx.navigation3.runtime.rememberDecoratedNavEntries
import androidx.navigation3.runtime.rememberNavBackStack
import androidx.navigation3.runtime.rememberSaveableStateHolderNavEntryDecorator
import dev.svindland.stadig.lift.exercise.ExerciseKey
import dev.svindland.stadig.lift.exercise.closes
import kotlinx.serialization.Serializable

/** The bar's tabs, in its order. iOS's other two, Progress and Body, come with their pages: a tab with nothing behind it does nothing. */
enum class MainTab { TODAY, PLAN }

/** Plan's place, the root of its tab. */
@Serializable
data object PlanKey : NavKey

/** Why the block looks as it does, over Plan. */
@Serializable
data object PlanWhyKey : NavKey

/** Every day of the block, over Plan. */
@Serializable
data object PlanDaysKey : NavKey

/** A day of a block in full, over Plan or the block's days. */
@Serializable
data class PlanDayKey(
    val mesocycleID: String,
    val dayID: String,
) : NavKey

/**
 * The main screen's back stacks: one for each tab, which keeps its pages while the other shows, and one [over] both for the session and
 * its summary, which belong to neither. What shows is Today's, then Plan's when it's the tab, then the one over them; so back goes from
 * Plan's root to Today, and from Today out of the app.
 *
 * A page opens another only while it's the one on top, and goes by name, so the second of two quick taps opens or closes nothing more.
 */
@Stable
internal class MainStacks(
    private val today: NavBackStack<NavKey>,
    private val plan: NavBackStack<NavKey>,
    private val over: NavBackStack<NavKey>,
    shown: MutableState<MainTab>,
) {
    var tab by shown
        private set

    private val ofTheTab: NavBackStack<NavKey>
        get() = if (tab == MainTab.PLAN) plan else today

    /** The stack with the page on top of all of them. */
    private val showing: NavBackStack<NavKey>
        get() = if (over.isEmpty()) ofTheTab else over

    val top: NavKey
        get() = showing.last()

    /** Whether that's a tab's own first page, where the bars are. */
    val atRoot: Boolean
        get() = over.isEmpty() && ofTheTab.size == 1

    /** Shows [next] as it was left; the one shown already goes back to its first page. */
    fun select(next: MainTab) {
        if (next == tab) {
            while (ofTheTab.size > 1) ofTheTab.removeAt(ofTheTab.lastIndex)
        } else {
            tab = next
        }
    }

    /** Whether the session's page is open under another one, which nobody sees and which hears of nothing until it shows. */
    val sessionIsCovered: Boolean
        get() = SessionKey in over && top != SessionKey

    /** Opens [page] on [from], in the same stack, if that's the page on top. */
    fun open(
        page: NavKey,
        from: NavKey,
    ) {
        if (top == from) showing.add(page)
    }

    /** Opens [page] over both tabs, once. */
    fun openOver(page: NavKey) {
        if (page !in over) over.add(page)
    }

    /** Takes [page] away, wherever it is; the one that shows, if it's open more than once. */
    fun close(page: NavKey) {
        val stack = listOf(over, ofTheTab, today, plan).firstOrNull { page in it } ?: return
        stack.removeAt(stack.lastIndexOf(page))
    }

    /**
     * The session is over, and its page goes. Those opened from it go with it, or Back from an exercise's would be the session that has
     * ended. A summary that's already open stays.
     */
    fun closeSession() {
        val place = over.indexOf(SessionKey)
        if (place < 0) return
        do over.removeAt(place) while (over.getOrNull(place) is ExerciseKey)
    }

    /** Whether the page of [key] is the first over the session, and so closes; any other goes back. */
    fun closes(key: ExerciseKey): Boolean = over.closes(key)

    fun back() {
        when {
            over.isNotEmpty() -> over.removeAt(over.lastIndex)
            ofTheTab.size > 1 -> ofTheTab.removeAt(ofTheTab.lastIndex)
            else -> tab = MainTab.TODAY
        }
    }

    /**
     * What to show, from the bottom up. Each stack has its entries made and kept by itself, whether or not it shows: an entry that left
     * its stack would lose its ViewModels and its place.
     *
     * What an entry keeps goes by its content key alone, for the whole activity. A page can be open in two stacks at once, an exercise's
     * say, or twice in one: a lift, its substitute and the lift again. The one closed first would take the other's ViewModel with it, so
     * the stack is in the key, and which of its likes in that stack it is.
     */
    @Composable
    fun entries(page: (NavKey) -> NavEntry<NavKey>): List<NavEntry<NavKey>> {
        val todays = kept("today", today, page)
        val plans = kept("plan", plan, page)
        val overs = kept("over", over, page)
        return if (tab == MainTab.PLAN) todays + plans + overs else todays + overs
    }

    @Composable
    private fun kept(
        name: String,
        stack: NavBackStack<NavKey>,
        page: (NavKey) -> NavEntry<NavKey>,
    ): List<NavEntry<NavKey>> {
        val entries =
            stack.mapIndexed { index, key ->
                val entry = page(key)
                val before = stack.subList(0, index).count { it == key }
                NavEntry(key, contentKey = "$name $before ${entry.contentKey}", entry.metadata) { entry.Content() }
            }
        return rememberDecoratedNavEntries(
            entries,
            listOf(rememberSaveableStateHolderNavEntryDecorator(), rememberViewModelStoreNavEntryDecorator()),
        )
    }
}

/**
 * The stacks a launch starts with: [initial]'s pages, each on its own, and the first one that's over both tabs with all that follows it.
 * It opens on Plan when one of the tabs' is Plan's.
 */
@Composable
internal fun rememberMainStacks(initial: List<NavKey>): MainStacks {
    val inTabs = initial.takeWhile { !it.isOverBoth() }
    val onPlan = inTabs.filter { it.isPlans() }
    val today = rememberNavBackStack(TodayKey, *inTabs.filter { it is AssessmentKey }.toTypedArray())
    val plan = rememberNavBackStack(PlanKey, *onPlan.filter { it != PlanKey }.toTypedArray())
    val over = rememberNavBackStack(*initial.drop(inTabs.size).toTypedArray())
    val tab = rememberSaveable { mutableStateOf(if (onPlan.isEmpty()) MainTab.TODAY else MainTab.PLAN) }
    return remember(today, plan, over, tab) { MainStacks(today, plan, over, tab) }
}

private fun NavKey.isPlans() =
    this is PlanKey || this is PlanWhyKey || this is PlanDaysKey || this is PlanDayKey || this is ExerciseKey

private fun NavKey.isOverBoth() = this is SessionKey || this is SummaryKey
