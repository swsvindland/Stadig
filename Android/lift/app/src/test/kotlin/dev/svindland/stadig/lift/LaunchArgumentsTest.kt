package dev.svindland.stadig.lift

import dev.svindland.stadig.lift.shared.DebugSession
import dev.svindland.stadig.lift.shared.TodaySheet
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LaunchArgumentsTest {
    @Test
    fun debugReadsIOSNames() {
        val parsed = LaunchArguments.parse(listOf("-inMemoryStore", "-onboardingStep", "goals"), debug = true)
        assertTrue(parsed.inMemoryStore)
        assertEquals("goals", parsed.onboardingStep)
        assertFalse(parsed.skipOnboarding)
        assertFalse(parsed.startSession)
        assertNull(parsed.sessionAt)
    }

    @Test
    fun debugReadsAndroidsOwnNames() {
        val parsed = LaunchArguments.parse(listOf("-skipOnboarding"), debug = true)
        assertTrue(parsed.skipOnboarding)
        assertFalse(parsed.inMemoryStore)
    }

    @Test
    fun sessionArgumentsReadIOSNames() {
        val parsed = LaunchArguments.parse(listOf("-startSession", "-sessionAt", "rest", "-gymSauna"), debug = true)
        assertTrue(parsed.startSession)
        assertEquals("rest", parsed.sessionAt)
        assertTrue(parsed.gymSauna)
        assertNull(parsed.sessionSheet)
        assertEquals("swap", LaunchArguments.parse(listOf("-sessionSheet", "swap"), debug = true).sessionSheet)
    }

    @Test
    fun todaysArgumentsReadIOSNames() {
        val parsed =
            LaunchArguments.parse(
                listOf(
                    "-seedSampleData",
                    "-forgotClass",
                    "-askRecovery",
                    "-sheet",
                    "checkIn",
                    "-todayPage",
                    "assessment",
                ),
                debug = true,
            )
        assertTrue(parsed.seedSampleData)
        assertTrue(parsed.forgotClass)
        assertTrue(parsed.askRecovery)
        assertEquals("checkIn", parsed.sheet)
        assertEquals("assessment", parsed.todayPage)
        assertEquals("injury", LaunchArguments.parse(listOf("-lifeMode", "injury"), debug = true).lifeMode)
        val none = LaunchArguments.parse(listOf("-sheet", "-todayPage", "-lifeMode"), debug = true)
        assertEquals(LaunchArguments.NONE, none)
    }

    /** `-sheet` and `-lifeMode` open one of Today's sheets; the others iOS has a name for wait for theirs. */
    @Test
    fun theSheetToOpenOverToday() {
        fun sheet(vararg args: String) = LaunchArguments.parse(args.toList(), debug = true).todaySheet
        assertEquals(TodaySheet.CheckIn, sheet("-sheet", "checkIn"))
        assertEquals(TodaySheet.LogActivity(declaredID = null, week = null), sheet("-sheet", "logActivity"))
        assertNull(sheet("-sheet", "measurements"))
        for (kind in listOf("vacation", "crunch", "injury", "illness")) {
            assertEquals(TodaySheet.LifeMode(periodID = null, choice = kind), sheet("-lifeMode", kind))
        }
        assertNull(sheet("-lifeMode", "holiday"))
        assertNull(sheet("-startSession"))
    }

    /** Any one of them moves the app before the first screen; a launch with none of them asks Swift for nothing. */
    @Test
    fun whatMovesTheAppBeforeItOpens() {
        fun session(vararg args: String) = LaunchArguments.parse(args.toList(), debug = true).debugSession
        val nothing =
            DebugSession(
                seedSampleData = false,
                outOfStep = false,
                strengthBlock = false,
                forgotClass = false,
                askRecovery = false,
                startSession = false,
                sessionAt = null,
                gymSauna = false,
            )
        assertEquals(nothing.copy(seedSampleData = true), session("-seedSampleData"))
        assertEquals(nothing.copy(outOfStep = true), session("-outOfStep"))
        assertEquals(nothing.copy(strengthBlock = true), session("-strengthBlock"))
        assertEquals(nothing.copy(forgotClass = true), session("-forgotClass"))
        assertEquals(nothing.copy(askRecovery = true), session("-askRecovery"))
        assertEquals(nothing.copy(startSession = true), session("-startSession"))
        assertEquals(nothing.copy(sessionAt = "rest"), session("-sessionAt", "rest"))
        assertEquals(nothing.copy(gymSauna = true), session("-gymSauna"))
        assertNull(session("-inMemoryStore", "-skipOnboarding", "-sheet", "checkIn"))
    }

    /** The sample lifter is set up already, and fresh answers over them would be somebody else's. */
    @Test
    fun theSampleLifterSkipsNothing() {
        fun skips(vararg args: String) = LaunchArguments.parse(args.toList(), debug = true).skipsOnboarding
        assertTrue(skips("-skipOnboarding"))
        assertFalse(skips("-skipOnboarding", "-seedSampleData"))
        assertFalse(skips("-seedSampleData"))
    }

    @Test
    fun theLookIsTheExercisesPlace() {
        assertEquals(3, LaunchArguments.parse(listOf("-sessionLook", "3"), debug = true).sessionLook)
        // Not a place in the session: nothing is opened.
        assertNull(LaunchArguments.parse(listOf("-sessionLook", "bench"), debug = true).sessionLook)
        assertNull(LaunchArguments.parse(listOf("-startSession"), debug = true).sessionLook)
        assertNull(LaunchArguments.parse(listOf("-sessionLook", "3"), debug = false).sessionLook)
    }

    @Test
    fun theLocaleIsTheTagAfterIt() {
        assertEquals("nb-NO", LaunchArguments.parse(listOf("-locale", "nb-NO"), debug = true).locale)
        assertNull(LaunchArguments.parse(listOf("-startSession"), debug = true).locale)
        assertNull(LaunchArguments.parse(listOf("-locale", "nb-NO"), debug = false).locale)
    }

    @Test
    fun uiTestingIsInMemory() {
        val parsed = LaunchArguments.parse(listOf("-uiTesting"), debug = true)
        assertTrue(parsed.uiTesting)
        assertTrue(parsed.inMemoryStore)
    }

    @Test
    fun sampleSessionIsGone() {
        // An argument no one reads any more is left out, as every unknown one is.
        val parsed = LaunchArguments.parse(listOf("-sampleSession"), debug = true)
        assertEquals(LaunchArguments.NONE, parsed)
    }

    @Test
    fun aPointWithNoValueIsIgnored() {
        assertNull(LaunchArguments.parse(listOf("-sessionAt"), debug = true).sessionAt)
        assertNull(LaunchArguments.parse(listOf("-sessionAt", "-startSession"), debug = true).sessionAt)
    }

    @Test
    fun releaseReadsNothing() {
        val args =
            listOf("-inMemoryStore", "-onboardingStep", "goals", "-skipOnboarding", "-startSession", "-uiTesting") +
                listOf("-seedSampleData", "-forgotClass", "-askRecovery") +
                listOf("-sheet", "checkIn", "-todayPage", "assessment", "-lifeMode", "injury")
        val parsed = LaunchArguments.parse(args, debug = false)
        assertEquals(LaunchArguments.NONE, parsed)
        assertNull(parsed.debugSession)
        assertNull(parsed.todaySheet)
    }

    @Test
    fun aStepWithNoValueIsIgnored() {
        assertNull(LaunchArguments.parse(listOf("-onboardingStep"), debug = true).onboardingStep)
        // Another flag in the value's place isn't a step either.
        val parsed = LaunchArguments.parse(listOf("-onboardingStep", "-inMemoryStore"), debug = true)
        assertNull(parsed.onboardingStep)
        assertTrue(parsed.inMemoryStore)
    }

    @Test
    fun anUnknownArgumentIsLeftOut() {
        val parsed =
            LaunchArguments.parse(
                listOf("-uiTesting", "-inMemoryStore", "-tab", "plan", "-onboardingStep", "body"),
                debug = true,
            )
        assertTrue(parsed.inMemoryStore)
        assertEquals("body", parsed.onboardingStep)
        assertFalse(parsed.skipOnboarding)
    }

    @Test
    fun noArgumentsIsNone() {
        assertEquals(LaunchArguments.NONE, LaunchArguments.parse(emptyList(), debug = true))
    }
}
