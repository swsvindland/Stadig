package dev.svindland.stadig.lift.shared

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

// Stadig Lift's session screen as Swift sends it: the mirror of LiftCore's SessionScreen.swift, decoded strictly with
// BridgeJson. The golden files in Android/bridge/Contract hold the two to one shape (ContractTests in Swift,
// ContractTest here); to change it, change Swift's types first (ContractTests says how), then these to match. Every
// number and the kind of every load are Swift's: Kotlin only picks the words and prints.

/** The session at one moment: the set in front of the person, and how far along they are. */
@Serializable
data class SessionScreen(
    val title: String,
    /** The next open set, warm-ups included; null once the session is complete. */
    val prompt: SetView? = null,
    /** Sets logged and sets in the whole session, warm-ups included, so the two meet once it's complete. */
    val done: Int,
    val total: Int,
    /** Swift's answer, which the screen shows as it is. */
    val isComplete: Boolean,
)

/** One set as the person sees it before doing it. */
@Serializable
data class SetView(
    val exerciseName: String,
    val position: SetPositionView,
    val targetReps: Int,
    val load: LoadView,
)

/** Which set this is, counted apart for warm-ups and work: "Warm-up 1 of 2", "Set 2 of 3". [number] is 1-based. */
@Serializable
data class SetPositionView(
    val warmup: Boolean,
    val number: Int,
    val count: Int,
)

/**
 * A load as LiftEngine reads it: [kind] picks the words (LoadText.kt), and [amount], in [unit], is the number,
 * unrounded. Null for the kinds that are words alone (Pick, Bodyweight).
 */
@Serializable
data class LoadView(
    val kind: LoadKind,
    val amount: Double? = null,
    val unit: WeightUnit,
)

/** LiftEngine's `LoadReading`, by name. */
@Serializable
enum class LoadKind {
    /** No weight yet: "Pick a weight". */
    @SerialName("pick")
    Pick,

    /** Bodyweight-plus or assisted at nothing added: "Bodyweight". */
    @SerialName("bodyweight")
    Bodyweight,

    /** An exercise with no load to speak of: the phone says nothing, the watch still shows the number. */
    @SerialName("none")
    None,

    @SerialName("external")
    External,

    @SerialName("perHand")
    PerHand,

    @SerialName("added")
    Added,

    @SerialName("assisted")
    Assisted,
}

/** The gym's unit, which every amount is in. */
@Serializable
enum class WeightUnit {
    @SerialName("kg")
    Kg,

    @SerialName("lb")
    Lb,
}
