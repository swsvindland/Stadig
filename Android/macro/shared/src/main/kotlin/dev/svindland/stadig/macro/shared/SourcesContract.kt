package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

/**
 * What a page's numbers rest on, as the Sources sheet lists it: the mirror of BridgeSupport's `SourcesView`, which Stadig Lift's bridge sends
 * too (macro-sources.json holds the two to one shape).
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
