package dev.svindland.stadig.macro

import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.animation.AnimatedContentTransitionScope
import androidx.compose.animation.ContentTransform
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.togetherWith
import androidx.compose.runtime.Composable
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.navigation3.runtime.NavBackStack
import androidx.navigation3.runtime.NavEntry
import androidx.navigation3.runtime.NavKey
import androidx.navigation3.runtime.rememberNavBackStack
import androidx.navigation3.scene.Scene
import dev.svindland.stadig.design.StackPage
import dev.svindland.stadig.macro.shared.MacroLogViewModel
import kotlinx.serialization.Serializable
import dev.svindland.stadig.design.R as DesignR

/** Today's own page. */
@Serializable
data object TodayKey : NavKey

/** The Log tab's own page. */
@Serializable
data object LogKey : NavKey

/** The Plan tab's own page. */
@Serializable
data object PlanKey : NavKey

/** The Progress tab's own page. */
@Serializable
data object ProgressKey : NavKey

/** The weekly check-ins, over the Plan tab's own page. */
@Serializable
data object CheckInsKey : NavKey

/**
 * Your shape, over the tab it was opened [from], which the page names. It can be open over two, beside a wide window's tabs, and what a page
 * keeps goes by its key's text: with the tab in that, each keeps its own.
 */
@Serializable
data class ShapeKey(
    val from: MacroTab,
) : NavKey

/**
 * The app's tabs, in their order, each with the page it starts on. iOS has Supplements before Plan too: it comes here with its page,
 * so that no tab leads nowhere.
 */
enum class MacroTab(
    val root: NavKey,
    @StringRes val label: Int,
    @DrawableRes val icon: Int,
    val testTag: String,
) {
    TODAY(TodayKey, R.string.tab_today, R.drawable.ic_tab_today, "tab.today"),
    LOG(LogKey, R.string.tab_log, R.drawable.ic_tab_log, "tab.log"),
    PLAN(PlanKey, R.string.tab_plan, R.drawable.ic_tab_plan, "tab.plan"),
    PROGRESS(ProgressKey, R.string.tab_progress, DesignR.drawable.ic_tab_progress, "tab.progress"),
    ;

    companion object {
        /** The tab with this name, in capitals or not; null when there's none. */
        fun named(name: String?): MacroTab? = entries.firstOrNull { it.name.equals(name, ignoreCase = true) }
    }
}

/**
 * The tab that's shown, and each tab's own pages, kept while another is shown. Today is under all the others: Back goes to it from
 * their first page, and from there out of the app.
 *
 * Every way to the Log tab and away from it is here, since [log] has to hear of both: left, it goes back to today.
 */
