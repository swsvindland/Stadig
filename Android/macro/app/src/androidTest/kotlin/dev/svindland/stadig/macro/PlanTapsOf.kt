package dev.svindland.stadig.macro

import dev.svindland.stadig.macro.plan.PlanTaps
import dev.svindland.stadig.macro.shared.MacroChangingPlan
import dev.svindland.stadig.macro.shared.MacroOffer

/** Plan's buttons for a test that has the page by itself: each does nothing but what the test gives it. */
fun taps(
    retry: () -> Unit = {},
    start: (MacroOffer) -> Unit = {},
    choose: (offer: String) -> Unit = {},
    replan: () -> Unit = {},
    change: (MacroChangingPlan) -> Unit = {},
    setTargets: () -> Unit = {},
    usePlansTargets: () -> Unit = {},
    openCheckIns: () -> Unit = {},
    setFinishLine: () -> Unit = {},
    openLife: (id: String) -> Unit = {},
    startLife: (choice: String) -> Unit = {},
) = PlanTaps(
    retry,
    start,
    choose,
    replan,
    change,
    setTargets,
    usePlansTargets,
    openCheckIns,
    setFinishLine,
    openLife,
    startLife,
)
