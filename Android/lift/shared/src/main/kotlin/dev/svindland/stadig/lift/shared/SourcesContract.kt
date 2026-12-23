package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.lift.core.LiftCore
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall
import kotlinx.serialization.Serializable

/**
 * What a page's numbers rest on, as the Sources sheet lists it: the mirror of LiftCore's `SourcesView` (sources.json holds the two
 * to one shape).
 */
@Serializable
data class SourcesView(
    /** The page's own. */
    val topics: List<SourceTopicView>,
    /** The rest of the app's list, for "Show every source". */
    val others: List<SourceTopicView>,
)

/** One kind of number or advice: what the app does, and the studies behind it. */
@Serializable
data class SourceTopicView(
    val title: String,
    val summary: String,
    val citations: List<CitationView>,
)

/** A study or guideline, and the page it's on. */
@Serializable
data class CitationView(
    val title: String,
    /** The authors in short form ("Morton et al."), or the body that issued it. */
    val authors: String,
    /** Where, and when if it says: "Br J Sports Med, 2018". */
    val published: String,
    val url: String,
)

/**
 * The studies behind the numbers of the page iOS calls [screen] ("heat"), as Swift lists them. They're the app's own text, so this
 * needs no store, no model and no moment. A page Swift has none for is a failure.
 */
suspend fun liftSources(screen: String): BridgeResult<SourcesView> =
    swiftCall("liftSources") { bridgeJson<SourcesView>(LiftCore.sourcesJSON(screen)) }
