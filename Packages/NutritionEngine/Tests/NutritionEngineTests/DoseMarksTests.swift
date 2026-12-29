import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// The logs a mark on a dose makes, and the stack and the day's doses in words.
struct DoseMarksTests {
    private let today = Day(year: 2026, month: 3, day: 9)
    private let settings = MacroSettings()

    private func supplement(_ name: String, doses: [Dose] = [], paused: Bool = false, id: UUID = UUID()) -> Supplement {
        let facts = SupplementFacts(
            id: "custom:\(name)", name: name, servingCount: 2, unit: "softgel",
            ingredients: [SupplementIngredient(name: "EPA", amount: 650, unit: "mg")], source: .custom)
        return Supplement(id: id, facts: facts, doses: doses, paused: paused, updatedAt: Date(timeIntervalSince1970: 0))
    }

    private func due(_ stack: [Supplement], on day: Day? = nil, logs: [SupplementLog] = [], zone: TestZone = .newYork) -> [DueDose] {
        SupplementPlan.due(on: day ?? today, stack: stack, logs: logs, training: false, calendar: zone.calendar)
    }

    private func taken(_ doses: [DueDose], on day: Day, _ zone: TestZone, settings: MacroSettings? = nil) -> [SupplementLog] {
        DoseMarks.taken(
            doses, on: day, today: today, settings: settings ?? self.settings, now: zone.at(today, 14, 20), calendar: zone.calendar)
    }

    @Test(arguments: TestZone.both) func takenTodayIsNow(_ zone: TestZone) throws {
        let fishOil = supplement("Fish oil", doses: [Dose(time: .morning, count: 4), Dose(time: .evening, count: 2)])
        let logs = taken(due([fishOil]), on: today, zone)
        let now = zone.at(today, 14, 20)
        #expect(logs.map(\.date) == [now, now] && logs.map(\.updatedAt) == [now, now] && logs.allSatisfy { $0.day == today && $0.taken })
        #expect(logs.map(\.count) == [4, 2] && logs.map(\.doseID) == fishOil.doses.map(\.id))
        #expect(logs.map { $0.amounts["epa"] } == [1.3, 0.65], "what it held, for as many as were taken")
    }

    @Test(arguments: TestZone.both) func takenYesterdayIsAtItsTime(_ zone: TestZone) {
        let doses = [Dose(time: .morning), Dose(time: .bedtime)]
        let yesterday = today.adding(days: -1)
        var own = settings
        own.doseTimes = [.bedtime: 21 * 60 + 45]
        let logs = taken(due([supplement("Fish oil", doses: doses)], on: yesterday), on: yesterday, zone, settings: own)
        #expect(logs.map(\.date) == [zone.at(yesterday, 8), zone.at(yesterday, 21, 45)], "the person's own time where they've set one")
        #expect(logs.allSatisfy { $0.day == yesterday && $0.updatedAt == zone.at(today, 14, 20) })
        // And so is one skipped, whenever it was that the person said so.
        let skip = DoseMarks.skipped(
            due([supplement("Fish oil", doses: doses)], on: yesterday)[0], on: yesterday, today: today, settings: own, now: zone.at(today, 14, 20),
            calendar: zone.calendar)
        #expect(skip.date == zone.at(yesterday, 8) && skip.day == yesterday && skip.updatedAt == zone.at(today, 14, 20))
    }

    /// New York's clocks went forward on 8 March 2026: eight in the morning is still eight.
    @Test func aDoseOnTheDayTheClocksChange() {
        let sunday = Day(year: 2026, month: 3, day: 8)
        let logs = taken(due([supplement("Fish oil")], on: sunday), on: sunday, .newYork)
        #expect(logs.map(\.date) == [TestZone.newYork.at(sunday, 8)])
        #expect(logs.map(\.date) == [TestZone.newYork.at(sunday, 0).addingTimeInterval(7 * 3600)], "seven hours after midnight")
    }