@Stable
class MainTabs(
    shown: MutableState<MacroTab>,
    private val stacks: Map<MacroTab, NavBackStack<NavKey>>,
    private val log: MacroLogViewModel,
    private val lastTab: LastTab,
) {
    var shown by shown
        private set

    /**
     * Whether Progress has still to go to its weight's card, which it does once that's there ([showWeight]). It isn't kept through a
     * recreate, and is over with any other tap on a tab: the page never moves by itself later, when nobody has asked.
     */
    var goesToWeight by mutableStateOf(false)
        private set

    /** Whether the page is a tab's first one, which is where a phone has its tabs. */
    val atRoot get() = pages(shown).size == 1

    fun pages(tab: MacroTab): NavBackStack<NavKey> = stacks.getValue(tab)

    /** A tap on [tab]: that one as it was left, or the first page of the one that's shown already. */
    fun choose(tab: MacroTab) {
        goesToWeight = false
        if (tab == shown) toRoot(tab) else show(tab)
    }

    /** Whether [page] is the one that's shown. One that has been closed still fades for a moment over what comes back. */
    fun isOnTop(page: NavKey): Boolean = pages(shown).last() == page

    /** Back: the page before in this tab, or Today from another's first page. */
    fun back() {
        val pages = pages(shown)
        if (pages.size > 1) {
            pages.removeAt(pages.lastIndex)
        } else if (shown != MacroTab.TODAY) {
            show(MacroTab.TODAY)
        }
    }

    /** Opens [page] over [from], if that's the page that's shown: a second tap finds it covered. */
    fun open(
        page: NavKey,
        from: NavKey,
    ) {
        val pages = pages(shown)
        if (pages.last() == from) pages.add(page)
    }

    /** Leaves [page] by a button of its own. A second tap, with the page gone, doesn't leave the one under it too. */
    fun close(page: NavKey) {
        val pages = pages(shown)
        if (pages.size > 1 && pages.last() == page) pages.removeAt(pages.lastIndex)
    }

    /** [day] on the Log tab, whatever page it was left on. */
    fun showInLog(day: String) {
        log.show(day)
        toRoot(MacroTab.LOG)
        if (shown != MacroTab.LOG) show(MacroTab.LOG)
    }

    /** Today's own page, whatever page the app was left on. */
    fun showToday() {
        toRoot(MacroTab.TODAY)
        if (shown != MacroTab.TODAY) show(MacroTab.TODAY)
    }

    /** The weight's card on Progress, however that tab was left. */
    fun showWeight() {
        toRoot(MacroTab.PROGRESS)
        if (shown != MacroTab.PROGRESS) show(MacroTab.PROGRESS)
        goesToWeight = true
    }

    /** It's there, or there's none to go to. */
    fun wentToWeight() {
        goesToWeight = false
    }

    private fun toRoot(tab: MacroTab) {
        val pages = pages(tab)
        while (pages.size > 1) pages.removeAt(pages.lastIndex)
    }

    private fun show(tab: MacroTab) {
        if (shown == MacroTab.LOG) log.leave()
        goesToWeight = false
        shown = tab
        lastTab.keep(tab)
        if (tab == MacroTab.LOG) log.arrive()
    }
}

/** What an entry says of itself: the tab it's on. */
private const val ON = "tab"

/**
 * This page on [tab], from [pages], which says there that it's on that one. Each is a [StackPage]: it takes nothing more once it isn't the
 * one [onTop].
 */
internal fun NavKey.on(
    tab: MacroTab,
    pages: (NavKey) -> NavEntry<NavKey>,
    onTop: (NavKey) -> Boolean,
): NavEntry<NavKey> {
    val page = pages(this)
    return NavEntry(this, page.contentKey, page.metadata + (ON to tab)) {
        StackPage({ onTop(this) }, beginsWithBack = this != tab.root) { page.Content() }
    }
}

internal typealias Motion = AnimatedContentTransitionScope<Scene<NavKey>>.() -> ContentTransform

/**
 * How one page gives way to another: at once between two tabs, as iOS's do, since neither is a page over the other, and [otherwise] as
 * Navigation has it. It's by the tab and not by the page: beside a wide window's tabs one can be left on a page over its first, or for one
 * that was.
 */
internal fun motion(otherwise: Motion): Motion =
    {
        if (initialState.metadata[ON] == targetState.metadata[ON]) {
            otherwise()
        } else {
            EnterTransition.None togetherWith ExitTransition.None
        }
    }

/**
 * The tabs, on [asked] to begin with, and otherwise on the one the app was left on, or Today. The one shown and every tab's pages come
 * through a recreate, and the process being ended.
 */
@Composable
fun rememberMainTabs(
    asked: MacroTab?,
    log: MacroLogViewModel,
    lastTab: LastTab,
): MainTabs {
    val shown = rememberSaveable { mutableStateOf(asked ?: lastTab.read() ?: MacroTab.TODAY) }
    val stacks = MacroTab.entries.associateWith { key(it) { rememberNavBackStack(it.root) } }
    return remember(log, lastTab) { MainTabs(shown, stacks, log, lastTab) }
}
