import Foundation
import Testing

@testable import SystemCore

/// The sources both apps show for the six scores, checked like a rule: whole, and in step with what
/// the scores use.
@Suite("The sources both apps share")
struct SystemSourcesTests {
    @Test("every topic says what the app does and links at least one source, securely")
    func complete() {
        #expect(Set(SystemSources.shape.map(\.id)).count == SystemSources.shape.count)
        for topic in SystemSources.shape {
            #expect(!topic.title.isEmpty && topic.summary.hasSuffix("."), "\(topic.id)")
            #expect(!topic.citations.isEmpty, "\(topic.id)")
            for citation in topic.citations {
                #expect(citation.url.scheme == "https" && citation.url.host() != nil, "\(citation.title)")
                #expect(!citation.authors.isEmpty && !citation.title.isEmpty && !citation.publisher.isEmpty)
            }
        }
    }

    @Test("a source reads as its publisher and year, or the publisher alone when it has none")
    func published() {
        #expect(SystemSources.exerciseGuidance.published == "Med Sci Sports Exerc, 2011")
        #expect(SystemSources.body.citations.first?.published == "Guideline NG246")
    }

    private func endurance(minutes: Double, vo2Max: Double?) -> EnduranceAnalysis {
        Endurance.analyse(
            vo2Max: vo2Max, restingHeartRate: nil, benchmarks: [], hrrTrend: nil, weeklyConditioningMinutes: minutes, sex: .male, age: 35)
    }

    @Test("a light aerobic base gives its own reason, so plenty of cardio is never called too little")
    func laggingReason() {
        #expect(endurance(minutes: 30, vo2Max: 50).laggingReason == "Under an hour of cardio a week")
        #expect(endurance(minutes: 200, vo2Max: 25).laggingReason == "VO₂ max is on the low side for your age")
        #expect(endurance(minutes: 200, vo2Max: 50).laggingReason == nil)
        #expect(endurance(minutes: 200, vo2Max: nil).laggingReason == nil)
    }
}
