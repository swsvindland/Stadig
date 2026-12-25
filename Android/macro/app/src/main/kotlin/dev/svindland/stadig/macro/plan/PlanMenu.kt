package dev.svindland.stadig.macro.plan

import androidx.compose.foundation.layout.Box
import androidx.compose.material3.DropdownMenu
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import dev.svindland.stadig.design.CoversThePage
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.MenuItem
import dev.svindland.stadig.design.RoundButton
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.composer.ScrollsByItself
import dev.svindland.stadig.design.R as DesignR

/** What can be done to the plan as a whole, beside the page's title. */
@Composable
internal fun PlanMenu(
    onReplan: () -> Unit,
    modifier: Modifier = Modifier,
) {
    var open by remember { mutableStateOf(false) }
    Box(modifier) {
        RoundButton(
            DesignR.drawable.ic_more,
            description = stringResource(R.string.plan_menu),
            tag = "plan.menu",
            onClick = { open = true },
        )
        if (open) CoversThePage()
        ScrollsByItself {
            DropdownMenu(expanded = open, onDismissRequest = { open = false }, containerColor = Ink.surface.resolve()) {
                MenuItem(R.string.plan_replan, "plan.replan") {
                    open = false
                    onReplan()
                }
            }
        }
    }
}
