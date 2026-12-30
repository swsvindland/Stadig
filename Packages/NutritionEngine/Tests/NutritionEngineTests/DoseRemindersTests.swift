import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// Which doses are reminded of, when, and in what words.
struct DoseRemindersTests {
    private static let english = Locale(identifier: "en_US")
    private let today = Day(year: 2026, month: 3, day: 9)
    private let fishOil: Supplement
    private let magnesium: Supplement
    private var settings = MacroSettings()

    init() {
        func supplement(_ name: String, _ unit: String, _ doses: [Dose]) -> Supplement {
            Supplement(
                facts: SupplementFacts(id: "custom:\(name)", name: name, servingCount: 1, unit: unit, ingredients: [], source: .custom),
                doses: doses, updatedAt: Date(timeIntervalSince1970: 0))
        }
        fishOil = supplement("Fish oil", "softgel", [Dose(time: .morning, count: 2), Dose(time: .evening, count: 1)])
        magnesium = supplement("Magnesium", "capsule", [Dose(time: .morning, count: 1)])
        settings.supplementReminders = true
        settings.doseTimes = [.evening: 20 * 60]
    }

    /// What's wanted from `now` in the zone, a minute into today unless said, with `logs` marked.
    private func wanted(
        _ stack: [Supplement]? = nil, now: Date? = nil, today: Day? = nil, tracks: Bool = true, settings: MacroSettings? = nil,
        logs: [SupplementLog] = [], in zone: TestZone = .newYork
    ) -> [DoseReminder] {
        let today = today ?? self.today
        return DoseReminders.wanted(
            tracks: tracks, settings: settings ?? self.settings, today: today, now: now ?? zone.at(today, 0, 1), timeZone: zone.calendar.timeZone
        ) { SupplementPlan.due(on: $0, stack: stack ?? [fishOil, magnesium], logs: logs, training: false, calendar: zone.calendar) }
    }

    private func mark(_ supplement: Supplement, _ time: DoseTime, on day: Day, taken: Bool) throws -> SupplementLog {
        let dose = try #require(supplement.doses.first { $0.time == time })
        return SupplementLog(
            supplement: supplement, doseID: dose.id, date: day.date(), day: day, count: dose.count, taken: taken,
            updatedAt: Date(timeIntervalSince1970: 0))
    }

    @Test(arguments: TestZone.both) func threeDaysAhead(_ zone: TestZone) {
        let days = (0..<3).map { today.adding(days: $0) }
        let list = wanted(in: zone)
        #expect(list.map(\.day) == days.flatMap { [$0, $0] } && list.map(\.time) == [.morning, .evening, .morning, .evening, .morning, .evening])
        #expect(list.map(\.date) == days.flatMap { [zone.at($0, 8), zone.at($0, 20)] }, "the usual time, and the person's own where one is set")
    }

    /// A dose marked either way stops asking, and a time with none left loses its reminder.
    @Test func aTakenDoseLosesIts() throws {
        let one = wanted(logs: [try mark(fishOil, .morning, on: today, taken: true)])
        #expect(one.count == 6 && one.first?.body(locale: Self.english) == "Magnesium (1 capsule)")
        #expect(one.first?.doses.map(\.supplement.name) == ["Magnesium"])
        let both = wanted(logs: [try mark(fishOil, .morning, on: today, taken: true), try mark(magnesium, .morning, on: today, taken: false)])
        #expect(both.count == 5 && both.first?.id == "dose-2026-03-09-evening")
        // Tomorrow's morning still asks for both.
        #expect(both.dropFirst().first?.body(locale: Self.english) == "Fish oil (2 softgels), Magnesium (1 capsule)")
    }

    @Test(arguments: TestZone.both) func aPastTimeIsntWanted(_ zone: TestZone) {
        #expect(wanted(now: zone.at(today, 7, 59), in: zone).count == 6)
        #expect(wanted(now: zone.at(today, 8), in: zone).first?.id == "dose-2026-03-09-evening", "at its time it has come")
        #expect(wanted(now: zone.at(today, 21), in: zone).map(\.id).first == "dose-2026-03-10-morning")
        #expect(wanted(now: zone.at(today, 21), in: zone).count == 4)
    }

    @Test func offWantsNone() {
        #expect(wanted(tracks: false).isEmpty)
        for off in [nil, false] {
            var settings = settings
            settings.supplementReminders = off
            #expect(wanted(settings: settings).isEmpty, "off until it's turned on")
        }
        var paused = fishOil
        paused.paused = true
        #expect(wanted([paused]).isEmpty)
    }

