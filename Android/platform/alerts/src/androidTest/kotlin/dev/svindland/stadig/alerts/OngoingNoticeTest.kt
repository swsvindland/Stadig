package dev.svindland.stadig.alerts

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.os.Build
import android.service.notification.StatusBarNotification
import androidx.core.content.edit
import androidx.test.ext.junit.runners.AndroidJUnit4
import dev.svindland.stadig.alerts.DeviceSupport.context
import dev.svindland.stadig.alerts.DeviceSupport.onMain
import dev.svindland.stadig.alerts.DeviceSupport.waitUntil
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith

/** The one notification for what goes on, as Android has it. */
@RunWith(AndroidJUnit4::class)
class OngoingNoticeTest {
    private val manager = context.getSystemService(NotificationManager::class.java)
    private val notice = OngoingNotice(context, ID, CHANNEL)

    private val face =
        NoticeFace(
            about = "one",
            title = "What's up",
            text = "What it's at",
            subText = "All of it",
            shareDone = 0.45,
            countDownTo = System.currentTimeMillis() + 90_000,
            chip = null,
            publicTitle = "Something's going on",
            tap =
                PendingIntent.getBroadcast(
                    context,
                    0,
                    Intent("tap").setPackage(context.packageName),
                    PendingIntent.FLAG_IMMUTABLE,
                ),
            icon = android.R.drawable.ic_popup_reminder,
            accent = Color.RED,
        )

    @Before
    fun setUp() {
        if (Build.VERSION.SDK_INT >= 33) DeviceSupport.grant(Manifest.permission.POST_NOTIFICATIONS)
        val channel = NotificationChannel(CHANNEL, "Going on", NotificationManager.IMPORTANCE_DEFAULT)
        channel.setSound(null, null)
        manager.createNotificationChannel(channel)
        tearDown()
    }

    @After
    fun tearDown() {
        context.getSharedPreferences("dismissed_notices", Context.MODE_PRIVATE).edit(commit = true) { clear() }
        onMain { notice.take() }
        waitUntil("It's taken down") { posted() == null }
    }

    private fun posted(): StatusBarNotification? = manager.activeNotifications.singleOrNull { it.id == ID }

    private fun title() = posted()?.notification?.text(Notification.EXTRA_TITLE)

    private fun Notification.text(key: String) = extras.getCharSequence(key)?.toString()

    private fun post(face: NoticeFace): Notification {
        onMain { notice.post(face) }
        waitUntil("${face.title} is there") { title() == face.title }
        return checkNotNull(posted()).notification
    }

    /** Waits long enough for one that was posted to be there. */
    private fun assertStaysDown(why: String) {
        Thread.sleep(SETTLED)
        assertNull(why, posted())
    }

    @Test
    fun aFaceIsPostedOnceForTheSameContent() {
        post(face)
        val first = checkNotNull(posted()).postTime
        Thread.sleep(SETTLED)
        onMain { notice.post(face.copy()) }
        Thread.sleep(SETTLED)
        assertEquals("Not again", first, checkNotNull(posted()).postTime)
        post(face.copy(title = "What's next"))
        assertNotEquals("Something else is", first, checkNotNull(posted()).postTime)
        onMain { notice.take() }
        waitUntil("It's over") { posted() == null }
        post(face)
    }

    @Test
    fun itStaysAndMakesNoFuss() {
        val shown = post(face)
        assertTrue("It's ongoing", shown.flags and Notification.FLAG_ONGOING_EVENT != 0)
        assertTrue("It's heard once at most", shown.flags and Notification.FLAG_ONLY_ALERT_ONCE != 0)
        assertEquals(Notification.CATEGORY_WORKOUT, shown.category)
        assertEquals(face.tap, shown.contentIntent)
        assertEquals("What it's at", shown.text(Notification.EXTRA_TEXT))
        assertEquals(
            "All of it, however long, once it's opened",
            "What it's at",
            shown.text(Notification.EXTRA_BIG_TEXT),
        )
        assertEquals("All of it", shown.text(Notification.EXTRA_SUB_TEXT))
        assertEquals(45, shown.extras.getInt(Notification.EXTRA_PROGRESS))
        assertEquals(100, shown.extras.getInt(Notification.EXTRA_PROGRESS_MAX))
    }

    @Test
    fun theHeaderCountsDown() {
        val counting = post(face)
        assertTrue(counting.extras.getBoolean(Notification.EXTRA_SHOW_CHRONOMETER))
        assertTrue(counting.extras.getBoolean(Notification.EXTRA_CHRONOMETER_COUNT_DOWN))
        assertTrue(counting.extras.getBoolean(Notification.EXTRA_SHOW_WHEN))
        assertEquals(face.countDownTo, counting.`when`)
        val still = post(face.copy(title = "What's next", countDownTo = null))
        assertFalse(still.extras.getBoolean(Notification.EXTRA_SHOW_CHRONOMETER))
        assertFalse("Nor when it was posted", still.extras.getBoolean(Notification.EXTRA_SHOW_WHEN))
    }

