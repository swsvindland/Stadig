package dev.svindland.stadig.lift.shared

import kotlinx.serialization.Serializable

// Stadig Lift's history as Swift sends it: the mirror of LiftCore's HistoryScreen.swift, decoded strictly with
// BridgeJson. history-screen.json in Android/bridge/Contract holds the two to one shape (ContractTests in Swift,
// ContractTest here); to change it, change Swift's types first, then these to match. Kotlin never reads a record: the
// day and the count are Swift's, worked out from the record, and only printed here.

/** Every finished session on this device, newest first. */
@Serializable
data class HistoryScreen(
    val sessions: List<HistoryRow>,
)

/** One finished session as the history lists it. */
@Serializable
data class HistoryRow(
    /** The record's id, as Swift's `UUID.uuidString` writes it. */
    val id: String,
    val title: String,
    /** The day it was done, in the zone it was done in, as "2026-06-10": it stays put when the phone travels. */
    val day: String,
    /** The sets the record keeps: the lifts' warm-ups and work sets (conditioning and mobility are kept apart). */
    val sets: Int,
)
