import BridgeSupport
import Foundation
import LiftEngine
import SystemCore

/// The pages with a Sources link, by the name iOS's `SourcesLink(_:screen:)` gives the screen, each with the topics that link is given.
/// A page added later that has one is a case here.
enum SourcesPlace: String, CaseIterable {
    case onboarding, heat, summary

    var topics: [SourceTopic] {
        switch self {
        case .onboarding: [SystemSources.strength] + LiftSources.block
        case .heat: [LiftSources.heat]
        case .summary: [SystemSources.strength]
        }
    }
}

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

/// The studies behind the numbers of the page named `screen`, as `BridgeJSON` of a `SourcesView`. They're the app's own text, so this
/// needs no `LiftApp`, no moment and no store. A page with no Sources link is `.invalidRequest`.
public func sourcesJSON(screen: String) throws(LiftCoreError) -> String {
    guard let place = SourcesPlace(rawValue: screen) else { throw .invalidRequest("No sources for the page '\(screen)'") }
    return BridgeJSON.string(SourcesView(topics: place.topics))
}
