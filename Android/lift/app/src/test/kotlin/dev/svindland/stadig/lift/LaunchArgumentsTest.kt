package dev.svindland.stadig.lift

import dev.svindland.stadig.lift.settings.FocusKey
import dev.svindland.stadig.lift.settings.SettingsKey
import dev.svindland.stadig.lift.settings.SourcesKey
import dev.svindland.stadig.lift.shared.DebugSession
import dev.svindland.stadig.lift.shared.ProgressRange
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

    @Test
    fun plansArgumentsReadIOSNames() {
        val parsed =
            LaunchArguments.parse(
                listOf("-tab", "plan", "-planPage", "swap", "-exercise", "barbell-bench-press") +
                    listOf("-sessionSheet", "about"),
                debug = true,
            )
        assertEquals("plan", parsed.tab)
        assertEquals("swap", parsed.planPage)
        assertEquals("barbell-bench-press", parsed.exercise)
        assertEquals("about", parsed.sessionSheet)
        val none = LaunchArguments.parse(listOf("-tab", "-planPage", "-exercise"), debug = true)
        assertEquals(LaunchArguments.NONE, none)
    }

    @Test
    fun progressArgumentsReadIOSNames() {
        fun progress(vararg args: String) = LaunchArguments.parse(listOf("-tab", "progress", *args), debug = true)
        assertEquals(ProgressRange.YEAR, progress("-progressRange", "year").progressRange)
        assertEquals(ProgressRange.MONTH, progress("-progressRange", "month").progressRange)
        assertNull("Not a range", progress("-progressRange", "week").progressRange)
        assertNull(progress("-progressRange", "-yourShape").progressRange)
        assertTrue(progress("-yourShape").yourShape)
        assertFalse(progress().yourShape)
        assertEquals(listOf(TodayKey, ProgressKey), progress().firstPages())
        assertEquals(listOf(TodayKey, ProgressKey, ShapeKey), progress("-yourShape").firstPages())
        assertEquals(listOf(TodayKey, ProgressKey, HistoryKey), progress("-history").firstPages())
        assertTrue(progress("-sessionDetail").sessionDetail)
        assertEquals("It opens from there", HistoryKey, progress("-sessionDetail").firstPages().last())
    }

    /** Settings is over Today, whichever tab was asked for, and a page of it over that. The last is the one that shows. */
    @Test
    fun settingsArgumentsReadIOSNames() {
        fun pages(vararg args: String) = LaunchArguments.parse(args.toList(), debug = true).firstPages()
        assertEquals(listOf(TodayKey, SettingsKey), pages("-openSettings"))
        assertEquals(
            listOf(TodayKey, SettingsKey, FocusKey(fromPlan = false)),
            pages("-openSettings", "-settingsPage", "focus"),
        )
        assertEquals(
            listOf(TodayKey, PlanKey, SettingsKey, SourcesKey),
            pages("-tab", "plan", "-openSettings", "-settingsPage", "sources"),
        )
        assertEquals(
            "Without Settings there's nothing for it to be over",
            listOf(TodayKey),
            pages("-settingsPage", "focus"),
        )
        assertEquals(
            "There's no such page",
            listOf(TodayKey, SettingsKey),
            pages("-openSettings", "-settingsPage", "walls"),
        )
    }

    /** iOS's names for the tabs, and the tab that reaches what this app has no tab for yet. An exercise's page opens on Plan. */
    @Test
    fun theTabToOpenOn() {
        fun parsed(vararg args: String) = LaunchArguments.parse(args.toList(), debug = true)
        val plan = listOf("plan", "program", "library")
        val progress = listOf("progress", "history")
        for (tab in plan + progress + listOf("today", "body", "settings")) {
            assertEquals(tab, tab in plan, parsed("-tab", tab).opensPlan)
            assertEquals(tab, tab in progress, parsed("-tab", tab).opensProgress)
            assertEquals(tab, tab == "body", parsed("-tab", tab).opensBody)
        }
        assertFalse(parsed("-startSession").opensPlan)
        val exercise = parsed("-tab", "progress", "-exercise", "barbell-bench-press")
        assertTrue(exercise.opensPlan)
        assertFalse(exercise.opensProgress)
    }

    @Test
    fun bodyArgumentsReadIOSNames() {
        fun body(vararg args: String) = LaunchArguments.parse(listOf("-tab", "body", *args), debug = true)
        assertEquals(listOf(TodayKey, BodyKey), body().firstPages())
        assertEquals(listOf(TodayKey, BodyKey, ProportionsKey), body("-proportions").firstPages())
        assertEquals(listOf(TodayKey, BodyKey, PhotosKey), body("-photos").firstPages())
        assertFalse(body().measures)
        assertTrue(body("-sheet", "measurements").measures)
        assertNull("It's Body's, not Today's", body("-sheet", "measurements").todaySheet)
        assertFalse(body("-exercise", "barbell-bench-press").opensBody)
    }

    /** `-sheet`'s other two names open the next block's sheet, over whichever tab it is. */
    @Test
    fun theNextBlocksSheetToOpen() {
        fun nextBlock(vararg args: String) = LaunchArguments.parse(args.toList(), debug = true).nextBlockReplans
        assertEquals(false, nextBlock("-sheet", "nextBlock"))
        assertEquals(true, nextBlock("-sheet", "replan"))
        assertNull(nextBlock("-sheet", "checkIn"))
        assertNull(nextBlock("-tab", "plan"))
        for (name in listOf("nextBlock", "replan")) {
            assertNull(LaunchArguments.parse(listOf("-sheet", name), debug = true).todaySheet)
        }
    }

    /** `-sheet` opens one of Today's sheets; the others iOS has a name for wait for theirs. */
    @Test
    fun theSheetToOpenOverToday() {
        fun sheet(vararg args: String) = LaunchArguments.parse(args.toList(), debug = true).todaySheet
        assertEquals(TodaySheet.CheckIn, sheet("-sheet", "checkIn"))
        assertEquals(TodaySheet.LogActivity(declaredID = null, week = null), sheet("-sheet", "logActivity"))
        assertNull(sheet("-sheet", "measurements"))
        assertNull(sheet("-lifeMode", "vacation"))
        assertNull(sheet("-startSession"))
    }

    /** As on iOS, over the tab whose menu starts one. */
    @Test
    fun aLifeModeOpensOverPlan() {
        fun parsed(vararg args: String) = LaunchArguments.parse(args.toList(), debug = true)
        for (kind in listOf("vacation", "crunch", "injury", "illness")) {
            val launch = parsed("-lifeMode", kind)
            assertEquals(TodaySheet.LifeMode(periodID = null, choice = kind), launch.planSheet)
            assertTrue(kind, launch.opensPlan)
        }
        val overProgress = parsed("-tab", "progress", "-lifeMode", "injury")
        assertTrue(overProgress.opensPlan)
        assertFalse(overProgress.opensProgress)
        assertNull(parsed("-lifeMode", "holiday").planSheet)
        assertFalse(parsed("-lifeMode", "holiday").opensPlan)
        assertNull(parsed("-sheet", "checkIn").planSheet)
        assertFalse(parsed("-sheet", "checkIn").opensPlan)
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
                macro = null,
                sharedProfile = false,
            )
        assertEquals(nothing.copy(seedSampleData = true), session("-seedSampleData"))
        assertEquals(nothing.copy(outOfStep = true), session("-outOfStep"))
        assertEquals(nothing.copy(strengthBlock = true), session("-strengthBlock"))
        assertEquals(nothing.copy(forgotClass = true), session("-forgotClass"))
        assertEquals(nothing.copy(askRecovery = true), session("-askRecovery"))
        assertEquals(nothing.copy(startSession = true), session("-startSession"))
        assertEquals(nothing.copy(sessionAt = "rest"), session("-sessionAt", "rest"))
        assertEquals(nothing.copy(gymSauna = true), session("-gymSauna"))
        assertEquals(nothing.copy(macro = "cut"), session("-macro", "cut"))
        assertEquals(nothing.copy(sharedProfile = true), session("-sharedProfile"))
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

    /** The notification comes with the person's own session, and with a test's only when it's asked for. */
    @Test
    fun theSessionsNotificationIsAskedFor() {
        assertEquals(false, LaunchArguments.parse(listOf("-uiTesting"), debug = true).liveNotice)
        assertEquals(true, LaunchArguments.parse(listOf("-uiTesting", "-liveNotice"), debug = true).liveNotice)
    }

    /** What's on the home screen is the person's: a launch that makes a lifter up leaves it alone, unless it's asked for. */
    @Test
    fun theWidgetIsThePersons() {
        fun feeds(vararg args: String) = LaunchArguments.parse(args.toList(), debug = true).feedsTheWidget
        assertTrue(feeds())
        assertTrue(feeds("-tab", "plan"))
        for (made in listOf("-inMemoryStore", "-uiTesting", "-seedSampleData", "-skipOnboarding")) {
            assertFalse(made, feeds(made))
            assertTrue(made, feeds(made, "-widgetFile"))
        }
        assertTrue(
            "A release has no such launch",
            LaunchArguments.parse(listOf("-inMemoryStore"), debug = false).feedsTheWidget,
        )
    }

    @Test
    fun releaseReadsNothing() {
        val args =
            listOf("-inMemoryStore", "-onboardingStep", "goals", "-skipOnboarding", "-startSession", "-uiTesting") +
                listOf("-seedSampleData", "-forgotClass", "-askRecovery") +
                listOf("-sheet", "checkIn", "-todayPage", "assessment", "-lifeMode", "injury") +
                listOf("-tab", "plan", "-planPage", "swap", "-exercise", "barbell-bench-press", "-strengthBlock") +
                listOf("-sessionSheet", "about", "-outOfStep", "-progressRange", "year", "-yourShape") +
                listOf("-history", "-sessionDetail") +
                listOf(
                    "-openSettings",
                    "-settingsPage",
                    "focus",
                    "-macro",
                    "cut",
                    "-sharedProfile",
                    "-liveNotice",
                    "-widgetFile",
                    "-health",
                    "connected",
                )
        val parsed = LaunchArguments.parse(args, debug = false)
        assertEquals(LaunchArguments.NONE, parsed)
        assertNull(parsed.debugSession)
        assertNull(parsed.todaySheet)
        assertNull(parsed.planSheet)
        assertFalse(parsed.opensPlan)
        assertNull(LaunchArguments.parse(listOf("-sheet", "replan"), debug = false).nextBlockReplans)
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
                listOf("-uiTesting", "-inMemoryStore", "-openTheGym", "now", "-onboardingStep", "body"),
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
