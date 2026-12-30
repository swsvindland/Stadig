package dev.svindland.stadig.lift.shared

import kotlinx.serialization.Serializable

// The library beside an exercise as Swift has it: the mirror of LiftCore's LibraryScreen.swift, field for field, decoded strictly with
// BridgeJson. library-request.json and library-screen.json in Android/bridge/Contract hold the two to one shape (ContractTests in
// Swift, ContractTest here); to change it, change Swift's types first, then these to match. The exercise beside the list is an
// ExerciseScreen.

/** What was typed and picked, each filter by the id of its option. Null: any. */
@Serializable
data class LibraryRequest(
    val query: String,
    val kind: String?,
    val pattern: String?,
    val equipment: String?,
    val muscle: String?,
    /** A joint loaded lightly or not at all. */
    val easyOn: String?,
    /** "In my gym" and "Safe with my injuries". */
    val inMyGym: Boolean,
    val safe: Boolean,
    /** The exercise shown beside the list. */
    val selected: String?,
)

@Serializable
data class LibraryScreen(
    /** "104 of 214 exercises". */
    val shown: Int,
    val total: Int,
    /** The ones that pass, best first. */
    val rows: List<LibraryRowView>,
    /**
     * What each menu offers under "any". The movements and the equipment are those of the kind picked. A joint's
     * [ChoiceOption.detail] is its name as it's said in "Easy on the knee".
     */
    val kinds: List<ChoiceOption>,
    val patterns: List<ChoiceOption>,
    val equipment: List<ChoiceOption>,
    val muscles: List<ChoiceOption>,
    val joints: List<ChoiceOption>,
    /** The exercise shown is among the rows. One that isn't stays shown. */
    val selectedIsShown: Boolean,
)

@Serializable
data class LibraryRowView(
    val id: String,
    val name: String,
    /** "Barbell · Squat". */
    val kindLine: String,
    /** "In block". */
    val inBlock: Boolean,
    val aside: Boolean,
    /** By an injury in force. */
    val ruledOut: Boolean,
    /** What its menu does (a [PlanAnswer]'s action): setAside or allowBack. Null: neither. */
    val action: String?,
)
