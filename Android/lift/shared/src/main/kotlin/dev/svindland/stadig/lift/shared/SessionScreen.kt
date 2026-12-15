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
    val prompt: SetView?,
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

/** Which set this is, each kind counted apart: "Warm-up 1 of 2", "Set 2 of 3", "Fast 1 of 2". [number] is 1-based. */
@Serializable
data class SetPositionView(
    val warmup: Boolean,
    val fast: Boolean,
    val number: Int,
    val count: Int,
)

/**
 * A load as the set shows it: [kind] picks the words (LoadText.kt), and [amount], in [unit], is the number, unrounded.
 * The kind says whether there is a number ([LoadKind.carriesAmount]), and a load that disagrees fails to decode: Swift
 * broke the contract, and [dev.svindland.stadig.swift.bridgeCall] says so rather than a screen guessing what was meant.
 */
@Serializable
data class LoadView(
    val kind: LoadKind,
    val amount: Double?,
    val unit: WeightUnit,
) {
    init {
        require((amount != null) == kind.carriesAmount) {
            if (kind.carriesAmount) "A $kind load carries an amount" else "A $kind load carries no amount, not $amount"
        }
    }
}

/** How a load reads, by the name Swift's `LoadView.Kind` sends. */
@Serializable
enum class LoadKind(
    /** Whether a load of this kind has a number. Pick, Bodyweight and None are words alone, or nothing. */
    val carriesAmount: Boolean,
) {
    /** No weight yet: "Pick a weight". */
    @SerialName("pick")
    Pick(carriesAmount = false),

    /** Bodyweight-plus or assisted at nothing added: "Bodyweight". */
    @SerialName("bodyweight")
    Bodyweight(carriesAmount = false),

    /** An exercise that takes no load: the set shows its reps alone, on the phone and the watch, as iOS's do. */
    @SerialName("none")
    None(carriesAmount = false),

    @SerialName("external")
    External(carriesAmount = true),

    @SerialName("perHand")
    PerHand(carriesAmount = true),

    @SerialName("added")
    Added(carriesAmount = true),

    @SerialName("assisted")
    Assisted(carriesAmount = true),
}

/** The gym's unit, which every amount is in. */
@Serializable
enum class WeightUnit {
    @SerialName("kg")
    Kg,

    @SerialName("lb")
    Lb,
}
