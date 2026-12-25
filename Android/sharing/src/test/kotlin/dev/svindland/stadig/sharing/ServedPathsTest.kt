package dev.svindland.stadig.sharing

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** What each app serves, and to whom. */
class ServedPathsTest {
    /** As `SharedExchange.served(by:)` has them: a path only one side knows is a file that never arrives. */
    @Test
    fun eachAppServesWhatItWrites() {
        assertEquals(
            listOf(
                "core/profile.json",
                "core/life-modes.json",
                "core/calendar.json",
                "apps/liftTrack/summary.json",
                "apps/liftTrack/scores.json",
            ),
            Family.lift.served,
        )
        assertEquals(
            listOf(
                "core/profile.json",
                "core/life-modes.json",
                "apps/macroTrack/nutrition.json",
                "apps/macroTrack/summary.json",
                "apps/macroTrack/scores.json",
            ),
            Family.macro.served,
        )
    }

    /** The manifests make both from the application id, so a name off by a letter would find nobody. */
    @Test
    fun theAuthorityIsTheAppsOwn() {
        for (app in listOf(Family.lift, Family.macro)) assertEquals("${app.applicationId}.shared", app.authority)
    }

    /** The Drive check's build and a test's own package are signed as the apps are, and are neither. */
    @Test
    fun eachReadsTheOtherAndNobodyElseReadsAnyone() {
        assertEquals(Family.macro, Family.otherThan("dev.svindland.stadig.lift"))
        assertEquals(Family.lift, Family.otherThan("dev.svindland.stadig.macro"))
        for (stranger in listOf("dev.svindland.stadig.lift.drivecheck", "dev.svindland.stadig", "")) {
            assertNull(Family.otherThan(stranger), stranger)
        }
    }
}
