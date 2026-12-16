import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// App Review asks that health advice and calculations cite their sources (guideline 1.4.1), so the
/// list is checked like a rule: whole, and saying the numbers the engine uses.
@Suite("Stadig Macro's sources")
struct MacroSourcesTests {
    @Test("every topic says what the app does and links at least one source, securely")
    func complete() {
        #expect(Set(MacroSources.all.map(\.id)).count == MacroSources.all.count)
        for topic in MacroSources.all {
            #expect(!topic.title.isEmpty && topic.summary.hasSuffix("."), "\(topic.id)")
            #expect(!topic.citations.isEmpty, "\(topic.id)")
            #expect(Set(topic.citations.map(\.id)).count == topic.citations.count, "\(topic.id)")
            for citation in topic.citations {
                #expect(citation.url.scheme == "https" && citation.url.host() != nil, "\(citation.title)")
                #expect(!citation.authors.isEmpty && !citation.title.isEmpty && !citation.publisher.isEmpty)
            }
        }
    }

    @Test("what the topics say is what the engine does")
    func inStep() {
        #expect(Energy.kcalPerKg == 7700)
        #expect(MacroSources.calories.summary.contains("7,700 kcal"))
        #expect(ManagedPlan.miniCutRate == -0.015)
        #expect(MacroSources.lossRate.summary.contains("A mini-cut aims at 1.5%"))
        #expect(Caffeine.defaultLimit == 400)
        #expect(MacroSources.caffeine.summary.contains("starts at 400 mg"))
        #expect(Caffeine.cutoffBeforeBed == 8 * 3600)
        #expect(MacroSources.caffeine.summary.contains("stopping 8 hours before bed"))
        #expect(QualityAnalyst.ultraAim == 0.2)
        #expect(MacroSources.quality.summary.contains("under 20%"))
        #expect(FastSafety.screenHours == 24 && FastSafety.supervisedHours == 72)
        #expect(MacroSources.fasting.summary.contains("one and three days"))
    }

    @Test("someone who won't say takes the higher calcium target at every age, as with the rest")
    func calciumUnspecified() {
        #expect(Micronutrients.target("calcium", sex: .unspecified, age: 60, kcal: 2000) == 1200)
        #expect(Micronutrients.target("calcium", sex: .male, age: 60, kcal: 2000) == 1000)
        #expect(Micronutrients.target("calcium", sex: .female, age: 60, kcal: 2000) == 1200)
        #expect(Micronutrients.target("calcium", sex: .unspecified, age: 40, kcal: 2000) == 1000)
    }
}
