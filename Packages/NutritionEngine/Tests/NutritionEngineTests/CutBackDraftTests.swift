import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// A caffeine cut-back being set up, and what starting, stopping and a bedtime do to the settings.
struct CutBackDraftTests {
    private let today = Day(year: 2026, month: 3, day: 9)

    @Test func theCutBackOpensOnTheAverage() {
        for (average, from, goal) in [(380.0, 380.0, 200.0), (384.9, 380, 200), (385, 390, 200), (90, 90, 50), (12, 50, 25), (900, 900, 200)] {
            let draft = CutBackDraft(average: average)
            #expect(draft.from == from && draft.goal == goal, "\(average)")
            #expect(draft.canStart, "\(average)")
        }
        let none = CutBackDraft(average: nil)
        #expect(none.from == 400 && none.goal == 200 && none.canStart)
    }

    @Test func theGoalStaysUnderNow() {
        var draft = CutBackDraft(average: 200)
        #expect(draft.goal == 100 && draft.highestGoal == 175)
        while let next = draft.nextGoal { draft.goal = next }
        #expect(draft.goal == 175 && draft.canStart)
        // Now goes down under a goal that stays where it was: it can't start, and one step down is a goal that can.
        draft.from = 150
        #expect(!draft.canStart && draft.nextGoal == nil && draft.previousGoal == 125)
        draft.goal = 150
        #expect(!draft.canStart, "the same isn't less")
        draft.goal = 0
        #expect(draft.previousGoal == nil && draft.nextGoal == 25 && draft.canStart, "down to none at all")
    }

    @Test func nowGoesByTens() {
        var draft = CutBackDraft(average: 60)
        #expect(draft.nextFrom == 70 && draft.previousFrom == 50)
        draft.from = 50
        #expect(draft.previousFrom == nil)
        draft.from = 1_000
        #expect(draft.nextFrom == nil && draft.previousFrom == 990)
        #expect(CutBackDraft(average: 1_400).previousFrom == 1_000, "an average over the most is stepped back into it")
    }

    @Test func thePlanAWeekAtATime() {
        let weeks = CutBackDraft(average: 400).weeks(from: today)
        #expect(weeks.map(\.first) == [today, today.adding(days: 7), today.adding(days: 14)])
        #expect(weeks.map(\.limit) == [320, 240, 200])
        #expect(CutBackDraft(average: 90).weeks(from: today).map(\.limit) == [65, 50], "25 mg at the least")
    }

    // MARK: The settings

    @Test func startingLeavesTheLimit() {
        var settings = MacroSettings()
        settings.caffeineLimit = 350
        let started = settings.startingCutBack(from: 400, goal: 200, today: today)
        #expect(started.caffeineCutBack == CaffeineCutBack(start: today, from: 400, goal: 200) && started.caffeineLimit == 350)
    }

