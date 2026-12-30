package dev.svindland.stadig.lift

import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.runtime.Composable
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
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
import dev.svindland.stadig.design.StackPage
import dev.svindland.stadig.lift.exercise.ExerciseKey
import dev.svindland.stadig.lift.exercise.closes
import dev.svindland.stadig.lift.settings.FocusKey
import dev.svindland.stadig.lift.settings.GymKey
import dev.svindland.stadig.lift.settings.OutsideKey
import dev.svindland.stadig.lift.settings.ProfileKey
import dev.svindland.stadig.lift.settings.SettingsKey
import dev.svindland.stadig.lift.settings.SourcesKey
import kotlinx.serialization.Serializable
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.lift.shared.R as SharedR

/** The bar's tabs, in its order: what each is called there, and the first page of its stack. */
enum class MainTab(
    internal val root: NavKey,
    @StringRes internal val title: Int,
    @DrawableRes internal val mark: Int,
    internal val testTag: String,
) {
    TODAY(TodayKey, R.string.today_title, R.drawable.ic_goal_stronger, "tab.today"),
    PLAN(PlanKey, SharedR.string.plan_title, R.drawable.ic_welcome_calendar, "tab.plan"),
    PROGRESS(ProgressKey, SharedR.string.progress_title, DesignR.drawable.ic_tab_progress, "tab.progress"),
    BODY(BodyKey, SharedR.string.body_title, DesignR.drawable.ic_tab_body, "tab.body"),
}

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

/** Progress's place, the root of its tab. */
@Serializable
data object ProgressKey : NavKey

/** The six scores as one figure, over Progress. */
@Serializable
data object ShapeKey : NavKey

/** One score's own page, over Your shape: "endurance", "agility" or "discipline". */
@Serializable
data class ScoreKey(
    val stat: String,
) : NavKey

/** How far the person's ratings can be believed, over Progress. */
@Serializable
data object RatingsKey : NavKey

/** Every session and outside activity, over Progress. */
@Serializable
data object HistoryKey : NavKey

/** Where a session's detail was opened from, which its heading says: the history and Plan are one, as on iOS. */
enum class DetailFrom { HISTORY, SUMMARY }

/** A finished session in full, over the history, Plan or the session's summary. */
@Serializable
data class SessionDetailKey(
    val sessionID: String,
    val from: DetailFrom,
) : NavKey

/** Body's place, the root of its tab. */
@Serializable
data object BodyKey : NavKey

/** The ratios, the sides and what the program does about them, over Body. */
@Serializable
data object ProportionsKey : NavKey

/** The progress photos, over Body. */
@Serializable
data object PhotosKey : NavKey

/**
 * The main screen's back stacks: one for each of the [tabs], which keeps its pages while another shows, and one [over] them all for the
 * session and its summary, which belong to none. What shows is Today's, then the tab's when it's another, then the one over them; so back
 * goes from any other tab's first page to Today, and from Today out of the app.
 *
 * A page opens another only while it's the one on top, and goes by name, so the second of two quick taps opens or closes nothing more.
 */
@Stable
internal class MainStacks(
    private val tabs: Map<MainTab, NavBackStack<NavKey>>,
    private val over: NavBackStack<NavKey>,
    shown: MutableState<MainTab>,
) {
    var tab by shown
        private set

    private val ofTheTab: NavBackStack<NavKey>
        get() = tabs.getValue(tab)

    /** The stack with the page on top of all of them. */
    private val showing: NavBackStack<NavKey>
        get() = if (over.isEmpty()) ofTheTab else over

    val top: NavKey
        get() = showing.last()

    /** Whether that's a tab's own first page, where the bars are. */
    val atRoot: Boolean
        get() = over.isEmpty() && ofTheTab.size == 1

    /** Whether a tab's page is what shows, and none that's over them. */
    val tabsShow: Boolean
        get() = over.isEmpty()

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

    /** Opens [page] on [from], in the stack that one is on top of, if nothing is over it. */
    fun open(
        page: NavKey,
        from: NavKey,
    ) {
        if (top == from) showing.add(page)
    }

    /** Opens [page] over the tabs, once. */
    fun openOver(page: NavKey) {
        if (page !in over) over.add(page)
    }

    /**
     * Shows the session: the page there is of it, with the exercises' that were opened over it closed, or a new one over all there is. Nothing
     * is typed on an exercise's page, so nothing is lost with it.
     */
    fun showSession() {
        openOver(SessionKey)
        while (over.last() is ExerciseKey) over.removeAt(over.lastIndex)
    }

    /** Closes [page] while it's the one on top. Its likes further down, or in a tab nobody sees, stay for whoever opened them. */
    fun close(page: NavKey) {
        if (top == page) back()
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
     *
     * Each is a [StackPage]: a page that has been closed takes nothing more.
     */
    @Composable
    fun entries(page: (NavKey) -> NavEntry<NavKey>): List<NavEntry<NavKey>> {
        val ofTabs = tabs.mapValues { (tab, stack) -> key(tab) { kept(tab.name, stack, page) } }
        val overs = kept("over", over, page)
        return setOf(MainTab.TODAY, tab).flatMap(ofTabs::getValue) + overs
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
                // Told as it's asked, and not by the place it had: a closed page is still drawn, and its like may be further down.
                val onTop = { showing === stack && stack.lastOrNull() == key && stack.count { it == key } > before }
                NavEntry(key, contentKey = "$name $before ${entry.contentKey}", entry.metadata) {
                    StackPage(onTop) { entry.Content() }
                }
            }
        return rememberDecoratedNavEntries(
            entries,
            listOf(rememberSaveableStateHolderNavEntryDecorator(), rememberViewModelStoreNavEntryDecorator()),
        )
    }
}

/**
 * The stacks a launch starts with: [initial]'s pages, each on its own tab's, and the first one that's over the tabs with all that follows
 * it. It opens on the last tab they name.
 */
@Composable
internal fun rememberMainStacks(initial: List<NavKey>): MainStacks {
    val inTabs = initial.takeWhile { it.tab != null }
    val tabs =
        MainTab.entries.associateWith { tab ->
            val pages = inTabs.filter { it.tab == tab && it != tab.root }
            key(tab) { rememberNavBackStack(tab.root, *pages.toTypedArray()) }
        }
    val over = rememberNavBackStack(*initial.drop(inTabs.size).toTypedArray())
    val shown = rememberSaveable { mutableStateOf(inTabs.lastOrNull()?.tab ?: MainTab.TODAY) }
    return remember(over, shown, *tabs.values.toTypedArray()) { MainStacks(tabs, over, shown) }
}

/** The tab a page is on when the app opens with it, and none for one that's over them. An exercise's opens from Plan, Settings from Today. */
internal val NavKey.tab: MainTab?
    get() =
        MainTab.entries.firstOrNull { it.root == this } ?: when (this) {
            is AssessmentKey, is StepsKey -> MainTab.TODAY
            is SettingsKey, is ProfileKey, is OutsideKey, is GymKey, is FocusKey, is SourcesKey -> MainTab.TODAY
            is PlanWhyKey, is PlanDaysKey, is PlanDayKey, is ExerciseKey -> MainTab.PLAN
            is ShapeKey, is ScoreKey, is RatingsKey, is HistoryKey -> MainTab.PROGRESS
            is ProportionsKey, is PhotosKey -> MainTab.BODY
            else -> null
        }
