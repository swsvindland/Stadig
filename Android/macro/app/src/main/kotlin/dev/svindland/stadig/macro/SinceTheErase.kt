package dev.svindland.stadig.macro

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.CreationExtras
import androidx.lifecycle.viewmodel.compose.viewModel
import dev.svindland.stadig.macro.shared.MacroAppModel

/**
 * The activity's [VM], and another one once a debug build has erased everything ([MacroAppModel.epoch]). The activity keeps every
 * ViewModel it has made: a setup that has finished takes no tap again, and a sheet has what the person before typed in it. [name] is its
 * key there, for two of a kind.
 */
@Composable
internal inline fun <reified VM : ViewModel> MacroAppModel.sinceTheErase(
    name: String? = null,
    noinline make: CreationExtras.() -> VM,
): VM {
    val epoch by epoch.collectAsStateWithLifecycle()
    return viewModel(key = if (epoch == 0) name else "${name ?: VM::class.java.name} $epoch", initializer = make)
}
