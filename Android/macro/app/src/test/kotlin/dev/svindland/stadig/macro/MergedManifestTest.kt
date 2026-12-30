package dev.svindland.stadig.macro

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/**
 * Who can reach Stadig Macro's files, by the manifest its release build ships (MergedManifest.kt in build-logic): a line in
 * any module's manifest, a library's included, could open them to every app on the phone. And that a split screen takes the app.
 */
class MergedManifestTest {
    private val manifest =
        DocumentBuilderFactory
            .newInstance()
            .apply { isNamespaceAware = true }
            .newDocumentBuilder()
            .parse(File(checkNotNull(System.getProperty("stadig.mergedManifest"))))
            .documentElement

    private fun all(tag: String): List<Element> =
        manifest.getElementsByTagName(tag).let { found -> List(found.length) { found.item(it) as Element } }

    private fun Element.android(name: String): String? =
        getAttributeNodeNS("http://schemas.android.com/apk/res/android", name)?.value

    /** What another app can start. Only "false" keeps one shut: left out or a resource's, it can be open. */
    @Test
    fun whatIsOpenToOthersIsNamedHere() {
        val open =
            listOf("activity", "activity-alias", "service", "receiver", "provider")
                .flatMap(::all)
                .filter { it.android("exported") != "false" }
        val names = open.map { it.android("name") }
        assertEquals(listOf("dev.svindland.stadig.macro.MainActivity", PROFILES, PROVIDER), names)
        // androidx's, for adb to set the app's profile up by: nobody else has what it asks for.
        assertEquals("android.permission.DUMP", open.single { it.android("name") == PROFILES }.android("permission"))
    }

    @Test
    fun theProviderAsksForThePermission() {
        val provider = all("provider").single { it.android("name") == PROVIDER }
        assertEquals("true", provider.android("exported"))
        // Shut off by a line of another module's, it would serve nobody, and nothing else here would say so.
        assertEquals(null, provider.android("enabled"))
        assertEquals("dev.svindland.stadig.macro.shared", provider.android("authorities"))
        // For reading and for writing: with no permission for writing, any app could start this one's process by it.
        assertEquals(OWN, provider.android("permission"))
        assertEquals(null, provider.android("readPermission"))
        assertEquals(null, provider.android("writePermission"))
        assertEquals("false", provider.android("grantUriPermissions"))
        assertEquals("No path has a way in of its own", 0, provider.getElementsByTagName("*").length)
    }

    /** The other's is only asked for: defined here too, it would stop the two installing side by side with two keys. */
    @Test
    fun thePermissionIsSignatureOnlyAndDefinedOnce() {
        val shared = all("permission").filter { it.android("name").orEmpty().endsWith("READ_SHARED") }
        assertEquals(listOf(OWN), shared.map { it.android("name") })
        assertEquals("signature", shared.single().android("protectionLevel"))
        assertEquals(
            listOf(OTHERS),
            all("uses-permission").map { it.android("name").orEmpty() }.filter { it.endsWith("READ_SHARED") },
        )
    }

    /** Without it Android 11 and later say the other app isn't there. */
    @Test
    fun stadigLiftIsNamedToBeSeen() {
        val seen = all("queries").flatMap { queries -> all("package").filter { it.parentNode === queries } }
        assertEquals(listOf("dev.svindland.stadig.lift"), seen.map { it.android("name") })
    }

    /** Each is asked of somebody or read by them in the store, so a library's line can't add one unseen. */
    @Test
    fun whatTheAppAsksForIsNamedHere() {
        assertEquals(
            listOf(
                "android.permission.POST_NOTIFICATIONS",
                "android.permission.RECEIVE_BOOT_COMPLETED",
                "android.permission.SCHEDULE_EXACT_ALARM",
                OTHERS,
                OWN_RECEIVERS,
            ),
            all("uses-permission").map { it.android("name").orEmpty() }.sorted(),
        )
    }

    /**
     * What Android tells a reminder's alarm of. An alarm that an older version set comes to the receiver by its name, so neither is called
     * anything else.
     */
    @Test
    fun theRemindersComeBackAfterARestart() {
        val receivers =
            all(
                "receiver",
            ).filter { it.android("name").orEmpty().startsWith("dev.svindland.stadig.macro.") }
        assertEquals(
            mapOf(
                "dev.svindland.stadig.macro.outside.ReminderReceiver" to emptyList(),
                "dev.svindland.stadig.macro.outside.MacroAlertsReceiver" to
                    listOf(
                        "android.intent.action.BOOT_COMPLETED",
                        "android.intent.action.MY_PACKAGE_REPLACED",
                        "android.intent.action.TIME_SET",
                        "android.intent.action.TIMEZONE_CHANGED",
                        "android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED",
                    ),
            ),
            receivers.associate { receiver ->
                val actions = receiver.getElementsByTagName("action")
                receiver.android("name") to List(actions.length) { (actions.item(it) as Element).android("name") }
            },
        )
    }

    /** A tap on a reminder is told to the app that's open. Another of it over the first would have its own page, and the same records. */
    @Test
    fun thereIsOneOfTheApp() {
        val main = all("activity").single { it.android("name") == "dev.svindland.stadig.macro.MainActivity" }
        // singleTop, as the merged manifest has it.
        assertTrue(main.android("launchMode"), main.android("launchMode") in listOf("1", "singleTop"))
    }

    /** All that lays the page out another way. Made again for one of these, the app would lose the phone's keyboard. */
    @Test
    fun anotherScreenDoesntMakeTheAppAgain() {
        val main = all("activity").single { it.android("name") == "dev.svindland.stadig.macro.MainActivity" }
        val size = "screenSize|smallestScreenSize|screenLayout|orientation"
        assertEquals("$size|touchscreen|colorMode|keyboard|keyboardHidden|navigation", main.android("configChanges"))
    }

    /**
     * Phones with Android 12 to 16 may keep an app out of a split screen for the least size it names: one over three tenths of the screen's
     * height upright, or half its width on its side.
     */
    @Test
    fun theWindowHasNoLeastSize() {
        val layout = all("layout").single()
        assertEquals("1240dp", layout.android("defaultWidth"))
        assertEquals("820dp", layout.android("defaultHeight"))
        assertEquals(null, layout.android("minWidth"))
        assertEquals(null, layout.android("minHeight"))
    }

    private companion object {
        const val PROVIDER = "dev.svindland.stadig.sharing.SharedFilesProvider"
        const val PROFILES = "androidx.profileinstaller.ProfileInstallReceiver"
        const val OWN = "dev.svindland.stadig.macro.permission.READ_SHARED"

        /** androidx.core's, for receivers that only the app itself can reach. */
        const val OWN_RECEIVERS = "dev.svindland.stadig.macro.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION"
        const val OTHERS = "dev.svindland.stadig.lift.permission.READ_SHARED"
    }
}
