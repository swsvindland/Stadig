package dev.svindland.stadig.sharing

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** What each app serves, and to whom. */
class ServedPathsTest {
    /** By the file Swift writes of `SharedExchange.served(by:)`: a path only one side knows is a file that never arrives. */
    @Test
    fun eachAppServesWhatItWrites() {
        assertEquals(contract("liftTrack"), Family.lift.served)
        assertEquals(contract("macroTrack"), Family.macro.served)
    }

    /** One app's list in `Contract/shared-files.json`, a list of plain names: this module has nothing that reads JSON. */
    private fun contract(app: String): List<String> {
        val file =
            checkNotNull(
                javaClass.getResource("/shared-files.json"),
            ) { "Contract/shared-files.json isn't in the tests' resources" }
        val list = checkNotNull(Regex("\"$app\"\\s*:\\s*\\[([^]]*)]").find(file.readText())) { "No list for $app" }
        return Regex("\"([^\"]+)\"").findAll(list.groupValues[1]).map { it.groupValues[1].replace("\\/", "/") }.toList()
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
