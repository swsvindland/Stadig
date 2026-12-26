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

    /// By the names the links have on their pages, which the UI tests and Android look for: a page added is a line here.
    @Test("every page with a Sources link has its topics, in order")
    func everyPageHasItsTopics() {
        let topics: [String: [String]] = [
            "onboarding": ["calories", "macros"],
            "today": ["calories", "macros", "quality", "nutrients"],
            "plan": ["calories", "lossRate", "macros", "gaining", "waist", "scale"],
            "phaseChooser": ["lossRate", "gaining", "waist"],
            "targets": ["calories", "macros", "lossRate"],
            "finishLine": ["waist", "lossRate"],
            "supplements": ["nutrients", "caffeine"],
            "caffeine": ["caffeine"],
            "fast": ["fasting"],
            "mealPlan": ["cooking"],
            "progress.weight": ["scale", "calories", "lossRate"],
            "progress.quality": ["quality"],
            "progress.nutrients": ["nutrients"],
            "progress.allNutrients": ["nutrients"],
            "progress.mealTiming": ["mealTiming", "fasting"],
            "progress.shape": ["strength", "endurance", "mobility", "body"],
            "progress.shapeScreen": ["strength", "endurance", "mobility", "body"],
        ]
        #expect(Set(MacroSources.Page.allCases.map(\.rawValue)) == Set(topics.keys))
        for page in MacroSources.Page.allCases {
            #expect(page.topics().map(\.id) == topics[page.rawValue], "\(page.rawValue)")
            #expect(Set(page.topics(drinks: true, mealTiming: true)).isSubset(of: MacroSources.all), "\(page.rawValue)")
            // What else is tracked is Today's alone.
            #expect(page == .today || page.topics(drinks: true, mealTiming: true) == page.topics(), "\(page.rawValue)")
        }
        let today = MacroSources.Page.today
        #expect(today.topics(drinks: true).map(\.id).suffix(2) == ["water", "caffeine"])
        #expect(today.topics(mealTiming: true).map(\.id).suffix(2) == ["mealTiming", "fasting"])
        #expect(today.topics(drinks: true, mealTiming: true).map(\.id).suffix(4) == ["water", "caffeine", "mealTiming", "fasting"])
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
