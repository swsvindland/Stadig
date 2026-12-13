package dev.svindland.stadig.lift.shared

/**
 * How a set felt. The raw values are the words LiftEngine's `SetRating` takes ("green", "orange", "red"): the
 * contract with Swift, which Kotlin passes on without reading.
 */
enum class Rating(
    val raw: String,
) {
    Easy("green"),
    JustRight("orange"),
    Missed("red"),
}
