package dev.svindland.stadig.lift.shared

import kotlin.test.Test
import kotlin.test.assertEquals

/** The progress photos' words, against iOS's. */
class PhotosTextTest {
    private val strings = XmlStrings()

    @Test
    fun eachPoseHasItsOwnWords() {
        val said =
            PhotosViewModel.POSES.map { pose ->
                listOf(PhotosText.name(pose), PhotosText.none(pose), PhotosText.every(pose), PhotosText.add(pose))
                    .map(strings::get)
            }
        assertEquals(
            listOf(
                listOf("Front", "No front photos yet", "Every front photo", "Add a front photo"),
                listOf("Side", "No side photos yet", "Every side photo", "Add a side photo"),
                listOf("Back", "No back photos yet", "Every back photo", "Add a back photo"),
            ),
            said,
        )
    }

    @Test
    fun theirRowSaysHowManyThereAre() {
        assertEquals(
            listOf("For your own comparison, never analysed", "1 photo", "3 photos"),
            listOf(0, 1, 3).map { BodyText.photos(it, strings) },
        )
    }
}
