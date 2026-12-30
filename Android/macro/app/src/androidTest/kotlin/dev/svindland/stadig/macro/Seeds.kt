package dev.svindland.stadig.macro

import dev.svindland.stadig.macro.shared.MacroDebugSeed

/** A debug launch that asks for nothing, for a test to `copy` with what it does. */
val NO_SEED =
    MacroDebugSeed(
        sample = false,
        plan = false,
        today = false,
        ownTargets = false,
        imperial = false,
        processed = false,
        emptyYesterday = false,
        noMeals = false,
        upcoming = false,
        ownFoods = false,
        checkIn = false,
        managedCut = false,
        cutDecision = false,
        finishLine = false,
        goalsChanged = false,
        planCheck = false,
        trip = false,
        phase = null,
        supplements = false,
        overLimit = false,
        mealTiming = false,
        fast = false,
        reminders = false,
        remindersAt = null,
        longHistoryYears = null,
    )
