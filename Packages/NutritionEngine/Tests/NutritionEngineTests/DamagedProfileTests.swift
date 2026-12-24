import Foundation
import SystemCore
import SystemRecords
import Testing

@testable import NutritionEngine

/// The shared profile comes from whichever app was set up first, and a damaged backup restored in Stadig Lift leaves its own there.
/// Stadig Macro still opens on it, and works from what's left.
@Suite("A damaged shared profile")
struct DamagedProfileTests {
    private let today = Day(year: 2026, month: 10, day: 20)
    private let profile = SharedProfile(
        goals: [.leaner], schedule: TrainingSchedule(daysPerWeek: 4, minutesPerSession: 60), experience: .intermediate,
        recurring: [RecurringActivity(activity: .bjj, weekdays: [.tuesday, .thursday], minutes: 75, intensity: 7)], sex: .female,
        birthYear: 1991, heightCm: 171.5, createdBy: .liftTrack)

    /// 1e300 cm stopped the analysis at every launch in the assessment, and five billion billion minutes twice a week stopped it at any.
    @Test(arguments: [
        (#""heightCm":171.5"#, #""heightCm":1e300"#), (#""heightCm":171.5"#, #""heightCm":-1e300"#),
        (#""heightCm":171.5"#, #""heightCm":0"#), (#""heightCm":171.5"#, #""heightCm":1.8"#), (#""heightCm":171.5"#, #""heightCm":18"#),
        (#""minutes":75"#, #""minutes":5000000000000000000"#), (#""minutes":75"#, #""minutes":-5000000000000000000"#),
        (#""daysPerWeek":4"#, #""daysPerWeek":5000000000000000000"#), (#""minutesPerSession":60"#, #""minutesPerSession":5000000000000000000"#),
        (#""birthYear":1991"#, #""birthYear":-5000000000000000000"#),
    ]) func theAppOpensOnIt(value: String, damaged: String) throws {
        let encoder = SystemJSON.encoder()
        let text = String(decoding: try encoder.encode(profile), as: UTF8.self)
        #expect(text.contains(value))
        let read = try SystemJSON.decoder().decode(SharedProfile.self, from: Data(text.replacingOccurrences(of: value, with: damaged).utf8))
        for start in [today.adding(days: -12), nil] {
            let analysis = MacroAnalyst.analyse(state(read, assessing: start))
            #expect((1_000...6_000).contains(analysis.maintenance.kcal))
            #expect(analysis.assessment?.learned.isEmpty != true && (analysis.assessment != nil) == (start != nil))
        }
        #expect((1_000...6_000).contains(StartingPoint.make(profile: read, weightKg: 68, today: today).kcal))
    }

    /// As it does for someone who gave none. One typed in metres took more than half the calories off.
    @Test(arguments: [1e300, 0, 1.8, 18]) func aHeightNobodyHasIsTheUsualOne(cm: Double) throws {
        var none = profile
        none.heightCm = nil
        var written = try #require(JSONSerialization.jsonObject(with: SystemJSON.encoder().encode(profile)) as? [String: Any])
        written["heightCm"] = cm
        let read = try SystemJSON.decoder().decode(SharedProfile.self, from: JSONSerialization.data(withJSONObject: written))
        let (analysis, expected) = (MacroAnalyst.analyse(state(read, assessing: today)), MacroAnalyst.analyse(state(none, assessing: today)))
        #expect(analysis.maintenance.kcal == expected.maintenance.kcal && analysis.assessment?.learned == expected.assessment?.learned)
    }

    private func state(_ profile: SharedProfile, assessing start: Day?) -> MacroState {
        MacroState(
            profile: profile, settings: MacroSettings(assessmentStart: start),
            weighIns: (0..<10).map { WeighIn(date: today.adding(days: -$0).at(hour: 7, minute: 0), kg: 68) }, today: today,
            now: today.at(hour: 18, minute: 0))
    }
}
