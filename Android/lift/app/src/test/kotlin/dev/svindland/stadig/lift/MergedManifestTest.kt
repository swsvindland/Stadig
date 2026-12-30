package dev.svindland.stadig.lift

import dev.svindland.stadig.lift.health.LiftHealth
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/**
 * Who can reach Stadig Lift's files, by the manifest its release build ships (MergedManifest.kt in build-logic): a line in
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
        assertEquals(
            setOf("dev.svindland.stadig.lift.MainActivity", REASONS, PROVIDER, HEALTH) + ASKING.keys,
            names.toSet(),
        )
        assertEquals(names.size, names.toSet().size)
        // androidx's, each for one who alone has what it asks for: adb, or Android itself.
        for ((name, permission) in ASKING) {
            assertEquals(
                name,
                "android.permission.$permission",
                open.single { it.android("name") == name }.android("permission"),
            )
        }
    }

    /** Else a tap on the notification or the widget opens a second app over the one that's open. The other two pages need a task of their own. */
    @Test
    fun aTapOutsideTheAppComesToTheOneThatsOpen() {
        val activities = all("activity").associateBy { it.android("name")?.substringAfterLast('.') }
        // As a name or as what the merger makes of it.
        assertTrue(activities.getValue("MainActivity").android("launchMode") in listOf("singleTop", "1"))
        for (alone in listOf("ShortcutActivity", "HealthReasonsActivity")) {
            assertEquals(alone, "", activities.getValue(alone).android("taskAffinity"))
        }
        val shortcuts = all("meta-data").single { it.android("name") == "android.app.shortcuts" }
        assertTrue(shortcuts.parentNode === activities.getValue("MainActivity"))
    }

    @Test
    fun theProviderAsksForThePermission() {
        val provider = all("provider").single { it.android("name") == PROVIDER }
        assertEquals("true", provider.android("exported"))
        // Shut off by a line of another module's, it would serve nobody, and nothing else here would say so.
        assertEquals(null, provider.android("enabled"))
        assertEquals("dev.svindland.stadig.lift.shared", provider.android("authorities"))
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

    /** A Live Update needs its permission, which Android gives without a question. Without it the session's notification is a plain one. */
    @Test
    fun theSessionsNotificationMayBeALiveUpdate() {
        val asked = all("uses-permission").map { it.android("name") }
        assertEquals(1, asked.count { it == "android.permission.POST_PROMOTED_NOTIFICATIONS" })
    }

    /**
     * All it asks for, by name: a library's manifest brings what it likes, and Android grants most of it without a word. The network isn't among
     * them. Work that waits for one (a constraint of WorkManager's) would need ACCESS_NETWORK_STATE back, which the app's manifest takes out.
     */
    @Test
    fun whatItAsksForIsNamedHere() {
        assertEquals(
            listOf(
                "android.permission.FOREGROUND_SERVICE",
                "android.permission.FOREGROUND_SERVICE_HEALTH",
                "android.permission.HIGH_SAMPLING_RATE_SENSORS",
                "android.permission.POST_NOTIFICATIONS",
                "android.permission.POST_PROMOTED_NOTIFICATIONS",
                "android.permission.RECEIVE_BOOT_COMPLETED",
                "android.permission.SCHEDULE_EXACT_ALARM",
                // WorkManager's, which a widget is drawn in.
                "android.permission.WAKE_LOCK",
                // Ten kinds to read and two to save. None to read with the app closed, nor what's older than Health Connect gives by itself.
                "android.permission.health.READ_BODY_FAT",
                "android.permission.health.READ_DISTANCE",
                "android.permission.health.READ_EXERCISE",
                "android.permission.health.READ_HEART_RATE",
                "android.permission.health.READ_HEART_RATE_VARIABILITY",
                "android.permission.health.READ_RESTING_HEART_RATE",
                "android.permission.health.READ_SLEEP",
                "android.permission.health.READ_STEPS",
                "android.permission.health.READ_VO2_MAX",
                "android.permission.health.READ_WEIGHT",
                "android.permission.health.WRITE_BODY_FAT",
                "android.permission.health.WRITE_EXERCISE",
                // androidx's, for receivers of the app's own.
                "dev.svindland.stadig.lift.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION",
                OTHERS,
            ),
            all("uses-permission").map { it.android("name").orEmpty() }.sorted(),
        )
        assertEquals("And none for some versions of Android alone", 0, all("uses-permission-sdk-23").size)
    }

    /** The process is started for a rest's alarm and for a shared file too, which have no use for WorkManager and its database. */
    @Test
    fun workManagerDoesntStartWithTheApp() {
        val starter = all("provider").single { it.android("name") == "androidx.startup.InitializationProvider" }
        val started = all("meta-data").filter { it.parentNode === starter }.map { it.android("name").orEmpty() }
        assertTrue("The others do: $started", "androidx.lifecycle.ProcessLifecycleInitializer" in started)
        assertEquals(emptyList<String>(), started.filter { "WorkManager" in it })
    }

    /** The one service there is, of the one type that Play is to be told the reason for, with what Android asks of that type. */
    @Test
    fun theSessionsServiceIsForHealth() {
        val foreground = all("service").filter { it.android("foregroundServiceType") != null }
        assertEquals(listOf("dev.svindland.stadig.lift.session.SessionService"), foreground.map { it.android("name") })
        assertEquals("health", foreground.single().android("foregroundServiceType"))
        val asked = all("uses-permission").map { it.android("name").orEmpty() }
        assertEquals(
            listOf("FOREGROUND_SERVICE", "FOREGROUND_SERVICE_HEALTH", "HIGH_SAMPLING_RATE_SENSORS"),
            asked.filter { "FOREGROUND" in it || "SENSORS" in it }.map { it.substringAfterLast('.') }.sorted(),
        )
    }

    /** Android sends them to nobody who hasn't asked for them by name, and a restart is told only with the permission. */
    @Test
    fun aRestartAndAnUpdateAreToldOf() {
        val told = all("receiver").single { it.android("name") == "dev.svindland.stadig.lift.LiftAlertsReceiver" }
        val actions = all("action").filter { it.parentNode.parentNode === told }.map { it.android("name") }
        assertEquals(
            listOf("android.intent.action.BOOT_COMPLETED", "android.intent.action.MY_PACKAGE_REPLACED"),
            actions,
        )
        val asked = all("uses-permission").map { it.android("name") }
        assertTrue("android.permission.RECEIVE_BOOT_COMPLETED" in asked)
    }

    /** The clock's, the zone's and the language's, for the widget: Android sends the three to a receiver that's named for them here. */
    @Test
    fun aNewClockAndAnotherLanguageAreToldOf() {
        val told =
            all("receiver").single {
                it.android("name") ==
                    "dev.svindland.stadig.lift.widget.NextSessionRefreshReceiver"
            }
        val actions = all("action").filter { it.parentNode.parentNode === told }.map { it.android("name") }
        assertEquals(
            listOf("TIME_SET", "TIMEZONE_CHANGED", "LOCALE_CHANGED").map { "android.intent.action.$it" },
            actions,
        )
    }

    /** Without it Android 11 and later say the other app isn't there, and up to Android 13 that Health Connect isn't. */
    @Test
    fun stadigMacroAndHealthConnectAreNamedToBeSeen() {
        val seen = all("queries").flatMap { queries -> all("package").filter { it.parentNode === queries } }
        assertEquals(
            setOf("dev.svindland.stadig.macro", "com.google.android.apps.healthdata"),
            seen.map { it.android("name") }.toSet(),
        )
    }

    /** All that lays the page out another way. Made again for one of these, the app would lose the phone's keyboard. */
    @Test
    fun anotherScreenDoesntMakeTheAppAgain() {
        val main = all("activity").single { it.android("name") == "dev.svindland.stadig.lift.MainActivity" }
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

    /** Health Connect gives an app nothing without a page that says what for, at the one address up to Android 13 and at the other from 14. */
    @Test
    fun healthConnectFindsThePageThatSaysWhatFor() {
        fun addresses(of: Element) =
            listOf(
                "action",
                "category",
            ).flatMap(::all).filter { it.parentNode.parentNode === of }.map { it.android("name") }
        val page = all("activity").single { it.android("name") == REASONS }
        assertEquals(listOf("androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE"), addresses(page))
        val from14 = all("activity-alias").single { it.android("targetActivity") == REASONS }
        assertEquals(
            listOf("android.intent.action.VIEW_PERMISSION_USAGE", "android.intent.category.HEALTH_PERMISSIONS"),
            addresses(from14),
        )
    }

    /** A kind that's asked for and isn't in the manifest is left off Health Connect's sheet without a word. */
    @Test
    fun healthConnectsSheetAsksForWhatTheManifestHas() {
        val named = all("uses-permission").map { it.android("name").orEmpty() }.filter { ".permission.health." in it }
        assertEquals(LiftHealth.KINDS.map { it.permission }.sorted(), named.sorted())
    }

    private companion object {
        const val PROVIDER = "dev.svindland.stadig.sharing.SharedFilesProvider"

        /** Words alone, the same for everybody. */
        const val REASONS = "dev.svindland.stadig.lift.health.HealthReasonsActivity"

        /** The library's: Health Connect's app, up to Android 13, asks it whether this one is on screen. It hands out nothing of the person's. */
        const val HEALTH = "androidx.health.platform.client.impl.sdkservice.HealthDataSdkService"
        val ASKING =
            mapOf(
                // Sets the app's profile up.
                "androidx.profileinstaller.ProfileInstallReceiver" to "DUMP",
                // The way to that page from Android 14.
                "dev.svindland.stadig.lift.health.HealthReasonsFrom14" to "START_VIEW_PERMISSION_USAGE",
                // Glance's, for a widget's lists, and WorkManager's, which a widget is drawn in.
                "androidx.glance.appwidget.GlanceRemoteViewsService" to "BIND_REMOTEVIEWS",
                "androidx.core.widget.RemoteViewsCompatService" to "BIND_REMOTEVIEWS",
                "androidx.work.impl.background.systemjob.SystemJobService" to "BIND_JOB_SERVICE",
                "androidx.work.impl.diagnostics.DiagnosticsReceiver" to "DUMP",
            )
        const val OWN = "dev.svindland.stadig.lift.permission.READ_SHARED"
        const val OTHERS = "dev.svindland.stadig.macro.permission.READ_SHARED"
    }
}
