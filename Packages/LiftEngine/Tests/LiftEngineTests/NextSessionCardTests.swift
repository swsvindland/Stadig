import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// What the home screen's widget shows of the next session, from the same analysis and plan as Today.
@Suite("The next session's card")
struct NextSessionCardTests {
    /// A Monday, one of the four training days.
    static let monday = Fixture.start

    /// What's known on `today`, with a block that began on `start` in the weeks before.
    private func known(
        _ kind: BlockKind = .standard, start: Day = monday, loadingWeeks: Int? = nil, on today: Day = monday, minutes: Int = 60,
        lifeModes: [LifeModePeriod] = [], sessions: (Mesocycle) -> [SessionRecord] = { _ in [] }, change: (inout Mesocycle) -> Void = { _ in }
    ) -> LiftSnapshot {
        let profile = Fixture.profile(minutes: minutes)
        let gym = Gym.preset(profile.equipment, unit: .kg)
        var snapshot = LiftSnapshot(
            profile: profile, settings: LiftSettings(id: LiftSettings.singletonID), gym: gym, catalog: Fixture.catalog, mesocycles: [],
            nutrition: nil, analysis: nil, bodyweightKg: 80, today: today)
        var block = snapshot.generate(kind: kind, start: start)
        if let loadingWeeks { block.block = TrainingBlock(id: block.block.id, kind: kind, start: start, loadingWeeks: loadingWeeks) }
        change(&block)
        let state = LiftState(
            profile: profile, settings: snapshot.settings, gym: gym, catalog: Fixture.catalog, sessions: sessions(block), mesocycles: [block],
            lifeModes: lifeModes, bodyweightKg: 80, today: today, now: today.at(hour: 12, minute: 0))
        snapshot.mesocycles = [block]
        snapshot.analysis = Analyst.analyse(state)
        return snapshot
    }

