package dev.svindland.stadig.lift

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.net.Uri
import androidx.activity.compose.LocalActivityResultRegistryOwner
import androidx.activity.result.ActivityResultRegistry
import androidx.activity.result.ActivityResultRegistryOwner
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContract
import androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.core.app.ActivityOptionsCompat
import androidx.test.espresso.Espresso
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.body.OnPhotos
import dev.svindland.stadig.lift.body.PhotosContent
import dev.svindland.stadig.lift.body.Pictures
import dev.svindland.stadig.lift.shared.LiftAppBridge
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.PageState
import dev.svindland.stadig.lift.shared.PhotoRequest
import dev.svindland.stadig.lift.shared.PhotoView
import dev.svindland.stadig.lift.shared.PhotosScreen
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import java.io.ByteArrayOutputStream
import java.io.File
import java.time.Instant
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicLong

/** The real Swift, with a photo that isn't kept when it's told to fail. */
private class PhotosFail(
    private val real: LiftAppBridge,
) : LiftAppBridge by real {
    @Volatile
    var nextFails = false

    override suspend fun addPhoto(
        request: PhotoRequest,
        jpeg: ByteArray,
        nowMillis: Long,
        zoneId: String,
    ) = if (nextFails) {
        nextFails = false
        BridgeResult.Failed(BridgeProblem.Storage)
    } else {
        real.addPhoto(request, jpeg, nowMillis, zoneId)
    }
}

/** The phone's picker, which answers at once with [picks]' next: null is one that's closed with nothing picked. */
private class Picker :
    ActivityResultRegistry(),
    ActivityResultRegistryOwner {
    val picks = ArrayDeque<Uri?>()

    /** What was asked for, each time it was opened. */
    val asked = mutableListOf<PickVisualMediaRequest>()

    override val activityResultRegistry = this

    override fun <I, O> onLaunch(
        requestCode: Int,
        contract: ActivityResultContract<I, O>,
        input: I,
        options: ActivityOptionsCompat?,
    ) {
        asked += input as PickVisualMediaRequest
        dispatchResult(requestCode, picks.removeFirst())
    }
}

/** The progress photos on a device, in the whole app, from the picker to Swift's store and back. */
class PhotosPageTest {
    @get:Rule
    val keyboard = KeyboardRule()

    @get:Rule
    val reader = ReaderRule()

    @get:Rule
    val rule = createComposeRule()

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val bridge = PhotosFail(RealLiftAppBridge("", "", inMemory = true))
    private val clock = AtomicLong(NOON)
    private val model =
        LiftAppModel(
            bridge,
            { clock.addAndGet(1_000) },
            MutableStateFlow("Europe/Oslo"),
            {},
            scope,
            RestAlarm.None,
            { true },
        )
    private val picker = Picker()
    private val picked = File(context.cacheDir, "picked")

    @Before
    fun makePictures() {
        picked.mkdirs()
        for ((name, color) in listOf("red" to Color.RED, "blue" to Color.BLUE)) {
            val bitmap = Bitmap.createBitmap(1200, 1600, Bitmap.Config.ARGB_8888).apply { eraseColor(color) }
            File(picked, name).outputStream().use { bitmap.compress(Bitmap.CompressFormat.JPEG, 90, it) }
        }
        File(picked, "text").writeText("Not a picture")
    }

    @After
    fun letGo() {
        model.close()
        scope.cancel()
        picked.deleteRecursively()
    }

    private fun host(
        fontScale: Float = 1f,
        width: Dp? = null,
        vararg flags: String = arrayOf("-photos"),
        first: String = "body.addPhoto",
    ) {
        val arguments = LaunchArguments.parse(listOf("-uiTesting", "-tab", "body", *flags), debug = true)
        runBlocking { model.skipOnboarding() }
        rule.setContent {
            val base = LocalDensity.current
            CompositionLocalProvider(
                LocalDensity provides Density(base.density, fontScale),
                LocalActivityResultRegistryOwner provides picker,
            ) {
                StadigTheme(accent = Ink.lift) {
                    Box(if (width == null) Modifier else Modifier.requiredWidth(width)) { RootScreen(model, arguments) }
                }
            }
        }
        waitFor(first)
        rule.letADoubleTapPass()
    }