    @Test func theWordsAndIdsOfAReminder() {
        var stack = [fishOil, magnesium]
        stack[1].doses += [Dose(time: .midday, count: 1), Dose(time: .afternoon, count: 2), Dose(time: .bedtime, count: 1.5)]
        let day = wanted(stack).prefix(5)
        #expect(day.map(\.id) == ["morning", "midday", "afternoon", "evening", "bedtime"].map { "dose-2026-03-09-\($0)" })
        #expect(
            day.map(\.title) == [
                "Morning supplements", "Midday supplements", "Afternoon supplements", "Evening supplements", "Bedtime supplements",
            ])
        #expect(
            day.map { $0.body(locale: Self.english) } == [
                "Fish oil (2 softgels), Magnesium (1 capsule)", "Magnesium (1 capsule)", "Magnesium (2 capsules)", "Fish oil (1 softgel)",
                "Magnesium (1.5 capsules)",
            ])
        let usual = [(8, 0), (12, 30), (15, 0), (20, 0), (22, 30)]
        #expect(day.map(\.date) == usual.map { TestZone.newYork.at(today, $0.0, $0.1) })
        #expect(day.allSatisfy { $0.id.hasPrefix(DoseReminder.idPrefix) })
    }

    /// The numbers are the locale's, and what's in a supplement's name isn't one of them.
    @Test func theAmountIsInTheLocaleGiven() {
        var stack = [magnesium]
        stack[0].facts.name = "Magnesium 2.5"
        stack[0].doses[0].count = 1.5
        let reminder = wanted(stack).first
        #expect(reminder?.body(locale: Locale(identifier: "de_DE")) == "Magnesium 2.5 (1,5 capsules)")
        #expect(reminder?.body(locale: Locale(identifier: "en_US_POSIX")) == "Magnesium 2.5 (1.5 capsules)")
    }

    /// A reminder that's been shown stays while there's something open in it, also when they've been turned off since: `wanted` alone goes by
    /// that, and by the clock. One that's given late has what's open then, and never what's been taken.
    @Test func whatIsOpenStill() throws {
        func open(_ stack: [Supplement], _ logs: [SupplementLog] = []) -> [DoseReminder] {
            DoseReminders.open(
                on: today, settings: settings, timeZone: TestZone.newYork.calendar.timeZone,
                doses: SupplementPlan.due(on: today, stack: stack, logs: logs, training: false, calendar: TestZone.newYork.calendar))
        }
        #expect(open([magnesium, fishOil]).map(\.id) == ["dose-2026-03-09-morning", "dose-2026-03-09-evening"])
        #expect(open([fishOil, magnesium]) == Array(wanted().prefix(2)), "they're the same reminders, whatever the time is")
        let one = try mark(fishOil, .morning, on: today, taken: true)
        let left = open([magnesium, fishOil], [one])
        #expect(left.map { $0.body(locale: Self.english) } == ["Magnesium (1 capsule)", "Fish oil (1 softgel)"], "the magnesium is open still")
        let both = [one, try mark(magnesium, .morning, on: today, taken: false)]
        #expect(open([magnesium, fishOil], both).map(\.id) == ["dose-2026-03-09-evening"], "skipped is marked")
        var paused = fishOil
        paused.paused = true
        #expect(open([paused, magnesium], both).isEmpty && open([]).isEmpty)
    }

    /// Until the next time of day by the person's own times, and for two hours at the least.
    @Test func aLateOneIsWorthGiving() {
        func until(_ time: DoseTime, _ times: [DoseTime: Int]? = nil) -> Int {
            var own = settings
            own.doseTimes = times
            return DoseReminders.worthGivingUntil(time, settings: own)
        }
        #expect(DoseTime.allCases.map { until($0) } == [12 * 60 + 30, 15 * 60, 19 * 60, 22 * 60 + 30, 24 * 60 + 30])
        #expect(until(.bedtime, [.bedtime: 21 * 60]) == 24 * 60, "the last of them until the day is over")
        #expect(until(.midday, [.afternoon: 13 * 60]) == 14 * 60 + 30, "two hours, though the next is half an hour away")
        #expect(until(.bedtime, [.bedtime: 30]) == 8 * 60, "bed at half past twelve isn't said the evening after")
        #expect(until(.evening, [.bedtime: 30]) == 24 * 60, "and is no next for the evening before it")
        #expect(until(.bedtime, [.bedtime: 7 * 60]) == 9 * 60)
        // Two at the same time are no next for each other.
        #expect(until(.morning, [.morning: 12 * 60 + 30]) == 15 * 60 && until(.midday, [.morning: 12 * 60 + 30]) == 15 * 60)
    }

    /// Bedtime at half past midnight comes as the day begins, before the morning's. That's how the iPhone has it, and what comes first is
    /// first here.
    @Test func aBedtimePastMidnightIsTheDaysOwn() {
        var own = settings
        own.doseTimes = [.bedtime: 30, .evening: 20 * 60]
        var stack = [fishOil]
        stack[0].doses.append(Dose(time: .bedtime))
        let list = wanted(stack, settings: own)
        #expect(
            list.prefix(4).map(\.id) == ["2026-03-09-bedtime", "2026-03-09-morning", "2026-03-09-evening", "2026-03-10-bedtime"].map { "dose-\($0)" })
        #expect(list.first?.date == TestZone.newYork.at(today, 0, 30))
        // Two at the same time are in the day's order.
        own.doseTimes = [.bedtime: 20 * 60, .evening: 20 * 60, .morning: 20 * 60]
        #expect(wanted(stack, settings: own).prefix(3).map(\.time) == [.morning, .evening, .bedtime])
    }

    /// Oslo's clocks go forward on 28 March 2027 and back on 31 October: half past two is skipped on the one, and comes twice on the other.
    @Test func aTimeOnTheDayTheClocksChange() {
        let oslo = TestZone("Europe/Oslo")
        var own = settings
        own.doseTimes = [.morning: 2 * 60 + 30]
        for (day, clock) in [(Day(year: 2027, month: 3, day: 28), "03:30"), (Day(year: 2027, month: 10, day: 31), "02:30")] {
            let midnight = oslo.at(day, 0)
            let morning = wanted([magnesium], now: midnight, today: day, settings: own, in: oslo)
            let parts = morning.first.map { oslo.calendar.dateComponents([.hour, .minute], from: $0.date) }
            #expect(parts.map { String(format: "%02d:%02d", $0.hour ?? 0, $0.minute ?? 0) } == clock)
            #expect(morning.map { $0.date.timeIntervalSince(midnight) / 3600 }.first == 2.5, "in the autumn the first of the two")
            #expect(morning.count == 3 && morning.last?.date == oslo.at(day.adding(days: 2), 2, 30))
        }
    }
}