    private func card(_ known: LiftSnapshot, planned: Bool = true) throws -> NextSessionCard {
        let analysis = try #require(known.analysis)
        return try #require(
            NextSessionCard(
                analysis: analysis, plan: planned ? known.plan() : nil, minutesWithoutPlan: 47, catalog: known.catalog, today: known.today))
    }

    private func names(_ ids: [String]) -> [String] { ids.map { Fixture.catalog.resolve($0).name } }

    /// A crunch cuts the day down, so the plan's name, lifts and minutes are none of them the block's own.
    @Test func todaysPlan() throws {
        let crunch = LifeModePeriod(
            kind: .crunch(CrunchDials(minutesAvailable: 20, equipment: .hotelGym)), start: Self.monday, end: Self.monday.adding(days: 7),
            createdBy: .liftTrack)
        let known = known(lifeModes: [crunch])
        let (plan, next) = (try #require(known.plan()), try #require(known.analysis?.next))
        let card = try card(known)
        #expect(card.title == plan.title && card.title == "\(next.day.name) · minimum dose" && card.name == next.day.name)
        #expect(card.exercises == names(plan.items.filter(\.isStrength).map(\.exerciseID)))
        #expect(card.minutes == plan.estimatedMinutes && plan.estimatedMinutes <= 20)
        #expect(card.day == Self.monday && card.weekStart == Self.monday && card.done == 0 && card.planned == 4)

        // A day of fewer lifts than fit, with more in it that isn't one.
        let whole = self.known()
        let all = try #require(whole.plan()).items
        let lifts = all.filter { $0.role == .main || $0.role == .accessory }.map(\.exerciseID)
        #expect(lifts.count < 5 && all.count > lifts.count)
        #expect(try self.card(whole).exercises == names(lifts))

        // With no plan, the day as the block has it, and the time it's told.
        let without = try self.card(known, planned: false)
        #expect(without.title == next.day.name && without.minutes == 47)
        #expect(without.exercises == names(next.day.strengthSlots.prefix(5).map(\.exerciseID)) && without.exercises != card.exercises)
        #expect(without.day == card.day && without.badge == card.badge)
    }

    @Test func aRestDay() throws {
        func done(_ days: [Int]) -> (Mesocycle) -> [SessionRecord] {
            { block in
                days.enumerated().map { index, day in
                    let start = Self.monday.adding(days: day).at(hour: 18, minute: 0)
                    let planned = block.days[index]
                    return SessionRecord(
                        start: start, end: start.addingTimeInterval(3600), title: planned.name, mesocycleID: block.id, dayID: planned.id,
                        exercises: [])
                }
            }
        }
        let training = Fixture.profile().schedule.trainingDays
        #expect(training == [.monday, .tuesday, .thursday, .friday])
        // Wednesday, with two of the four done: Thursday's, the third.
        let wednesday = known(on: Self.monday.adding(days: 2), sessions: done([0, 1]))
        let card = try card(wednesday)
        #expect(card.day == Self.monday.adding(days: 3) && card.weekStart == Self.monday)
        #expect(card.done == 2 && card.planned == 4)
        #expect(card.title == wednesday.mesocycles[0].days[2].name)
        // Friday, done: Monday's, in a week whose count isn't this one's.
        let friday = try self.card(known(on: Self.monday.adding(days: 4), sessions: done([0, 1, 3, 4])))
        #expect(friday.day == Self.monday.adding(days: 7) && friday.weekStart == Self.monday && friday.done == 4)
    }

    @Test func eachBadge() throws {
        func badges(_ kind: BlockKind, weeks: Int) throws -> [NextSessionCard.Badge?] {
            try (0..<weeks).map { week in
                try card(known(kind, start: Self.monday, loadingWeeks: 3, on: Self.monday.adding(days: 7 * week + 3))).badge
            }
        }
        #expect(try badges(.standard, weeks: 4) == [nil, nil, nil, .deload])
        #expect(try badges(.assessment, weeks: 3) == [.assessment(week: 1), .assessment(week: 2), .assessment(week: 3)])
    }

    /// It's for the day it's read on: on a rest day the session named can be of a week that has another.
    @Test func theBadgeIsOfTheDayAndNotOfTheSessions() throws {
        let sunday = try card(known(loadingWeeks: 3, on: Self.monday.adding(days: 20)))
        #expect(sunday.day == Self.monday.adding(days: 21) && sunday.badge == nil)
        let last = try card(known(loadingWeeks: 3, on: Self.monday.adding(days: 27)))
        #expect(last.day == Self.monday.adding(days: 28) && last.badge == .deload)
    }

    @Test func aLifeModeWinsOverTheDeload() throws {
        let today = Self.monday.adding(days: 21)
        func badge(_ kinds: [LifeModeKind]) throws -> NextSessionCard.Badge? {
            let periods = kinds.map { LifeModePeriod(kind: $0, start: today, createdBy: .liftTrack) }
            return try card(known(loadingWeeks: 3, on: today, lifeModes: periods)).badge
        }
        #expect(try badge([]) == .deload)
        #expect(try badge([.illness(.systemic)]) == .life(.illness(.systemic)))
        // Only one that keeps the person from training: an injury and a cold are trained around.
        let injury = LifeModeKind.injury(Injury(parts: [InjuredPart(.knee)], severity: .mild))
        #expect(try badge([injury]) == .deload)
        #expect(try badge([.illness(.aboveNeck)]) == .deload)
        let away = LifeModeKind.crunch(CrunchDials(minutesAvailable: 0, equipment: .hotelGym))
        #expect(try badge([away]) == .life(away))
        // Two at once: it's the first of them, as it was entered.
        #expect(try badge([injury, .vacation]) == .life(injury))
    }

    /// A day can be made with six or seven. Here the block's first has the others' lifts as well, so that it always has more than fit.
    @Test func fiveLiftsAtMost() throws {
        let known = known(
            minutes: 120,
            change: { block in
                guard let place = block.days[0].blocks.lastIndex(where: { $0.kind == .accessory }) else { return }
                for slot in block.days.dropFirst().flatMap(\.strengthSlots)
                where !block.days[0].strengthSlots.contains(where: { $0.exerciseID == slot.exerciseID }) {
                    block.days[0].blocks[place].slots.append(slot)
                }
            })
        let plan = try #require(known.plan())
        let lifts = plan.items.filter { $0.role == .main || $0.role == .accessory }.map(\.exerciseID)
        // More than fit, and not everything in the session is a lift.
        #expect(lifts.count > 5)
        #expect(plan.items.count > lifts.count)
        let first: [String] = names(Array(lifts.prefix(5)))
        #expect(try card(known).exercises == first)
        #expect(try card(known, planned: false).exercises.count == 5)
    }

    @Test func noBlockIsNil() throws {
        let known = known()
        let state = LiftState(
            profile: known.profile, settings: known.settings, gym: known.gym, catalog: known.catalog, mesocycles: [], bodyweightKg: 80,
            today: Self.monday, now: Self.monday.at(hour: 12, minute: 0))
        let analysis = Analyst.analyse(state)
        #expect(analysis.next == nil)
        #expect(NextSessionCard(analysis: analysis, plan: nil, minutesWithoutPlan: 47, catalog: known.catalog, today: Self.monday) == nil)
    }

    // MARK: On other days

    /// A lifter's records, which can be asked on any day.
    private struct Records {
        var blocks: [Mesocycle]
        /// The days with a planned session done, from the Monday on.
        var trained: [Int] = []
        var modes: [LifeModePeriod] = []

        var sessions: [SessionRecord] {
            trained.map { offset in
                let start = monday.adding(days: offset).at(hour: 18, minute: 0)
                return SessionRecord(
                    start: start, end: start.addingTimeInterval(3600), title: "A", mesocycleID: blocks[0].id, dayID: blocks[0].days[0].id,
                    exercises: [])
            }
        }

        func card(on day: Day) throws -> NextSessionCard {
            let profile = Fixture.profile()
            let state = LiftState(
                profile: profile, settings: LiftSettings(id: LiftSettings.singletonID), gym: Gym.preset(profile.equipment, unit: .kg),
                catalog: Fixture.catalog, sessions: sessions, mesocycles: blocks, lifeModes: modes, bodyweightKg: 80, today: day,
                now: day.at(hour: 12, minute: 0))
            return try #require(
                NextSessionCard(analysis: Analyst.analyse(state), plan: nil, minutesWithoutPlan: 47, catalog: Fixture.catalog, today: day))
        }

        func readings(on day: Day) throws -> [NextSessionCard.Reading] {
            try card(on: day).readings(mesocycles: blocks, sessions: sessions, lifeModes: modes, today: day)
        }

        /// The same from the Monday on, a line for each: its day, which way the session's has gone, what's done and what stands over it.
        func lines(on offset: Int) throws -> [String] {
            try readings(on: monday.adding(days: offset)).map { reading in
                let day =
                    switch reading.day {
                    case .today: "today"
                    case .next(let day): "next \(day.weekday.rawValue)"
                    case .upNext: "up next"
                    case .past: "past"
                    }
                let badge =
                    switch reading.badge {
                    case .deload: ", deload"
                    case .assessment(let week): ", week \(week)"
                    case .life(let mode): ", \(mode.label)"
                    case nil: ""
                    }
                return "\(monday.days(until: reading.from)): \(day), \(reading.done)\(badge)"
            }
        }
    }

    private func block(_ kind: BlockKind = .standard, start: Int = 0, change: (inout TrainingBlock) -> Void = { _ in }) -> Mesocycle {
        known(kind, start: Self.monday.adding(days: start), loadingWeeks: 3, change: { change(&$0.block) }).mesocycles[0]
    }

    private func mode(_ kind: LifeModeKind, _ start: Int, _ end: Int?) -> LifeModePeriod {
        LifeModePeriod(kind: kind, start: Self.monday.adding(days: start), end: end.map(Self.monday.adding(days:)), createdBy: .liftTrack)
    }

    private static let injury = LifeModeKind.injury(Injury(parts: [InjuredPart(.knee)], severity: .mild))
    private static let ill = LifeModeKind.illness(.systemic).label

    /// Training days are Monday, Tuesday, Thursday and Friday. On the second Monday, with three done in the week before.
    @Test func theDayBeforeHasItsOwnReading() throws {
        let records = Records(blocks: [block(.assessment)], trained: [0, 1, 3])
        #expect(
            try records.lines(on: 7) == ["6: next 1, 3, week 1", "7: today, 0, week 2", "8: past, 0, week 2", "14: past, 0, week 3", "28: past, 0"])
        // Nothing turns between the Saturday and the Sunday, so one reading holds for both.
        #expect(try records.lines(on: 6) == ["5: next 1, 3, week 1", "7: today, 0, week 2", "8: past, 0, week 2", "28: past, 0"])
        // With today's done, the day before has one fewer.
        #expect(
            try records.lines(on: 3) == [
                "2: next 5, 2, week 1", "3: next 5, 3, week 1", "4: today, 3, week 1", "5: past, 3, week 1", "7: past, 0, week 2", "28: past, 0",
            ])
    }

    /// Into the deload on a Monday, out of it into the next block, and a deload that was moved to a Wednesday.
    @Test func theDeloadBeginsAndEndsOnItsOwnDays() throws {
        let records = Records(blocks: [block()])
        #expect(try records.lines(on: 18) == ["17: next 5, 0", "18: today, 0", "19: past, 0", "21: past, 0, deload", "28: past, 0"])
        #expect(try records.lines(on: 25) == ["24: next 5, 0, deload", "25: today, 0, deload", "26: past, 0, deload", "28: past, 0"])
        let next = Records(blocks: [block(), block(.assessment, start: 28)])
        #expect(
            try next.lines(on: 28) == ["27: next 1, 0, deload", "28: today, 0, week 1", "29: past, 0, week 1", "35: past, 0, week 2", "56: past, 0"])
        let moved = Records(blocks: [block { $0.deloadStart = Self.monday.adding(days: 9) }])
        #expect(try moved.lines(on: 8) == ["7: next 2, 0", "8: today, 0", "9: past, 0, deload", "16: past, 0"])
    }

    /// The plan's title has the deload of the day it was made on, and a widget would say it past the deload.
    @Test func theNameIsWithoutTheDeload() throws {
        let deload = try card(known(loadingWeeks: 3, on: Self.monday.adding(days: 21)))
        #expect(deload.title == "\(deload.name) · deload" && deload.badge == .deload)
        let plain = try card(known())
        #expect(plain.title == plain.name)
    }

    /// A trip that isn't over on a Sunday turns the rest of its week into a deload, and a mode can wait behind another: none of it is said
    /// for good.
    @Test func nothingStandsForGoodAfterATrip() throws {
        let midweek = Records(blocks: [block()], modes: [mode(.vacation, 9, 16)])
        #expect(
            try midweek.lines(on: 8) == ["7: next 2, 0", "8: today, 0", "9: past, 0, Vacation", "17: past, 0, deload", "21: past, 0"])
        let crunch = LifeModeKind.crunch(CrunchDials(minutesAvailable: 20, equipment: .hotelGym))
        let behind = Records(blocks: [block()], modes: [mode(crunch, 8, 17), mode(.vacation, 16, 23)])
        #expect(
            try behind.lines(on: 8) == [
                "7: next 2, 0", "8: today, 0", "9: past, 0", "18: past, 0, Vacation", "24: past, 0, deload", "28: past, 0",
            ])
    }

    @Test func aModeIsOverTheDayAfterItsLast() throws {
        // A trip of three days, too short to move the block, that ends on a Sunday.
        let short = Records(blocks: [block()], modes: [mode(.vacation, 4, 6)])
        #expect(try short.lines(on: 5) == ["4: next 1, 0, Vacation", "7: today, 0", "8: past, 0"])
        // One that's still to come, and the day before the first of it.
        #expect(try short.lines(on: 3) == ["2: next 4, 0", "3: today, 0", "4: past, 0, Vacation", "7: past, 0"])
        // On the first of it, which is a training day: where it's still the day before, that one isn't next.
        #expect(try short.lines(on: 4).first == "3: up next, 0")
        // Two at once: what's said is the first of them that's in force.
        let both = Records(blocks: [block()], modes: [mode(Self.injury, 0, 4), mode(.illness(.systemic), 0, 5)])
        let injured = Self.injury.label
        #expect(
            try both.lines(on: 3) == [
                "2: next 4, 0, \(injured)", "3: today, 0, \(injured)", "4: past, 0, \(injured)", "5: past, 0, \(Self.ill)", "6: past, 0",
            ])
    }

    /// The card is out of date in a week or so, but not what kept the person away.
    @Test func theEndOfALongTripIsSaidHoweverFarOff() throws {
        let trip = Records(blocks: [block()], modes: [mode(.vacation, 7, 34)])
        #expect(try trip.lines(on: 8) == ["7: up next, 0, Vacation", "8: today, 0, Vacation", "9: past, 0, Vacation", "35: past, 0"])
        // An illness with no end is said to the last, and a date that a damaged backup has isn't one.
        let ill = Records(blocks: [block()], modes: [mode(.illness(.systemic), 1, nil)])
        #expect(try ill.lines(on: 8) == ["7: next 2, 0, \(Self.ill)", "8: today, 0, \(Self.ill)", "9: past, 0, \(Self.ill)"])
        var damaged = trip
        damaged.modes[0].end = Day(year: 12_000, month: 1, day: 1)
        #expect(try damaged.readings(on: Self.monday.adding(days: 8)).allSatisfy { $0.from.year == 2026 })
    }

    /// Training days are Monday, Tuesday, Thursday and Friday. The day that's named is one the person is home on, in the readings for later
    /// days too, and with none in a week it's just the session.
    @Test func aTripsDaysAreNeverAhead() throws {
        func lines(_ start: Int, _ end: Int, on offset: Int) throws -> [String] {
            try Records(blocks: [block()], modes: [mode(.vacation, start, end)]).lines(on: offset)
        }
        // Over the next training day alone, a Thursday, asked on the Wednesday and on the Thursday itself.
        let short = try lines(3, 3, on: 2)
        #expect(short == ["1: next 5, 0", "3: next 5, 0, Vacation", "4: today, 0", "5: past, 0"])
        let onIt = Array(try lines(3, 3, on: 3).prefix(2))
        #expect(onIt == ["2: up next, 0", "3: today, 0, Vacation"])
        // From tomorrow to a training day, the Friday.
        let toTheFriday = Array(try lines(3, 4, on: 2).prefix(3))
        #expect(toTheFriday == ["1: next 1, 0", "3: next 1, 0, Vacation", "5: next 1, 0"])
        // From tomorrow, and home again only when a week is gone.
        let long = try lines(3, 13, on: 2)
        #expect(long.allSatisfy { $0.contains("up next") } && long.count > 1)
    }

    /// The same over trips of every start and length around each day of two weeks, trained the day before or not.
    @Test func everyDayAheadIsOneAtHome() throws {
        let training: Set<Weekday> = [.monday, .tuesday, .thursday, .friday]
        var (named, none, onIt) = (0, 0, 0)
        for start in 0..<16 {
            for length in [1, 2, 3, 5, 9, 12] {
                let trip = mode(.vacation, start, start + length - 1)
                let records = Records(blocks: [block()], trained: [0, 3], modes: [trip])
                for asked in 0..<14 {
                    let today = Self.monday.adding(days: asked)
                    for reading in try records.readings(on: today) {
                        switch reading.day {
                        case .next(let day):
                            #expect(!trip.contains(day) && training.contains(day.weekday), "away \(start) for \(length), on \(asked): \(day)")
                            named += 1
                        case .upNext: none += 1
                        // A trip's own day is said on that day, and a later one that's said to be today is one at home.
                        case .today: if reading.from > today { #expect(!trip.contains(reading.from)) } else if trip.contains(today) { onIt += 1 }
                        case .past: break
                        }
                    }
                }
            }
        }
        #expect(named > 500 && none > 100 && onIt > 50)
    }

    /// The last of the readings at or before a day, or the first for a day before them, says what the records say when they're asked on that
    /// very day: from the day before to the last there's any use in, for every day of five weeks.
    @Test func eachDayReadsAsItWouldIfAsked() throws {
        let away = LifeModeKind.crunch(CrunchDials(minutesAvailable: 0, equipment: .hotelGym))
        let trained = [0, 1, 3, 4, 7, 10, 11, 15, 21, 22, 24, 29]
        let lifters = [
            Records(blocks: [block()], trained: trained),
            // Its weeks turn on Wednesdays.
            Records(blocks: [block(.assessment, start: 2)], trained: trained),
            Records(blocks: [block(.assessment, start: 0), block(start: 21), block(.assessment, start: 24)], trained: [1, 8]),
            Records(blocks: [block { $0.deloadStart = Self.monday.adding(days: 10) }], trained: trained),
            Records(blocks: [block()], trained: trained, modes: [mode(.vacation, 9, 22)]),
            // Trips that the block goes round: one ends it early, and one it waits for.
            Records(blocks: [block()], trained: trained, modes: [mode(.vacation, 9, 13)]),
            Records(blocks: [block(.assessment)], modes: [mode(.vacation, 1, 7)]),
            Records(
                blocks: [block()],
                modes: [mode(Self.injury, 3, 12), mode(.vacation, 5, 7), mode(away, 8, 17), mode(.illness(.systemic), 20, nil)]),
        ]
        for (who, records) in lifters.enumerated() {
            let asked = try (-1..<45).map { try records.card(on: Self.monday.adding(days: $0)) }
            // Everything that ends is over by then.
            let longAfter = try records.card(on: Self.monday.adding(days: 200)).badge
            for written in 0..<35 {
                let today = Self.monday.adding(days: written)
                let (card, readings) = (asked[written + 1], try records.readings(on: today))
                #expect(readings.first?.from == today.adding(days: -1))
                #expect(zip(readings, readings.dropFirst()).allSatisfy { $0.from < $1.from })
                #expect(
                    readings.count { $0.from <= today.adding(days: 8) } <= 10 && readings.count <= 10 + records.modes.count + records.blocks.count)
                #expect(readings.last?.badge == longAfter, "lifter \(who), \(today) for good")
                // Away for the whole week that comes, it has no day to go by.
                let last = max(card.weekStart.adding(days: 7), (card.day ?? today).adding(days: 1))
                for day in DayRange(today.adding(days: -1), last).days {
                    let reading = try #require(readings.last { $0.from <= day })
                    let then = asked[Self.monday.days(until: day) + 1]
                    #expect(reading.badge == then.badge && reading.done == then.done, "lifter \(who), \(today) on \(day)")
                    #expect(reading.day == NextSessionDay(card.day, isAway: card.isAway, on: day), "lifter \(who), \(today) on \(day)")
                    #expect(reading.minutes == (reading.day == .past ? nil : card.minutes), "lifter \(who), \(today) on \(day)")
                }
            }
        }
    }
}
