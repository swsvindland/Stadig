package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.flow.StateFlow
import java.util.UUID

/**
 * The progress photos' ViewModel. Which pose is shown, and what the picker was opened for, are in [handle]: the picker is another app over
 * this one, and the system can stop this one meanwhile.
 */
class PhotosViewModel(
    private val model: LiftAppModel,
    private val handle: SavedStateHandle,
) : ViewModel() {
    private val page = PageReader(viewModelScope, model) { model.photos() }
    val state: StateFlow<PageState<PhotosScreen>> = page.state

    /** The records that were deleted a moment ago: the photos are without them before Swift has answered ([PhotosScreen.of]). */
    val away: StateFlow<Set<String>> = model.away

    /** The pose that's shown, as [PhotoView.pose]. */
    val pose: StateFlow<String> = handle.getStateFlow(POSE_KEY, POSES.first())

    /** How many pictures are being read, on their way to being kept. */
    val reading: StateFlow<Int> = model.photosBeingRead

    /** Asks again after a failure. */
    fun retry() = page.retry()

    fun show(pose: String) {
        handle[POSE_KEY] = pose
    }

    /** The picker opens. What's picked is of the pose that's shown now, and has its id from now. */
    fun picking() {
        handle[PICKING_KEY] = BridgeJson.encodeToString(photo())
    }

    /** The picker has closed. [read] makes the picture that was picked into what's kept of it; null when none was. */
    fun picked(read: (suspend () -> ByteArray?)?) {
        val picking = handle.remove<String>(PICKING_KEY)?.let { BridgeJson.decodeFromString<PhotoRequest>(it) }
        if (read != null) model.keepPhoto(picking ?: photo(), read)
    }

    /** Deletes the photo [id], which can be undone. */
    fun delete(id: String) = model.delete(PHOTO, id)

    /** What to make a picture of [width] by [height] into before it's kept. */
    suspend fun size(
        width: Int,
        height: Int,
    ): BridgeResult<PhotoSize> = model.photoSize(width, height)

    /** The picture of [id] as it was kept, a JPEG; null when it's gone or can't be read. */
    suspend fun picture(id: String): ByteArray? =
        (model.photo(id) as? BridgeResult.Ok)?.value?.takeIf { it.isNotEmpty() }

    private fun photo() = PhotoRequest(UUID.randomUUID().toString(), pose.value)

    companion object {
        /** iOS's `ProgressPhoto.Pose`, in its order. */
        val POSES = listOf("front", "side", "back")

        private const val POSE_KEY = "photosPose"
        private const val PICKING_KEY = "photosPicking"
        private const val PHOTO = "photo"
    }
}

/** The photos of [pose], oldest first, with those in [away] left out. */
fun PhotosScreen.of(
    pose: String,
    away: Set<String>,
): List<PhotoView> = photos.filter { it.pose == pose && it.id !in away }
