import Foundation

/// A published source: who wrote it, what it's called, where it appeared, and a link to it.
public struct Citation: Hashable, Sendable, Identifiable {
    /// The authors in short form ("Morton et al."), or the body that issued it.
    public let authors: String
    public let title: String
    /// The journal or the site it's on.
    public let publisher: String
    public let year: Int?
    public let url: URL

    public var id: URL { url }

    public init(_ authors: String, _ title: String, in publisher: String, _ year: Int? = nil, url: StaticString) {
        // A literal in the source that isn't a URL is a mistake here, not in anyone's data.
        guard let url = URL(string: "\(url)") else { preconditionFailure("Not a URL: \(url)") }
        self.authors = authors
        self.title = title
        self.publisher = publisher
        self.year = year
        self.url = url
    }

    /// "Br J Sports Med, 2018", under the title.
    public var published: String { year.map { "\(publisher), \($0)" } ?? publisher }
}

/// One kind of number or advice an app gives: what it does, in plain words that say where it's the
/// app's own rule of thumb, and the sources it rests on. The apps list them all under Sources in
/// Settings, and link the ones a screen rests on from that screen.
public struct SourceTopic: Hashable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let summary: String
    public let citations: [Citation]

    public init(id: String, title: String, summary: String, citations: [Citation]) {
        self.id = id
        self.title = title
        self.summary = summary
        self.citations = citations
    }
}
