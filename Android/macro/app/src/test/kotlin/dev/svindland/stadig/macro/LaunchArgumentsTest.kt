package dev.svindland.stadig.macro

import dev.svindland.stadig.macro.shared.MacroDebugSeed
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LaunchArgumentsTest {
    private fun debug(vararg args: String) = LaunchArguments.parse(args.toList(), debug = true)

    @Test
    fun eachArgumentReadsIntoItsOwnField() {
        val none = LaunchArguments.NONE
        assertEquals(none, debug())
        assertEquals(none.copy(inMemoryStore = true), debug("-inMemoryStore"))
        assertEquals(none.copy(onboardingStep = "weight"), debug("-onboardingStep", "weight"))
        assertEquals(none.copy(skipOnboarding = true), debug("-skipOnboarding"))
        assertEquals(none.copy(locale = "nb-NO"), debug("-locale", "nb-NO"))
        assertEquals(none.copy(tab = "log"), debug("-tab", "log"))
        assertEquals(none.copy(daysAgo = 2), debug("-daysAgo", "2"))
        assertEquals(none.copy(sheet = "replan"), debug("-sheet", "replan"))
        assertEquals(none.copy(log = "quickAdd"), debug("-log", "quickAdd"))
        assertEquals(none.copy(log = "search", logHour = 15), debug("-log", "search", "-logHour", "15"))
        assertEquals(none, debug("-logHour", "24"))
        assertEquals(none.copy(catalogs = "noRoom"), debug("-catalogs", "noRoom"))
        assertEquals(none.copy(sheet = "phase", miniCutLength = true), debug("-sheet", "phase", "-miniCutLength"))
    }

    /** A reminder of a made-up person's supplements would come on this phone, days after somebody looked at a page. */
    @Test
    fun onlyThePersonsOwnLaunchTellsOutside() {
        for (own in listOf(debug(), debug("-tab", "log"), debug("-locale", "nb-NO"), LaunchArguments.NONE)) {
            assertTrue("$own", own.tellsOutside)
        }
        for (other in listOf(
            "-inMemoryStore",
            "-uiTesting",
            "-seedSampleData",
            "-skipOnboarding",
            "-seedSupplements",
            "-seedFast",
        )) {
            assertFalse(other, debug(other).tellsOutside)
            assertTrue(other, debug(other, "-reminders").tellsOutside)
            assertTrue(other, debug(other, "-remindersAt", "2").tellsOutside)
        }
        // Not a number of minutes, so nothing was asked for.
        assertFalse(debug("-uiTesting", "-remindersAt", "soon").tellsOutside)
    }

    @Test
    fun eachPartOfTheSeedReadsIntoItsOwnField() {
        val nothing =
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
        val parts =
            mapOf(
                "-seedSampleData" to nothing.copy(sample = true),
                "-seedPlan" to nothing.copy(plan = true),
                "-seedToday" to nothing.copy(today = true),
                "-seedOwnTargets" to nothing.copy(ownTargets = true),
                "-imperial" to nothing.copy(imperial = true),
                "-sampleProcessed" to nothing.copy(processed = true),
                "-sampleEmptyYesterday" to nothing.copy(emptyYesterday = true),
                "-sampleNoMeals" to nothing.copy(noMeals = true),
                "-seedUpcoming" to nothing.copy(upcoming = true),
                "-seedOwnFoods" to nothing.copy(ownFoods = true),
                "-seedCheckIn" to nothing.copy(checkIn = true),
                "-seedManagedCut" to nothing.copy(managedCut = true),
                "-seedCutDecision" to nothing.copy(cutDecision = true),
                "-seedFinishLine" to nothing.copy(finishLine = true),
                "-seedGoalsChanged" to nothing.copy(goalsChanged = true),
                "-seedPlanCheck" to nothing.copy(planCheck = true),
                "-seedTrip" to nothing.copy(trip = true),
                "-seedPhase leanBulk" to nothing.copy(phase = "leanBulk"),
                "-seedSupplements" to nothing.copy(supplements = true),
                "-seedOverLimit" to nothing.copy(overLimit = true),
                "-seedMealTiming" to nothing.copy(mealTiming = true),
                "-seedFast" to nothing.copy(fast = true),
                "-reminders" to nothing.copy(reminders = true),
                "-remindersAt 2" to nothing.copy(remindersAt = 2),
                "-seedLongHistory" to nothing.copy(longHistoryYears = 5),
            )
        for ((flag, seed) in parts) {
            assertEquals(flag, LaunchArguments.NONE.copy(seed = seed), debug(*flag.split(" ").toTypedArray()))
        }
        val all =
            MacroDebugSeed(
                sample = true,
                plan = true,
                today = true,
                ownTargets = true,
                imperial = true,
                processed = true,
                emptyYesterday = true,
                noMeals = true,
                upcoming = true,
                ownFoods = true,
                checkIn = true,
                managedCut = true,
                cutDecision = true,
                finishLine = true,
                goalsChanged = true,
                planCheck = true,
                trip = true,
                phase = "leanBulk",
                supplements = true,
                overLimit = true,
                mealTiming = true,
                fast = true,
                reminders = true,
                remindersAt = 2,
                longHistoryYears = 5,
            )
        assertEquals(all, debug(*parts.keys.flatMap { it.split(" ") }.toTypedArray()).seed)
        assertNull("Nothing to seed", debug("-inMemoryStore").seed)
    }

    /** As on iOS: the years after it, or five. */
    @Test
    fun aLongHistoryIsAsManyYearsAsItSays() {
        assertEquals(2, debug("-seedLongHistory", "2").seed?.longHistoryYears)
        assertEquals(5, debug("-seedLongHistory", "-inMemoryStore").seed?.longHistoryYears)
        assertEquals(5, debug("-seedLongHistory", "many").seed?.longHistoryYears)
        assertNull(debug("-seedSampleData").seed?.longHistoryYears)
    }

    @Test
    fun yourShapeIsAskedForByIosName() {
        assertEquals(
            LaunchArguments.NONE.copy(tab = "progress", showShape = true),
            debug("-tab", "progress", "-showShape"),
        )
    }

    @Test
    fun uiTestingIsInMemory() {
        assertEquals(LaunchArguments.NONE.copy(inMemoryStore = true), debug("-uiTesting"))
    }

    @Test
    fun severalReadTogetherInAnyOrder() {
        val parsed = debug("-locale", "en-US", "-onboardingStep", "start", "-inMemoryStore")
        assertEquals(
            LaunchArguments.NONE.copy(inMemoryStore = true, onboardingStep = "start", locale = "en-US"),
            parsed,
        )
    }

    @Test
    fun aValueLeftOutIsNoValue() {
        assertNull(debug("-onboardingStep").onboardingStep)
        val another = debug("-onboardingStep", "-inMemoryStore")
        assertNull(another.onboardingStep)
        assertEquals(true, another.inMemoryStore)
        assertNull(debug("-locale", "-uiTesting").locale)
        assertNull(debug("-seedPhase", "-seedSampleData").seed?.phase)
        assertNull(debug("-remindersAt", "-seedSampleData").seed?.remindersAt)
        assertNull(debug("-tab", "-daysAgo", "1").tab)
        assertNull(debug("-daysAgo", "-tab", "log").daysAgo)
        assertNull("Not a number of days", debug("-daysAgo", "yesterday").daysAgo)
    }

    @Test
    fun anUnknownArgumentIsLeftOut() {
        assertEquals(LaunchArguments.NONE, debug("-seedMealPlan", "weight"))
    }

    @Test
    fun releaseReadsNothing() {
        val args =
            listOf("-inMemoryStore", "-uiTesting", "-onboardingStep", "weight", "-skipOnboarding", "-locale", "nb-NO") +
                listOf("-seedSampleData", "-seedPlan", "-seedToday", "-seedOwnTargets", "-imperial") +
                listOf("-sampleProcessed", "-sampleEmptyYesterday", "-sampleNoMeals") +
                listOf("-seedUpcoming", "-seedLongHistory", "5", "-seedCheckIn", "-seedPhase", "cut", "-seedTrip") +
                listOf(
                    "-seedManagedCut",
                    "-seedCutDecision",
                    "-seedFinishLine",
                    "-seedGoalsChanged",
                    "-seedPlanCheck",
                ) +
                listOf("-reminders", "-remindersAt", "2") +
                listOf("-tab", "log", "-daysAgo", "1", "-sheet", "phase", "-miniCutLength")
        assertEquals(LaunchArguments.NONE, LaunchArguments.parse(args, debug = false))
    }
}