    private fun count(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().size

    private fun waitFor(tag: String) = rule.waitUntil("$tag is there", 30_000) { count(tag) > 0 }

    private fun waitForNo(tag: String) = rule.waitUntil("$tag is gone", 10_000) { count(tag) == 0 }

    private fun tap(tag: String) {
        val node = rule.onAllNodesWithTag(tag).onFirst()
        if (isScrolled(node.fetchSemanticsNode())) node.performScrollTo()
        rule.letADoubleTapPass()
        node.performClick()
        rule.waitForIdle()
    }

    /** Picks the picture called [name], and lets [days] go by before it. */
    private fun add(
        name: String,
        days: Long = 0,
    ) {
        clock.addAndGet(TimeUnit.DAYS.toMillis(days))
        picker.picks += Uri.fromFile(File(picked, name))
        tap("body.addPhoto")
    }

    private fun addAndSee(
        name: String,
        days: Long = 0,
    ) {
        val before = count("photos.photo")
        add(name, days)
        rule.waitUntil("It's in the strip", 15_000) { count("photos.photo") == before + 1 }
    }

    /** What a reader has of each photo with [tag], in order. */
    private fun said(tag: String): List<String> =
        rule.onAllNodesWithTag(tag).fetchSemanticsNodes().map { node ->
            val pictures = node.config.getOrNull(SemanticsProperties.ContentDescription).orEmpty()
            (
                pictures +
                    node.config
                        .getOrNull(SemanticsProperties.Text)
                        .orEmpty()
                        .map { it.text }
            ).joinToString(", ")
        }

    @Test
    fun noPhotosSaysHow() {
        host()
        assertTrue(rule.rowWords("photos.empty").words.first() == "No front photos yet")
        assertEquals("Add a front photo", rule.drawn("body.addPhoto"))
        tap("photos.poseSide")
        assertTrue(rule.rowWords("photos.empty").words.first() == "No side photos yet")
        assertEquals("Add a side photo", rule.drawn("body.addPhoto"))
        assertEquals(0, count("photos.strip"))
    }

    @Test
    fun twoShowFirstAndLatest() {
        host()
        addAndSee("red")
        assertEquals("One is both", 0, count("photos.first"))
        addAndSee("blue", days = 14)
        waitFor("photos.latest")
        val (old, new) = "Progress photo, Wed, Dec 16" to "Progress photo, Wed, Dec 30"
        assertTrue("${said("photos.first")}", said("photos.first").single().startsWith("$old, "))
        assertTrue("${said("photos.latest")}", said("photos.latest").single().startsWith("$new, "))
        assertEquals(
            "The newest is first",
            listOf(new, old),
            said("photos.photo").map { it.substringBeforeLast(", Dec") },
        )
        assertEquals(
            "One picture is asked for at a time",
            setOf(PickVisualMedia.ImageOnly),
            picker.asked
                .map {
                    it.mediaType
                }.toSet(),
        )
        tap("photos.poseBack")
        assertEquals("Another pose has its own", 0, count("photos.photo"))
    }

    @Test
    fun deleteAndUndo() {
        host()
        addAndSee("red")
        rule.onAllNodesWithTag("photos.photo").onFirst().performTouchInput { longClick() }
        waitFor("photos.menu.delete")
        assertEquals("Nothing yet", 0, count("toast"))
        tap("photos.menu.delete")
        waitFor("photos.empty")
        waitFor("toast")
        tap("toast.undo")
        waitFor("photos.photo")
        // A reader has no long press to find.
        val actions =
            rule
                .onAllNodesWithTag(
                    "photos.photo",
                ).onFirst()
                .fetchSemanticsNode()
                .config[SemanticsActions.CustomActions]
        assertEquals(listOf("Delete"), actions.map { it.label })
        rule.runOnUiThread { actions.single().action() }
        waitFor("photos.empty")
    }

    /** From Settings, with this page behind it: a photo deleted before can't be put back over what came in, and what did is here. */
    @Test
    fun aRestoreTakesTheUndoAndBringsItsOwnPhotos() {
        host()
        addAndSee("red")
        rule.onAllNodesWithTag("photos.photo").onFirst().performTouchInput { longClick() }
        waitFor("photos.menu.delete")
        tap("photos.menu.delete")
        waitFor("photos.empty")
        waitFor("toast")
        val backup = File(picked, "backup")
        InstrumentationRegistry
            .getInstrumentation()
            .context.assets
            .open("ios.liftbackup")
            .use { from -> backup.outputStream().use(from::copyTo) }
        scope.launch { model.restoreBackup(backup.path) }
        waitFor("photos.photo")
        assertEquals(0, count("toast"))
        assertTrue("${said("photos.photo")}", said("photos.photo").single().startsWith("Progress photo, Sun, Oct 18"))
    }

    /** Every file of the app's own, here and in its cache, but those the test made. */
    private fun files() =
        listOf(context.dataDir, context.externalCacheDir, context.getExternalFilesDir(null))
            .flatMap {
                it
                    ?.walkTopDown()
                    ?.filter(File::isFile)
                    ?.toList()
                    .orEmpty()
            }.filterNot { it.startsWith(picked) }
            .map { it.path }
            .toSet()

    /** The store is in memory here, so a file that's new would be a copy of the picture. */
    @Test
    fun noFileIsLeftBehind() {
        host()
        val before = files()
        addAndSee("red")
        bridge.nextFails = true
        add("blue")
        waitFor("root.problem")
        assertEquals(emptySet<String>(), files() - before)
        tap("root.tryAgain")
        rule.waitUntil("It's kept after all", 15_000) { count("photos.photo") == 2 }
        assertEquals(emptySet<String>(), files() - before)
    }

    @Test
    fun oneThatCantBeReadIsSaid() {
        host()
        add("text")
        waitFor("photos.unread")
        assertTrue(rule.drawn("photos.unread").startsWith("Couldn't add that photo"))
        tap("photos.unread.ok")
        waitForNo("photos.unread")
        assertEquals(0, count("photos.photo"))
        picker.picks += null
        tap("body.addPhoto")
        assertEquals("Nothing was picked", 2 to 0, picker.asked.size to count("photos.unread"))
    }

    @Test
    fun aDoubleTapOpensThePickerOnce() {
        host()
        picker.picks += listOf(null, null)
        rule.doubleTap("body.addPhoto", under = "body.addPhoto")
        assertEquals(1, picker.asked.size)
    }

    /** The page alone, over [photos]. */
    private fun content(
        photos: List<PhotoView>,
        away: () -> Set<String> = { emptySet() },
        isReading: Boolean = false,
        onPhotos: OnPhotos = OnPhotos(),
        picture: ByteArray? = null,
    ) = rule.setContent {
        StadigTheme(accent = Ink.lift) {
            val pictures = remember { Pictures { picture } }
            PhotosContent(PageState(PhotosScreen(photos), null), away(), "front", isReading, pictures, onPhotos)
        }
    }

    @Test
    fun theButtonWaitsWhileOneIsRead() {
        content(emptyList(), isReading = true)
        rule.onNodeWithTag("body.addPhoto").assertIsNotEnabled()
    }

    /** How wide and how high what's red in the first photo of the strip is, or null while none of it is. */
    private fun red(): Pair<Int, Int>? {
        val pixels =
            rule
                .onAllNodesWithTag("photos.photo")
                .onFirst()
                .captureToImage()
                .toPixelMap()
        val places =
            (0 until pixels.height).flatMap { y ->
                (0 until pixels.width)
                    .filter { x -> pixels[x, y].let { it.red > 0.7f && it.blue < 0.4f } }
                    .map { it to y }
            }
        if (places.isEmpty()) return null
        val (across, down) = places.map { it.first } to places.map { it.second }
        return across.max() - across.min() + 1 to down.max() - down.min() + 1
    }

    /**
     * A picture lying down, [times] as high as its upright place, with a red circle of [CIRCLE] of its height in the middle. The place is
     * 90 by 120 dp, and the picture covers it: as high as it is, and cut at the sides.
     */
    private fun drawsItsCircleRound(times: Float) {
        val place = with(rule.density) { 120.dp.toPx() }
        val height = place * times
        val bitmap = Bitmap.createBitmap((height * 4 / 3).toInt(), height.toInt(), Bitmap.Config.ARGB_8888)
        Canvas(bitmap).apply {
            drawColor(Color.WHITE)
            drawCircle(width / 2f, height / 2, height * CIRCLE / 2, Paint().apply { color = Color.RED })
        }
        // Not a JPEG, whose colours are half as sharp as it is.
        val picture = ByteArrayOutputStream().also { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }.toByteArray()
        content(listOf(PhotoView("a", day = "2026-12-16", pose = "front")), picture = picture)
        rule.waitUntil("It's drawn", 15_000) { red() != null }
        val (across, down) = checkNotNull(red())
        val expected = place * CIRCLE
        assertEquals("How high", expected, down.toFloat(), expected * 0.05f)
        assertEquals("How wide", expected, across.toFloat(), expected * 0.05f)
    }

    @Test
    fun aPictureLargerThanItsPlaceIsDrawnInItsOwnShape() = drawsItsCircleRound(times = 4f)

    @Test
    fun aPictureSmallerThanItsPlaceIsDrawnInItsOwnShape() = drawsItsCircleRound(times = 0.5f)

    /** The page alone, with three photos, each of which goes as soon as it's deleted. */
    private fun aloneWithThree() {
        var away by mutableStateOf(emptySet<String>())
        val photos = listOf("a" to "2026-12-01", "b" to "2026-12-08", "c" to "2026-12-15")
        content(
            photos.map { (id, day) -> PhotoView(id, day = day, pose = "front") },
            away = { away },
            onPhotos = OnPhotos(delete = { away = away + it }),
        )
    }

    private fun photo(index: Int) = rule.onAllNodesWithTag("photos.photo")[index]

    /** Deletes the photo at [index] as a reader does, by its action. */
    private fun delete(index: Int) {
        val actions = photo(index).fetchSemanticsNode().config[SemanticsActions.CustomActions]
        rule.runOnUiThread { assertTrue(actions.single().action()) }
        rule.waitForIdle()
    }

    /** The next one has it, or from the end the one before, and with none left the button to add one. */
    @Test
    fun theFocusOfAPhotoThatGoesStaysOnThePage() {
        InstrumentationRegistry.getInstrumentation().setInTouchMode(false)
        aloneWithThree()
        photo(2).performScrollTo().performSemanticsAction(SemanticsActions.RequestFocus)
        delete(2)
        photo(1).assertIsFocused()
        photo(0).performSemanticsAction(SemanticsActions.RequestFocus)
        delete(0)
        photo(0).assertIsFocused()
        delete(0)
        rule.onNodeWithTag("body.addPhoto").assertIsFocused()
    }

    @Test
    fun aReadersFocusStaysOnThePageToo() {
        reader.turn(on = true)
        aloneWithThree()
        reader.goTo(photo(2).performScrollTo())
        delete(2)
        rule.waitUntil("It's on the one before", 5_000) { reader.isOn(photo(1)) }
        reader.goTo(photo(0))
        delete(0)
        rule.waitUntil("It's on the next", 5_000) { reader.isOn(photo(0)) }
        delete(0)
        rule.waitUntil("It's on the button", 5_000) { reader.isOn(rule.onNodeWithTag("body.addPhoto")) }
    }

    /** From its button beside Body's title and from its row, which says how many there are. */
    @Test
    fun bodyOpensThem() {
        host(flags = arrayOf("-debug"), first = "body.openPhotos")
        tap("body.openPhotos")
        waitFor("body.addPhoto")
        addAndSee("red")
        Espresso.pressBack()
        waitForNo("body.addPhoto")
        rule.waitUntil("The row counts it", 10_000) { "1 photo" in rule.rowWords("body.photos").words }
        tap("body.photos")
        waitFor("photos.photo")
        tap("body.back")
        waitForNo("photos.photo")
        assertFalse(count("body.openPhotos") == 0)
    }

    @Test
    fun atTwiceTheFontNothingIsCut() {
        host(fontScale = 2f, width = 320.dp)
        rule.assertTextsUncut("body.photosPage")
        addAndSee("red")
        addAndSee("blue", days = 14)
        rule.assertTextsUncut("body.photosPage")
        rule.assertTextsUncut("body.addPhoto")
    }

    private companion object {
        /** Noon in Oslo. */
        val NOON = Instant.parse("2026-12-16T11:00:00Z").toEpochMilli()

        /** Of a picture's height. Its width in the place is 0.75 of that, so all of the circle is in it. */
        const val CIRCLE = 0.6f
    }
}