    @Test func oneAlreadyTakenIsntTakenAgain() {
        let fishOil = supplement("Fish oil", doses: [Dose(time: .morning), Dose(time: .evening), Dose(time: .bedtime)])
        let zone = TestZone.newYork
        let doses = due([fishOil])
        let first = taken([doses[0]], on: today, zone)
        let skip = DoseMarks.skipped(doses[1], on: today, today: today, settings: settings, now: zone.at(today, 14), calendar: zone.calendar)
        #expect(!skip.taken && skip.amounts.isEmpty && skip.nutrients == nil && skip.doseID == doses[1].dose.id && skip.date == zone.at(today, 14))
        let left = taken(due([fishOil], logs: first + [skip]), on: today, zone)
        #expect(left.map(\.doseID) == [doses[1].dose.id, doses[2].dose.id], "the skipped one is taken after all")
    }

    @Test func noMarkOnADayAhead() {
        let zone = TestZone.newYork
        let tomorrow = today.adding(days: 1)
        let fishOil = supplement("Fish oil")
        #expect(taken(due([fishOil], on: tomorrow), on: tomorrow, zone).isEmpty)
        #expect(
            DoseMarks.extra(fishOil, on: tomorrow, today: today, settings: settings, now: zone.at(today, 14), calendar: zone.calendar) == nil)
    }

    @Test(arguments: TestZone.both) func anExtraIsTheFirstDosesCount(_ zone: TestZone) throws {
        func extra(_ supplement: Supplement, count: Double? = nil, on day: Day) -> SupplementLog? {
            DoseMarks.extra(supplement, count: count, on: day, today: today, settings: settings, now: zone.at(today, 14), calendar: zone.calendar)
        }
        let fishOil = supplement("Fish oil", doses: [Dose(time: .evening, count: 3), Dose(time: .bedtime, count: 1)])
        let now = try #require(extra(fishOil, on: today))
        #expect(now.count == 3 && now.doseID == nil && now.taken && now.date == zone.at(today, 14) && now.updatedAt == zone.at(today, 14))
        #expect(extra(fishOil, count: 1, on: today)?.count == 1)
        let small = supplement("Fish oil", doses: [Dose(time: .morning, count: 1), Dose(time: .evening, count: 3)])
        #expect(extra(small, on: today)?.count == 1, "the first dose's and not the biggest's")
        var none = fishOil
        none.doses = []
        #expect(extra(none, on: today)?.count == 2, "the label's serving")
        let before = today.adding(days: -3)
        #expect(extra(fishOil, on: before)?.date == zone.at(before, 8) && extra(fishOil, on: before)?.day == before)
    }

    /// A dose taken and then taken off the plan is put back by the clock where the person is.
    @Test(arguments: TestZone.both) func aMarkOffThePlanIsAtItsOwnClocksTime(_ zone: TestZone) {
        let fishOil = supplement("Fish oil")
        let log = SupplementLog(
            supplement: fishOil, doseID: UUID(), date: zone.at(today, 19, 5), day: today, count: 2, updatedAt: zone.at(today, 19, 5))
        let doses = due([fishOil], logs: [log], zone: zone)
        #expect(doses.map(\.dose.time) == [.morning, .evening] && doses.last?.log == log)
        #expect(DoseTime.at(zone.at(today, 19, 5), settings: settings, calendar: zone.calendar) == .evening)
    }

    // MARK: The time of day it is

    private func at(_ hour: Int, _ minute: Int = 0, bed: Int?, on day: Day? = nil, _ zone: TestZone = .newYork) -> DoseTime {
        DoseTime.at(zone.at(day ?? today, hour, minute), settings: settings(bed: bed), calendar: zone.calendar)
    }

    private func settings(bed: Int?) -> MacroSettings {
        var own = settings
        own.doseTimes = bed.map { [.bedtime: $0] }
        return own
    }

    /// Somebody who goes to bed at half past twelve is nearer to that than to the evening from a quarter to ten on.
    @Test(arguments: TestZone.both) func aBedtimePastMidnightIsThatNightsToo(_ zone: TestZone) {
        func present(_ hour: Int, _ minute: Int, bed: Int? = 30) -> DoseTime { at(hour, minute, bed: bed, zone) }
        #expect(present(23, 50) == .bedtime && present(21, 46) == .bedtime && present(21, 45) == .evening && present(19, 0) == .evening)
        #expect(present(0, 20) == .bedtime && present(3, 0) == .bedtime, "and the one the day began with, as before")
        #expect(present(4, 14) == .bedtime && present(4, 15) == .morning && present(12, 0) == .midday)
        #expect(present(23, 50, bed: 0) == .bedtime && present(0, 1, bed: 0) == .bedtime, "midnight itself")
        // A bedtime of the day's own is that day's alone.
        for bed in [nil, 22 * 60 + 30, 23 * 60 + 59] { #expect(present(0, 20, bed: bed) == .morning && present(23, 50, bed: bed) == .bedtime) }
        // Somebody who sleeps by day.
        #expect(present(9, 0, bed: 9 * 60) == .bedtime && present(23, 50, bed: 9 * 60) == .evening)
        // Bedtime alone is the night's before and after midnight: the morning's doses aren't due the evening before.
        var early = settings
        early.doseTimes = [.morning: 60]
        #expect(DoseTime.at(zone.at(today, 23, 50), settings: early, calendar: zone.calendar) == .bedtime)
    }

    @Test(arguments: TestZone.both) func whenItsAnotherTimeOfDay(_ zone: TestZone) {
        func change(_ hour: Int, _ minute: Int = 0, bed: Int? = nil) -> Date? {
            DoseTime.change(after: zone.at(today, hour, minute), settings: settings(bed: bed), calendar: zone.calendar)
        }
        // Halfway from eight to half past twelve is a quarter past ten, which is still as near to the morning.
        #expect(change(8) == zone.at(today, 10, 16) && change(10, 15) == zone.at(today, 10, 16) && change(10, 16) == zone.at(today, 13, 46))
        #expect(change(20) == zone.at(today, 20, 46) && change(20, 46) == nil, "bedtime until the day is over")
        #expect(change(20, bed: 30) == zone.at(today, 21, 46) && change(0, 10, bed: 30) == zone.at(today, 4, 15))
        #expect(change(22, bed: 30) == nil, "midnight doesn't change it")
        let late = zone.at(today, 10, 15).addingTimeInterval(59.9)
        #expect(DoseTime.change(after: late, settings: settings, calendar: zone.calendar) == zone.at(today, 10, 16))
    }

    /// Whatever hour the clocks take out or put in twice: it's the same time of day until the change, and another from it on.
    @Test func theTimeOfDayOverAChangeOfTheClocks() throws {
        let zone = TestZone.newYork
        let days = [Day(year: 2026, month: 3, day: 8), Day(year: 2026, month: 11, day: 1), today]
        // Bed at one and up at three, so that the time of day changes at two, when the clocks do; half an hour before, in the hour that comes
        // twice; and bed at three, which it is from eleven at night, in the last hour of a day of 25.
        for (day, bed) in days.flatMap({ day in [60, 30, 180].map { (day, $0) } }) {
            var own = settings
            own.doseTimes = [.bedtime: bed, .morning: bed + 2 * 60]
            let midnight = zone.at(day.adding(days: 1), 0)
            for quarter in 0..<100 {
                let now = zone.at(day, 0).addingTimeInterval(Double(quarter) * 900 + 7)
                guard now < midnight else { break }
                let present = DoseTime.at(now, settings: own, calendar: zone.calendar)
                let next = DoseTime.change(after: now, settings: own, calendar: zone.calendar)
                let until = next ?? midnight
                #expect(until > now && until <= midnight)
                for minute in stride(from: now, to: until, by: 60) { #expect(DoseTime.at(minute, settings: own, calendar: zone.calendar) == present) }
                if let next { #expect(DoseTime.at(next, settings: own, calendar: zone.calendar) != present) }
            }
        }
    }

    /// Bottles of one name, each with two doses at one time in its plan and two taken off it, whose order a dictionary would shuffle.
    @Test func theSameNameKeepsItsOrder() {
        let stack = (0..<8).map { _ in supplement("Magnesium", doses: [Dose(time: .morning, count: 2), Dose(time: .morning, count: 1)]) }
        let off = stack.flatMap { bottle in
            [8, 7].map { hour in
                let date = TestZone.newYork.at(today, hour, 30)
                return SupplementLog(supplement: bottle, doseID: UUID(), date: date, day: today, count: Double(hour), updatedAt: date)
            }
        }
        let byID = stack.sorted { $0.id.uuidString < $1.id.uuidString }
        for order in [stack, stack.reversed()] {
            let doses = due(order, logs: off)
            #expect(doses.map(\.supplement.id) == byID.flatMap { Array(repeating: $0.id, count: 4) })
            #expect(doses.map(\.dose.count) == byID.flatMap { _ in [2, 1, 7, 8] }, "the plan's in its order, then the others as they were taken")
            #expect(MacroReading.supplements(order).map(\.id) == byID.map(\.id), "and the stack has the bottles the same way round")
        }
        let named = [supplement("Zinc"), supplement("Magnesium"), supplement("Iron", doses: [Dose(time: .evening)])]
        #expect(due(named).map(\.supplement.name) == ["Magnesium", "Zinc", "Iron"], "by time of day, then by name")
    }

    // MARK: In words

    @Test func theHeroInWords() {
        func summary(_ open: Int, _ taken: Int, _ skipped: Int, _ times: [(DoseTime, Int, Int)] = []) -> DoseSummary {
            DoseSummary(open: open, taken: taken, skipped: skipped, times: times.map { DoseSummary.Time(time: $0, done: $1, total: $2) })
        }
        func words(_ s: DoseSummary) -> [String] { ["\(s.heroCount) \(s.heroUnit)", s.progressLabel] }
        #expect(words(summary(2, 1, 0)) == ["2 to take", "1 of 3 taken"])
        #expect(words(summary(1, 1, 1)) == ["1 to take", "1 of 3 taken"])
        #expect(words(summary(0, 3, 0)) == ["3 taken", "All done"] && summary(0, 3, 0).markedLabel == "All 3 taken")
        #expect(words(summary(0, 2, 1)) == ["2 taken", "1 skipped"] && summary(0, 2, 1).markedLabel == "2 taken, 1 skipped")
        #expect(words(summary(0, 0, 2)) == ["0 taken", "2 skipped"])
        #expect(words(summary(0, 0, 0)) == ["0 to take", "None due"])
        #expect(
            summary(2, 1, 0, [(.morning, 1, 1), (.evening, 1, 2), (.bedtime, 0, 1)]).timesLabel
                == "Morning done, Evening 1 of 2 done, Bedtime to take")
    }

    @Test func theNamesStillToTake() {
        let fishOil = supplement("Fish oil", doses: [Dose(time: .morning), Dose(time: .evening)])
        let stack = [fishOil, supplement("Magnesium", doses: [Dose(time: .bedtime)]), supplement("Zinc")]
        let doses = due(stack)
        #expect(SupplementPlan.openNames(doses) == ["Fish oil", "Zinc", "Magnesium"], "each once, in the day's order")
        let left = due(stack, logs: taken(doses.filter { $0.dose.time == .morning }, on: today, .newYork))
        #expect(SupplementPlan.openNames(left) == ["Fish oil", "Magnesium"])
        #expect(SupplementPlan.names(left) == ["Fish oil", "Magnesium", "Zinc"], "all of them, by name")
        let zone = TestZone.newYork
        let skips = doses.filter { $0.supplement.name == "Zinc" }.map {
            DoseMarks.skipped($0, on: today, today: today, settings: settings, now: zone.at(today, 9), calendar: zone.calendar)
        }
        #expect(SupplementPlan.openNames(due(stack, logs: skips)) == ["Fish oil", "Magnesium"], "one skipped isn't still to take")
    }

    @Test func theStackInWords() {
        func summary(_ paused: [Bool]) -> StackSummary { SupplementStack(paused.map { supplement("Zinc", paused: $0) }).summary }
        #expect(summary([]).countLabel == "None" && summary([]).label == nil)
        #expect(summary([false, false]).countLabel == "2" && summary([false, false]).label == "2 in your stack")
        #expect(summary([true, false, false]).countLabel == "3" && summary([true, false, false]).label == "3 in your stack, 1 paused")
        #expect(summary([true, true]).countLabel == "2, all paused" && summary([true, true]).label == "2 in your stack, all paused")
    }

    @Test func theTimesTheStackUses() {
        let stack = SupplementStack([
            supplement("Zinc", doses: [Dose(time: .bedtime), Dose(time: .morning)]), supplement("Iron", doses: [Dose(time: .morning)]),
            supplement("Magnesium", doses: [Dose(time: .evening)], paused: true),
        ])
        #expect(stack.timesInUse == [.morning, .bedtime], "a paused one asks for nothing")
        #expect(stack.active.map(\.name) == ["Zinc", "Iron"] && stack.paused.map(\.name) == ["Magnesium"] && stack.count == 3)
    }
}
