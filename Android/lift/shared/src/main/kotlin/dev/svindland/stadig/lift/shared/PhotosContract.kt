package dev.svindland.stadig.lift.shared

import kotlinx.serialization.Serializable

/*
 * Progress photos as Swift sends them: the mirror of `PhotosScreen.swift` in `Android/bridge/Sources/LiftCore`, field
 * for field. The files in `Android/bridge/Contract` hold the two sides to one shape (ContractTest). The pictures
 * themselves cross as bytes, one at a time ([LiftAppBridge.addPhoto], [LiftAppBridge.photo]).
 */

/** Every progress photo there is, without its picture. */
@Serializable
data class PhotosScreen(
    /** Oldest first, every pose. */
    val photos: List<PhotoView>,
)

@Serializable
data class PhotoView(
    val id: String,
    /** The day it was added. */
    val day: String,
    /** "front", "side" or "back". */
    val pose: String,
)

/** A photo to keep, beside its bytes. */
@Serializable
data class PhotoRequest(
    /** Made when the picture was picked, so that adding it again after a lost answer keeps one. Swift's answers have it in capitals. */
    val id: String,
    /** As [PhotoView.pose]: the one that showed when the picker was opened. */
    val pose: String,
)

/** What a picture is made into before it's kept. */
@Serializable
data class PhotoSize(
    val width: Int,
    val height: Int,
    /** The JPEG's, 0 to 100. */
    val quality: Int,
)
