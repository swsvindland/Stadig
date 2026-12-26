import BridgeSupport
import Foundation
import LiftEngine
import SystemCore

/// What a page's numbers rest on, as the Sources sheet lists it: the page's own topics, then the rest of the app's list, which the
/// sheet shows when asked for every source.
struct SourcesView: Codable, Equatable {
    var topics: [SourceTopicView]
    var others: [SourceTopicView]
}

extension SourcesView {
    init(topics: [SourceTopic]) {
        self.init(
            topics: topics.map(SourceTopicView.init),
            others: LiftSources.all.filter { !topics.contains($0) }.map(SourceTopicView.init))
    }
}

/// One kind of number or advice: its title, what the app does in a sentence or two, and the studies behind it.
struct SourceTopicView: Codable, Equatable {
    var title: String
    var summary: String
    var citations: [CitationView]
}

extension SourceTopicView {
    init(_ topic: SourceTopic) {
        self.init(title: topic.title, summary: topic.summary, citations: topic.citations.map(CitationView.init))
    }
}

/// A study or guideline: `published` is where and when ("Br J Sports Med, 2018"), `url` the page it's on.
struct CitationView: Codable, Equatable {
    var title: String
    var authors: String
    var published: String
    var url: String
}

extension CitationView {
    init(_ citation: Citation) {
        self.init(title: citation.title, authors: citation.authors, published: citation.published, url: citation.url.absoluteString)
    }
}

/// The studies behind the numbers of the page named `screen`, as `BridgeJSON` of a `SourcesView`. The pages and their topics are
/// LiftEngine's `LiftSources.Page`, the one list iOS's links read too. They're the app's own text, so this needs no `LiftApp`, no
/// moment and no store. "settings" is Settings' page of them, which has every one. A page with no Sources link is `.invalidRequest`.
public func sourcesJSON(screen: String) throws(LiftCoreError) -> String {
    if screen == "settings" { return BridgeJSON.string(SourcesView(topics: LiftSources.all)) }
    guard let page = LiftSources.Page(rawValue: screen) else { throw .invalidRequest("No sources for the page '\(screen)'") }
    return BridgeJSON.string(SourcesView(topics: page.topics))
}
