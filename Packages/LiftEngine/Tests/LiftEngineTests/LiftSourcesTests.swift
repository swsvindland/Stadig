import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// App Review asks that health advice and calculations cite their sources (guideline 1.4.1), so the
/// list is checked like a rule: whole, and saying the numbers the engine uses.
@Suite("Stadig Lift's sources")
struct LiftSourcesTests {
    @Test("every topic says what the app does and links at least one source, securely")
    func complete() {
        #expect(Set(LiftSources.all.map(\.id)).count == LiftSources.all.count)
        for topic in LiftSources.all {
            #expect(!topic.title.isEmpty && topic.summary.hasSuffix("."), "\(topic.id)")
            #expect(!topic.citations.isEmpty, "\(topic.id)")
            #expect(Set(topic.citations.map(\.id)).count == topic.citations.count, "\(topic.id)")
            for citation in topic.citations {
                #expect(citation.url.scheme == "https" && citation.url.host() != nil, "\(citation.title)")
                #expect(!citation.authors.isEmpty && !citation.title.isEmpty && !citation.publisher.isEmpty)
            }
        }
    }

    @Test("the list holds everything a screen links to")
    func whole() {
        #expect(Set(SystemSources.shape).isSubset(of: LiftSources.all))
        #expect(Set(LiftSources.block).isSubset(of: LiftSources.all))
    }

    /// By the names the links have on their pages, which the UI tests and Android look for: a page added is a line here.
    @Test("every page with a Sources link has its topics, in order")
    func pages() {
        let topics: [String: [String]] = [
            "onboarding": ["strength", "program", "effort", "rest", "recovery", "cutting"],
            "today.steps": ["steps"],
            "heat": ["heat"],
            "summary": ["strength"],
            "plan.why": ["program", "effort", "rest", "recovery", "cutting"],
            "program": ["strength", "program", "effort", "rest"],
            "program.block": ["program", "effort", "rest", "recovery", "cutting"],
            "library": ["strength"],
            "progress.strength": ["strength"],
            "progress.shape": ["strength", "endurance", "mobility", "body"],
            "progress.endurance": ["endurance", "zones"],
            "progress.agility": ["mobility"],
            "progress.ratingsPage": ["effort"],
            "body": ["body"],
            "body.proportions": ["body"],
            "lifeMode.injury": ["comingBack"],
            "lifeMode.illness": ["comingBack"],
        ]
        #expect(Set(LiftSources.Page.allCases.map(\.rawValue)) == Set(topics.keys))
        for page in LiftSources.Page.allCases {
            #expect(!page.topics.isEmpty, "\(page.rawValue)")
            #expect(page.topics.map(\.id) == topics[page.rawValue], "\(page.rawValue)")
            #expect(Set(page.topics).isSubset(of: LiftSources.all), "\(page.rawValue)")
        }
    }

    @Test("what the topics say is what the engine does")
    func inStep() {
        // Epley's formula, and the maximum heart rate from age.
        #expect(abs(OneRepMax.epley(100, reps: 6) - 120) < 0.001)
        #expect(HeartRateZones.estimated(age: 40, resting: 60).maximum == 180)
        #expect(LiftSources.zones.summary.contains("208 minus 0.7 times your age"))
    }
}