    /// The iPhone's button waits for both; Android's request carries what a page held.
    @Test func oneThatCantStartChangesNothing() {
        let settings = MacroSettings()
        for goal in [400, 500, .nan] { #expect(settings.startingCutBack(from: 400, goal: goal, today: today) == settings, "\(goal)") }
        let running = settings.startingCutBack(from: 400, goal: 200, today: today)
        #expect(running != settings && running.startingCutBack(from: 300, goal: 100, today: today.adding(days: 7)) == running)
    }

    @Test func stoppingAtTheGoalKeepsIt() {
        var settings = MacroSettings()
        settings.caffeineLimit = 350
        settings = settings.startingCutBack(from: 400, goal: 200, today: today)
        // The third week's step is the goal: from its first day.
        for days in [14, 15, 200] {
            let stopped = settings.endingCutBack(today: today.adding(days: days))
            #expect(stopped.caffeineLimit == 200 && stopped.caffeineCutBack == nil, "\(days)")
        }
    }

    /// Today holds to the lower of the limit and the week's step, 400 mg with no limit set, and does so the moment after Stop too.
    @Test(
        arguments: [
            (100, 400, 200, 100), (200, 400, 200, 200), (0, 400, 200, 0), (nil, 400, 200, 200), (nil, 900, 700, 400), (500, 900, 700, 500),
            (600, 400, 0, 0),
        ] as [(Double?, Double, Double, Double)])
    func stoppingNeverRaisesTheLimit(_ limit: Double?, _ from: Double, _ goal: Double, _ kept: Double) {
        var settings = MacroSettings()
        settings.caffeineLimit = limit
        settings = settings.startingCutBack(from: from, goal: goal, today: today)
        let day = today.adding(weeks: 10)
        func held(_ settings: MacroSettings) -> Double {
            Caffeine.report(
                day: day, entries: [], supplements: [], bedtime: TestZone.newYork.at(day, 22, 30),
                limit: settings.caffeineLimit ?? Caffeine.defaultLimit,
                cutBack: settings.caffeineCutBack, complete: []
            ).limit
        }
        let stopped = settings.endingCutBack(today: day)
        #expect(stopped.caffeineLimit == kept && stopped.caffeineCutBack == nil)
        #expect(held(settings) == kept && held(stopped) == kept)
    }

    @Test func stoppingEarlyDoesnt() {
        var settings = MacroSettings()
        for limit in [350, nil] as [Double?] {
            settings.caffeineLimit = limit
            let stopped = settings.startingCutBack(from: 400, goal: 200, today: today).endingCutBack(today: today.adding(days: 13))
            #expect(stopped.caffeineLimit == limit && stopped.caffeineCutBack == nil)
        }
        settings.caffeineLimit = 350
        #expect(settings.endingCutBack(today: today) == settings, "with none running there's nothing to stop")
    }

    @Test func aBedtimeLeavesTheOtherTimes() {
        var settings = MacroSettings()
        #expect(settings.withBedtime(23 * 60).doseTimes == [.bedtime: 23 * 60])
        settings.doseTimes = [.morning: 7 * 60, .bedtime: 22 * 60]
        #expect(settings.withBedtime(30).doseTimes == [.morning: 7 * 60, .bedtime: 30], "half past midnight")
    }

    /// Whoever begins a cut-back, stops one or moves bedtime keeps every other setting as it was, the stamp too: saving moves that.
    @Test func theOtherSettingsStay() {
        var settings = MacroSettings(
            onboardedAt: Date(timeIntervalSince1970: 5), assessmentStart: today, dietHistory: .longCut, phaseOverride: .cut, showAllMacros: false,
            allowCloudAI: false, saveToHealth: false, tracksSupplements: true, updatedAt: Date(timeIntervalSince1970: 60))
        settings.tracksDrinks = true
        settings.waterTarget = 2_500
        settings.caffeineLimit = 350
        settings.doseTimes = [.morning: 7 * 60, .bedtime: 22 * 60]
        settings.supplementReminders = true
        settings.tracksMealTiming = true
        settings.fastAlerts = false
        settings.fastingScreenSeen = Date(timeIntervalSince1970: 30)
        settings.checkInPutAway = today.adding(days: -7)
        settings.logFirstHour = 5
        settings.logLastHour = 22
        settings.finishWaistCm = 80
        var started = settings
        started.caffeineCutBack = CaffeineCutBack(start: today, from: 400, goal: 200)
        // One left as a new person has it could be dropped unseen, so a setting added later has to be set here too.
        for (setting, new) in zip(Mirror(reflecting: started).children, Mirror(reflecting: MacroSettings()).children) {
            #expect("\(setting.value)" != "\(new.value)", "\(setting.label ?? "")")
        }
        #expect(settings.startingCutBack(from: 400, goal: 200, today: today) == started)
        #expect(started.endingCutBack(today: today.adding(days: 13)) == settings, "stopped early, all as before it began")
        var reached = settings
        reached.caffeineLimit = 200
        #expect(started.endingCutBack(today: today.adding(days: 14)) == reached)
        var later = settings
        later.doseTimes = [.morning: 7 * 60, .bedtime: 30]
        #expect(settings.withBedtime(30) == later)
        later.doseTimes = [.morning: 7 * 60, .bedtime: 22 * 60, .midday: 750]
        #expect(settings.with(.midday, at: 750) == later)
    }

    /// What a change leaves to work out again: something of the day's for what's tracked, nothing for what the pages show, and
    /// everything for the rest.
    @Test func whatAChangeOfSettingsIsIn() {
        let old = MacroSettings(updatedAt: Date(timeIntervalSince1970: 0))
        /// Whether the change is one of tracking alone, and whether it's one of what's shown alone, asked both ways round.
        func isIn(_ change: (inout MacroSettings) -> Void) -> [Bool] {
            var settings = old
            change(&settings)
            settings.updatedAt = Date(timeIntervalSince1970: 60)
            let tracking = settings.differsOnlyInTracking(from: old)
            let shown = settings.differsOnlyInWhatsShown(from: old)
            #expect(old.differsOnlyInTracking(from: settings) == tracking && old.differsOnlyInWhatsShown(from: settings) == shown)
            return [tracking, shown]
        }
        #expect(isIn { _ in } == [true, true], "nothing but the stamp")
        let tracking: [String: (inout MacroSettings) -> Void] = [
            "tracksDrinks": { $0.tracksDrinks = true }, "caffeineLimit": { $0.caffeineLimit = 300 },
            "caffeineCutBack": { $0.caffeineCutBack = CaffeineCutBack(start: today, from: 400, goal: 200) },
            "waterTarget": { $0.waterTarget = 2_500 },
            "doseTimes": { $0.doseTimes = [.bedtime: 60] }, "tracksMealTiming": { $0.tracksMealTiming = true },
            "supplementReminders": { $0.supplementReminders = true }, "fastAlerts": { $0.fastAlerts = false },
            "tracksSupplements": { $0.tracksSupplements = false }, "fastingScreenSeen": { $0.fastingScreenSeen = Date(timeIntervalSince1970: 5) },
        ]
        for (name, change) in tracking { #expect(isIn(change) == [true, false], "\(name)") }
        let shown: [String: (inout MacroSettings) -> Void] = [
            "showAllMacros": { $0.showAllMacros.toggle() }, "logFirstHour": { $0.logFirstHour = 5 }, "logLastHour": { $0.logLastHour = 22 },
        ]
        for (name, change) in shown { #expect(isIn(change) == [false, true], "\(name)") }
        let others: [String: (inout MacroSettings) -> Void] = [
            "id": { $0.id = UUID() }, "onboardedAt": { $0.onboardedAt = Date(timeIntervalSince1970: 5) },
            "assessmentStart": { $0.assessmentStart = today },
            "dietHistory": { $0.dietHistory = .longCut }, "phaseOverride": { $0.phaseOverride = .cut },
            "allowCloudAI": { $0.allowCloudAI.toggle() }, "saveToHealth": { $0.saveToHealth.toggle() },
            "checkInPutAway": { $0.checkInPutAway = today },
            "finishWaistCm": { $0.finishWaistCm = 80 },
        ]
        for (name, change) in others {
            #expect(isIn(change) == [false, false], "\(name)")
            let withOne = isIn {
                change(&$0)
                $0.tracksDrinks = true
            }
            let withAnother = isIn {
                change(&$0)
                $0.showAllMacros.toggle()
            }
            #expect(withOne == [false, false] && withAnother == [false, false], "\(name), with one that is")
        }
        #expect(
            Set(tracking.keys).union(shown.keys).union(others.keys).union(["updatedAt"]) == Set(Mirror(reflecting: old).children.compactMap(\.label)),
            "every setting is in one of the three lists")
    }
}
