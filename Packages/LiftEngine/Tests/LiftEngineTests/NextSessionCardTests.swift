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
        #expect(card.title == plan.title && card.title != next.day.name)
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

    /// No day is made with more than five, but one can be put together with them: here the block's first has the others' lifts as well.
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
}
