package dev.svindland.stadig.lift.shared

/** A tap on Plan or an exercise's page with nothing said yet: each takes the fields it needs. */
internal val NO_PLAN_ANSWER =
    PlanAnswer(
        action = "",
        mesocycleID = null,
        dayID = null,
        slotID = null,
        exerciseID = null,
        periodID = null,
        on = null,
    )

/** What an answer is about, which is all of it but what it says of that: the page it was tapped on doesn't matter. */
internal val PlanAnswer.about: PlanAnswer
    get() =
        when (action) {
            "prioritise" -> copy(on = null)
            "swap" -> copy(exerciseID = null)
            "allowBack" -> copy(action = "setAside")
            "allow" -> copy(action = "ruleOut")
            else -> this
        }
