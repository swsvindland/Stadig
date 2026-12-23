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

    @Test("VO₂ max ranges follow the study's percentiles at every age")
    func vo2Percentiles() {
        // Kaminsky et al., 2015, treadmill: age, then the 25th, 50th, 75th and 90th percentiles.
        let men: [(Int, Double, Double, Double, Double)] = [
            (35, 35.9, 42.4, 49.2, 56.5), (45, 31.9, 37.8, 45.0, 52.1), (55, 27.1, 32.6, 39.7, 45.6), (65, 23.7, 28.2, 34.5, 40.3),
            (75, 20.4, 24.4, 30.4, 36.6),
        ]
        let women: [(Int, Double, Double, Double, Double)] = [
            (35, 25.3, 30.2, 36.1, 41.4), (45, 22.1, 26.7, 32.4, 38.4), (55, 19.9, 23.4, 27.6, 32.0), (65, 17.2, 20.0, 23.8, 27.0),
            (75, 15.6, 18.3, 20.8, 23.1),
        ]
        for (sex, rows) in [(BiologicalSex.male, men), (.female, women)] {
            for (age, p25, p50, p75, p90) in rows {
                let range = Endurance.vo2Range(sex, age: age)
                #expect(abs(range.lowerBound - p25) < 1.5, "\(sex) \(age)")
                #expect(range.lowerBound < p50, "the middle of the range is never called low: \(sex) \(age)")
                #expect(range.upperBound > p75 && range.upperBound < p90, "\(sex) \(age)")
            }
        }
        // A range at every age the app takes.
        for sex in BiologicalSex.allCases { #expect(Endurance.vo2Range(sex, age: 100).lowerBound > 0) }
    }

    @Test("near the top of the usual range starts a point under what each study found")
    func muscleBands() {
        #expect(FFMIBand.of(24, sex: .male) == .nearCeiling && FFMIBand.of(23.9, sex: .male) == .someRoom)
        #expect(FFMIBand.of(23, sex: .female) == .nearCeiling && FFMIBand.of(20, sex: .female) == .someRoom)
    }

    @Test("a light aerobic base gives its own reason, so plenty of cardio is never called too little")
    func laggingReason() {
        #expect(endurance(minutes: 30, vo2Max: 50).laggingReason == "Under an hour of cardio a week")
        #expect(endurance(minutes: 200, vo2Max: 25).laggingReason == "VO₂ max is on the low side for your age")
        #expect(endurance(minutes: 200, vo2Max: 50).laggingReason == nil)
        #expect(endurance(minutes: 200, vo2Max: nil).laggingReason == nil)
    }
}
