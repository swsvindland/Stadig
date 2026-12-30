package dev.svindland.stadig.macro

import androidx.compose.runtime.mutableStateOf
import androidx.lifecycle.SavedStateHandle
import androidx.navigation3.runtime.NavBackStack
import androidx.navigation3.runtime.NavKey
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroAppModel
import dev.svindland.stadig.macro.shared.MacroLogViewModel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.lang.reflect.Proxy

/**
 * A page opened over a tab's own, and left by its button. On the screen a second tap is held off besides, so what the tabs do with one
 * that gets through is seen only here.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class MainTabsPagesTest {
    /** Never run: the tabs have only to know of the Log tab's model, and nothing here goes there. */
    private val idle = StandardTestDispatcher()
    private val plan = NavBackStack<NavKey>(PlanKey)
    private val progress = NavBackStack<NavKey>(ProgressKey)
    private val today = NavBackStack<NavKey>(TodayKey)
    private val tabs by lazy {
        val stacks =
            MacroTab.entries.associateWith {
                when (it) {
                    MacroTab.PLAN -> plan
                    MacroTab.PROGRESS -> progress
                    MacroTab.TODAY -> today
                    else -> NavBackStack(it.root)
                }
            }
        val model = MacroAppModel(noBridge(), { 0 }, MutableStateFlow(null), {}, CoroutineScope(idle))
        MainTabs(mutableStateOf(MacroTab.PLAN), stacks, MacroLogViewModel(model, SavedStateHandle()), LastTab.NONE)
    }

    private fun noBridge() =
        Proxy.newProxyInstance(javaClass.classLoader, arrayOf(MacroAppBridge::class.java)) { _, call, _ ->
            error("${call.name} was asked for")
        } as MacroAppBridge

    @Before
    fun setMain() = Dispatchers.setMain(idle)

    @After
    fun resetMain() = Dispatchers.resetMain()

    @Test
    fun aSecondTapOpensNoSecondPage() {
        tabs.open(CheckInsKey, from = PlanKey)
        tabs.open(CheckInsKey, from = PlanKey)
        assertEquals(listOf(PlanKey, CheckInsKey), plan.toList())
    }

    @Test
    fun aSecondTapLeavesNoSecondPage() {
        plan.add(CheckInsKey)
        // Another over it, to have one that a second tap could take besides the tab's own, which is never left.
        plan.add(LogKey)
        tabs.close(LogKey)
        tabs.close(LogKey)
        assertEquals(listOf(PlanKey, CheckInsKey), plan.toList())
        tabs.close(CheckInsKey)
        tabs.close(PlanKey)
        assertEquals(listOf<NavKey>(PlanKey), plan.toList())
    }

    /** From Today and from Progress at once: today the bar goes while a page is open, but not once the tabs stand at the side. */
    @Test
    fun yourShapeIsOpenOnTwoTabsAndBackClosesItsOwn() {
        val (onToday, onProgress) = ShapeKey(MacroTab.TODAY) to ShapeKey(MacroTab.PROGRESS)
        tabs.choose(MacroTab.TODAY)
        repeat(2) { tabs.open(onToday, from = TodayKey) }
        assertEquals("A double tap opens one", listOf(TodayKey, onToday), today.toList())
        tabs.choose(MacroTab.PROGRESS)
        tabs.open(onProgress, from = ProgressKey)
        assertTrue(tabs.isOnTop(onProgress))
        assertFalse("It's on the other tab", tabs.isOnTop(onToday))
        // What a page keeps, its place and its ViewModel, goes by its key's text for the whole activity.
        assertNotEquals(onToday.toString(), onProgress.toString())
        tabs.back()
        assertFalse("It's closed", tabs.isOnTop(onProgress))
        assertEquals(listOf<NavKey>(ProgressKey), progress.toList())
        assertEquals("Open there still", listOf(TodayKey, onToday), today.toList())
        tabs.choose(MacroTab.TODAY)
        tabs.close(onProgress)
        assertTrue("The other's button leaves it", tabs.isOnTop(onToday))
        tabs.close(onToday)
        assertEquals(listOf<NavKey>(TodayKey), today.toList())
    }

    /** The Weight tile's way there: the page goes to the card once that's laid out, and says so. */
    @Test
    fun theWeightIsShownOnProgressOnce() {
        tabs.showWeight()
        assertEquals(MacroTab.PROGRESS, tabs.shown)
        assertTrue(tabs.goesToWeight)
        tabs.wentToWeight()
        assertFalse(tabs.goesToWeight)
        tabs.showWeight()
        assertTrue("With the tab there already", tabs.goesToWeight)
        assertEquals(MacroTab.PROGRESS, tabs.shown)
    }

    /** A page that's opened over Progress would hide the card. */
    @Test
    fun theWeightIsUnderNoOtherPage() {
        progress.add(CheckInsKey)
        tabs.showWeight()
        assertEquals(listOf<NavKey>(ProgressKey), progress.toList())
    }

    /** Whoever goes on before the card is there finds Progress as it was left, whenever that is. */
    @Test
    fun aTapOnATabTakesTheWishForTheWeightBack() {
        val ways =
            mapOf<String, () -> Unit>(
                "another tab" to { tabs.choose(MacroTab.PLAN) },
                "the tab itself" to { tabs.choose(MacroTab.PROGRESS) },
                "Back" to { tabs.back() },
            )
        for ((way, go) in ways) {
            tabs.showWeight()
            go()
            assertFalse(way, tabs.goesToWeight)
        }
    }

    /** It's covered, so its button can't have been tapped. */
    @Test
    fun aPageThatIsCoveredIsNotLeft() {
        tabs.open(CheckInsKey, from = PlanKey)
        tabs.open(TodayKey, from = PlanKey)
        tabs.close(PlanKey)
        assertEquals(listOf(PlanKey, CheckInsKey), plan.toList())
    }
}