    /** With the bar, the countdown and the chip, and with none of them. */
    @Test
    fun aPromotedNoticeHasWhatAndroidAsks() {
        // The request came with Android 16's second release.
        assumeTrue(
            "Android has Live Updates to ask for",
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.BAKLAVA &&
                Build.VERSION.SDK_INT_FULL >= Build.VERSION_CODES_FULL.BAKLAVA_1,
        )
        assertTrue("This Android lets it", manager.canPostPromotedNotifications())
        val bare = face.copy(title = "Bare", text = null, subText = null, shareDone = null, countDownTo = null)
        for (each in listOf(face, face.copy(title = "Chip", countDownTo = null, chip = "2 of 3"), bare)) {
            val shown = post(each)
            assertTrue("${each.title} can be one", shown.hasPromotableCharacteristics())
            assertTrue("${each.title} is one", shown.flags and Notification.FLAG_PROMOTED_ONGOING != 0)
            assertEquals(each.chip, shown.shortCriticalText)
        }
    }

    @Test
    fun theLockScreenVersionHasNeitherTitleNorText() {
        val shown = post(face)
        assertEquals(Notification.VISIBILITY_PRIVATE, shown.visibility)
        val locked = checkNotNull(shown.publicVersion)
        assertEquals("Something's going on", locked.text(Notification.EXTRA_TITLE))
        assertNull(locked.text(Notification.EXTRA_TEXT))
        assertNull(locked.text(Notification.EXTRA_SUB_TEXT))
        assertEquals("The time is no secret", face.countDownTo, locked.`when`)
        assertTrue(locked.extras.getBoolean(Notification.EXTRA_CHRONOMETER_COUNT_DOWN))
    }

    /** By what Android sends as it's swiped away. The process can have gone since, and the next to post knows it too. */
    @Test
    fun aDismissedNoticeStaysDown() {
        val shown = post(face)
        assertFalse(notice.isDismissed("one"))
        shown.deleteIntent.send()
        waitUntil("It's down") { posted() == null }
        onMain { notice.post(face.copy(title = "What's next")) }
        assertStaysDown("They've said no to this one")
        assertTrue("A service can ask", notice.isDismissed("one"))
        assertFalse(notice.isDismissed("another"))
        onMain { OngoingNotice(context, ID, CHANNEL).post(face) }
        assertStaysDown("Nor by another process")
        onMain { notice.take() }
        onMain { notice.post(face) }
        assertStaysDown("Nor once it was taken down as well")
        post(face.copy(about = "another"))
    }

    /** They turned the channel off and on again while the app was away. Nothing was posted meanwhile, so nothing says that it came down. */
    @Test
    fun oneThatAndroidTookDownIsPostedAgain() {
        post(face)
        manager.cancel(ID)
        waitUntil("It's down") { posted() == null }
        post(face)
    }

    /** At the first Start of all, the person is asked as it's posted. */
    @Test
    fun oneThatWasntAllowedIsPostedOnceItIs() {
        var allowed = false
        notice.isAllowed = { allowed }
        onMain { notice.post(face) }
        assertStaysDown("It isn't allowed")
        allowed = true
        post(face)
    }

    /** The person can turn off the channel alone, and a face that came to nothing isn't the last one shown. */
    @Test
    fun aChannelThatIsOffShowsNothingUntilItsOn() {
        val quiet = OngoingNotice(context, ID, "quiet")
        manager.deleteNotificationChannel("quiet")
        onMain { quiet.post(face) }
        assertStaysDown("There's no channel yet")
        manager.createNotificationChannel(NotificationChannel("quiet", "Quiet", NotificationManager.IMPORTANCE_LOW))
        onMain { quiet.post(face) }
        waitUntil("It's there with its channel") { title() == face.title }
        // Only the person can turn it on again, so what they do is done to the one that is off from the start.
        manager.createNotificationChannel(NotificationChannel("off", "Off", NotificationManager.IMPORTANCE_NONE))
        assertFalse("It's off", OngoingNotice(context, ID, "off").isLetThrough)
        assertTrue(quiet.isLetThrough)
        manager.deleteNotificationChannel("quiet")
        manager.deleteNotificationChannel("off")
    }

    private companion object {
        const val ID = 7
        const val CHANNEL = "going_on"
        const val SETTLED = 700L
    }
}
