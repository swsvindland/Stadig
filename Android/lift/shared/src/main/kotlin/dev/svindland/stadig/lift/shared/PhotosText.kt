package dev.svindland.stadig.lift.shared

import androidx.annotation.StringRes

/** The progress photos' words that go by the pose, as iOS's `BodyView` has them. */
object PhotosText {
    /** "Front". */
    @StringRes
    fun name(pose: String): Int = of(pose, R.string.photos_front, R.string.photos_side, R.string.photos_back)

    /** "No front photos yet". */
    @StringRes
    fun none(pose: String): Int =
        of(pose, R.string.photos_none_front, R.string.photos_none_side, R.string.photos_none_back)

    /** "Every front photo". */
    @StringRes
    fun every(pose: String): Int =
        of(pose, R.string.photos_every_front, R.string.photos_every_side, R.string.photos_every_back)

    /** "Add a front photo". */
    @StringRes
    fun add(pose: String): Int = of(pose, R.string.photos_add_front, R.string.photos_add_side, R.string.photos_add_back)

    private fun of(
        pose: String,
        front: Int,
        side: Int,
        back: Int,
    ): Int =
        when (pose) {
            "front" -> front
            "side" -> side
            else -> back
        }
}
