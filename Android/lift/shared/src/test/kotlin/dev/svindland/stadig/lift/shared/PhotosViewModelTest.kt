package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModelStore
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** The progress photos' page, and a photo on its way from the picker to being kept ([PhotoAdds]). */
@OptIn(ExperimentalCoroutinesApi::class)
class PhotosViewModelTest {
    private val dispatcher = UnconfinedTestDispatcher()
    private val world = PlanWorld(dispatcher)
    private val fake = world.fake
    private val model get() = world.model
    private val handle = SavedStateHandle()
    private val golden = golden<PhotosScreen>("photos-screen.json")
    private val there = mutableListOf<PhotoView>()

    @BeforeTest
    fun setUp() {
        Dispatchers.setMain(dispatcher)
        fake.photosNow = { BridgeResult.Ok(PhotosScreen(there.toList())) }
        fake.addPhotoNow = { request ->
            if (there.none { it.id == request.id }) {
                there +=
                    PhotoView(request.id, day = world.today, pose = request.pose)
            }
            world.saved()
        }
        fake.recordNow = { request ->
            there.removeAll { it.id == request.id }
            world.revision += 1
            BridgeResult.Ok(RecordAnswer(world.status(), done = true))
        }
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun photos() = PhotosViewModel(model, handle)

    private val requests get() = fake.addPhotoCalls.map { it.first }

    /** The picker opens for the pose that's shown, and by the time it answers another may be: a tap that came as it opened. */
    @Test
    fun thePoseIsTheOneItWasPickedFor() =
        runTest {
            val photos = photos()
            assertEquals("front", photos.pose.value)
            photos.show("side")
            photos.picking()
            photos.show("back")
            photos.picked { JPEG }
            assertEquals("side", requests.single().pose)
            assertContentEquals(JPEG, fake.addPhotoCalls.single().second)
            photos.picking()
            photos.picked { JPEG }
            assertEquals("back", requests.last().pose)
            assertNotEquals(requests.first().id, requests.last().id)
        }

    /** The system stops the app while the picker, which is another, is over it. */
    @Test
    fun whatItWasPickedForOutlivesTheProcess() =
        runTest {
            val before = photos()
            before.show("side")
            before.picking()
            val after = photos()
            assertEquals("side", after.pose.value)
            after.picked { JPEG }
            assertEquals("side", requests.single().pose)
        }

    @Test
    fun aCancelledPickDoesNothing() =
        runTest {
            val photos = photos()
            photos.picking()
            photos.picked(null)
            assertEquals(emptyList(), fake.addPhotoCalls)
            assertNull(model.problem.value)
            assertFalse(model.photoUnread.value)
        }

    /** It's kept once, whether or not the first try got through; and the picture isn't read again. */
    @Test
    fun aRetryKeepsItsId() =
        runTest {
            val photos = photos()
            var reads = 0
            fake.addPhotoAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            photos.picking()
            photos.picked { JPEG.also { reads += 1 } }
            val problem = assertNotNull(model.problem.value)
            assertTrue(problem.write && problem.canTryAgain)
            model.tryAgain()
            assertEquals(1, requests.distinct().size)
            assertEquals(2, requests.size)
            assertEquals(1, reads)
            assertNull(model.problem.value)
            assertEquals(requests.first().id, there.single().id)
        }

    /** A picture that's still in the cloud takes a while, and Back is quicker. */
    @Test
    fun itsKeptThoughThePageHasGone() =
        runTest {
            val photos = photos()
            val entry = ViewModelStore().apply { put("photos", photos) }
            val page = world.show(this, photos.state)
            val cloud = CompletableDeferred<ByteArray?>()
            photos.picking()
            photos.picked { cloud.await() }
            assertEquals(1, photos.reading.value)
            page.cancel()
            entry.clear()
            cloud.complete(JPEG)
            assertEquals(1, there.size)
            assertEquals(0, model.photosBeingRead.value)
        }

    /** There's nothing of it to try again with, so it's said once and put away. */
    @Test
    fun oneThatCantBeReadIsSaid() =
        runTest {
            val photos = photos()
            photos.picking()
            photos.picked { null }
            assertTrue(model.photoUnread.value)
            assertEquals(emptyList(), fake.addPhotoCalls)
            assertEquals(0, photos.reading.value)
            model.photoUnreadSeen()
            assertFalse(model.photoUnread.value)
        }

    /** The person let go of it while it was out again: what comes of that isn't said, unless it's asked for once more. */
    @Test
    fun oneThatsDismissedIsntSaidAgain() =
        runTest {
            val photos = photos()
            fake.addPhotoAnswers += List(2) { BridgeResult.Failed(BridgeProblem.Storage) }
            photos.picked { JPEG }
            val problem = assertNotNull(model.problem.value)
            val out = CompletableDeferred<Unit>()
            fake.addPhotoHold = out
            problem.again()
            model.dismiss()
            assertNull(model.problem.value)
            out.complete(Unit)
            assertNull(model.problem.value)
            assertEquals(2, requests.size)
        }

    /** The page has the new one without being asked, and Undo at the root brings one that's deleted back. */
    @Test
    fun thePageFollowsWhatsKeptAndDeleted() =
        runTest {
            val photos = photos()
            world.show(this, photos.state)
            photos.picked { JPEG }

            fun shown() =
                assertNotNull(photos.state.value.screen)
                    .of("front", photos.away.value)
                    .map { it.id }
            val id = requests.single().id
            assertEquals(listOf(id), shown())
            val hold = CompletableDeferred<Unit>()
            fake.recordHold = hold
            photos.delete(id)
            assertEquals(emptyList(), shown())
            hold.complete(Unit)
            assertEquals(listOf(RecordRequest("delete", "photo", id)), fake.recordCalls)
        }

    @Test
    fun aPosesPhotosAreItsOwnOldestFirst() {
        val screen =
            PhotosScreen(
                listOf(
                    PhotoView("a", "2026-10-01", "front"),
                    PhotoView("b", "2026-10-02", "side"),
                    PhotoView("c", "2026-11-01", "front"),
                ),
            )
        assertEquals(listOf("a", "c"), screen.of("front", emptySet()).map { it.id })
        assertEquals(listOf("c"), screen.of("front", setOf("a")).map { it.id })
        assertEquals(emptyList(), screen.of("back", emptySet()))
        assertTrue(golden.photos.all { it.pose in PhotosViewModel.POSES })
    }

    /** Swift has none by that id: it was deleted elsewhere as the page asked. */
    @Test
    fun aPictureThatsGoneIsNone() =
        runTest {
            val photos = photos()
            fake.photoAnswers += BridgeResult.Ok(ByteArray(0))
            fake.photoAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            fake.photoAnswers += BridgeResult.Ok(JPEG)
            assertNull(photos.picture("a"))
            assertNull(photos.picture("a"))
            assertContentEquals(JPEG, photos.picture("a"))
        }

    private companion object {
        val JPEG = byteArrayOf(-1, -40, -1)
    }
}
