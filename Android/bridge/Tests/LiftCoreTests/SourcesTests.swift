import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// The studies behind a page's numbers, as Kotlin asks for them. That each topic is whole and says what the engine does is
    /// LiftEngine's and SystemCore's tests'; here it's which page shows which, and that what crosses can be read and opened.
    @Suite("Sources")
    struct SourcesTests {
        private func sources(_ screen: String) throws -> SourcesView {
            try JSONDecoder().decode(SourcesView.self, from: Data(try sourcesJSON(screen: screen).utf8))
        }

        /// The pages Android has whose iOS page has a `SourcesLink`, by the screen's name there, with the topics given to it.
        private static let places: [(screen: String, topics: [SourceTopic])] = [
            ("onboarding", [SystemSources.strength] + LiftSources.block),  // OnboardingView.ready
            ("heat", [LiftSources.heat]),  // HeatControls
            ("summary", [SystemSources.strength]),  // SessionSummaryView.whatMoved
        ]

        @Test("every page iOS names sources on has them, in iOS's order and words")
        func everyPlace() throws {
            #expect(Set(Self.places.map(\.screen)) == Set(SourcesPlace.allCases.map(\.rawValue)))
            for (screen, topics) in Self.places {
                let shown = try sources(screen)
                #expect(shown.topics.map(\.title) == topics.map(\.title), "\(screen)")
                #expect(shown.topics.map(\.summary) == topics.map(\.summary), "\(screen)")
                for (view, topic) in zip(shown.topics, topics) {
                    #expect(view.citations.map(\.title) == topic.citations.map(\.title), "\(screen): \(topic.id)")
                    #expect(view.citations.map(\.authors) == topic.citations.map(\.authors), "\(screen): \(topic.id)")
                    #expect(view.citations.map(\.published) == topic.citations.map(\.published), "\(screen): \(topic.id)")
                }
            }
        }

        @Test("a page's own topics and the others are the whole list, each once")
        func theOthers() throws {
            for place in SourcesPlace.allCases {
                let shown = try sources(place.rawValue)
                #expect(!shown.topics.isEmpty, "\(place)")
                let own = Set(shown.topics.map(\.title))
                #expect(shown.others.map(\.title) == LiftSources.all.map(\.title).filter { !own.contains($0) }, "\(place)")
                #expect(shown.topics.count + shown.others.count == LiftSources.all.count, "\(place)")
            }
        }

        @Test("every link that crosses parses as a secure web address")
        func links() throws {
            for place in SourcesPlace.allCases {
                let shown = try sources(place.rawValue)
                for topic in shown.topics + shown.others {
                    #expect(!topic.title.isEmpty && !topic.summary.isEmpty && !topic.citations.isEmpty, "\(place): \(topic.title)")
                    for citation in topic.citations {
                        let url = try #require(URL(string: citation.url), "\(citation.url)")
                        #expect(url.scheme == "https" && url.host()?.isEmpty == false, "\(citation.url)")
                        #expect(!citation.title.isEmpty && !citation.authors.isEmpty && !citation.published.isEmpty, "\(citation.url)")
                    }
                }
            }
        }

        @Test("a page that has none is refused, not answered with an empty sheet")
        func unknown() {
            #expect(throws: LiftCoreError.self) { try sourcesJSON(screen: "today") }
        }
    }
}
