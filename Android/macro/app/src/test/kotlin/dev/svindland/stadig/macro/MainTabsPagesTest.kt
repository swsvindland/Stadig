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
    private val tabs by lazy {
        val stacks = MacroTab.entries.associateWith { if (it == MacroTab.PLAN) plan else NavBackStack(it.root) }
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

    /** It's covered, so its button can't have been tapped. */
    @Test
    fun aPageThatIsCoveredIsNotLeft() {
        tabs.open(CheckInsKey, from = PlanKey)
        tabs.open(TodayKey, from = PlanKey)
        tabs.close(PlanKey)
        assertEquals(listOf(PlanKey, CheckInsKey), plan.toList())
    }
}
