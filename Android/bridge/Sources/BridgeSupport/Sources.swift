import SystemCore

/// What a page's numbers rest on, as the Sources sheet lists it: the page's own topics, then the rest of the app's list, which the
/// sheet shows when asked for every source.
package struct SourcesView: Codable, Equatable {
    package var topics: [SourceTopicView]
    package var others: [SourceTopicView]

    package init(topics: [SourceTopicView], others: [SourceTopicView]) {
        self.topics = topics
        self.others = others
    }

    /// A page's `topics`, of the app's whole list.
    package init(_ topics: [SourceTopic], of all: [SourceTopic]) {
        self.init(topics: topics.map(SourceTopicView.init), others: all.filter { !topics.contains($0) }.map(SourceTopicView.init))
    }
}

/// One kind of number or advice: its title, what the app does in a sentence or two, and the studies behind it.
package struct SourceTopicView: Codable, Equatable {
    package var title: String
    package var summary: String
    package var citations: [CitationView]

    package init(title: String, summary: String, citations: [CitationView]) {
        self.title = title
        self.summary = summary
        self.citations = citations
    }

    package init(_ topic: SourceTopic) {
        self.init(title: topic.title, summary: topic.summary, citations: topic.citations.map(CitationView.init))
    }
}

/// A study or guideline: `published` is where and when ("Br J Sports Med, 2018"), `url` the page it's on.
package struct CitationView: Codable, Equatable {
    package var title: String
    package var authors: String
    package var published: String
    package var url: String

    package init(title: String, authors: String, published: String, url: String) {
        self.title = title
        self.authors = authors
        self.published = published
        self.url = url
    }

    package init(_ citation: Citation) {
        self.init(title: citation.title, authors: citation.authors, published: citation.published, url: citation.url.absoluteString)
    }
}
