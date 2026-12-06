import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// A styled set in the live session: logged once with its parts, corrected and undone as one set,
/// adapted to the ratings before it, straightened on request, carried through a swap, and sent from
/// the Watch with its parts (or without them, by a Watch a version behind).
@Suite("Rest-pause and drop sets in a session")
struct SetStyleSessionTests {
    static let start = Fixture.start.date().addingTimeInterval(18 * 3600)

    /// Each lift done a week ago, so a swap prescribes a weight to lift rather than one to find.
    static let history: [String: [LoggedSet]] = Dictionary(
        grouping: [("seated-leg-curl", 45.0), ("lat-pulldown", 60), ("cable-curl", 20), ("barbell-bench-press", 70), ("leg-press", 120)].flatMap {
            id, kg in
            (0..<3).map { _ in
                LoggedSet(
                    exerciseID: id, date: Fixture.start.adding(days: -7).date(), kind: .working, loadKg: kg, reps: 12, targetReps: 12,
                    rating: .orange)
            }
        }, by: \.exerciseID)

    static let environment = SessionEnvironment(
        catalog: Fixture.catalog, gym: Gym.preset(.fullGym, unit: .kg), trust: TrustState(experience: .experienced),
        phase: NutritionPhase.assumedMaintenance.effects, bodyweightKg: 80, history: history, enduranceScore: 50,
        heartRateGuidedRest: false)

    static let drops = [SetPart(loadKg: 35, reps: 8), SetPart(loadKg: 25, reps: 7)]

    static func set(_ kind: SetKind, _ kg: Double, _ reps: Int, style: SetStyle? = nil, parts: [SetPart]? = nil) -> SetPrescription {
        SetPrescription(kind: kind, loadKg: kg, targetReps: reps, targetRIR: kind == .warmup ? 5 : 0.5, style: style, parts: parts)
    }

    /// A seated leg curl (a warm-up, a straight set at 45 × 12, then a drop set), and a lat pulldown
    /// (a straight set, then rest-pause), each resting a minute and a half.
    func session() -> LiveSession {
        let rest = RestPlan(target: 90, minimum: 0, heartRateGuided: false)
        let curl = PlannedItem(
            slotID: UUID(), block: .accessory, exerciseID: "seated-leg-curl", role: .accessory,
            sets: [Self.set(.warmup, 25, 10), Self.set(.working, 45, 12), Self.set(.working, 45, 12, style: .dropSet, parts: Self.drops)],
            repRange: RepRange(10, 15), rest: rest)
        let bursts = Array(repeating: SetPart(loadKg: 60, reps: 4), count: 3)
        let pulldown = PlannedItem(
            slotID: UUID(), block: .accessory, exerciseID: "lat-pulldown", role: .accessory,
            sets: [Self.set(.working, 60, 12), Self.set(.working, 60, 12, style: .restPause, parts: bursts)],
            repRange: RepRange(10, 15), rest: rest)
        let plan = SessionPlan(
            day: Fixture.start, title: "Pull B", mesocycleID: nil, dayID: nil, week: 3, deload: false, checkIn: false,
            assessment: false, minimumEffectiveDose: false, items: [curl, pulldown], notes: [], quests: [])
        return LiveSession(plan: plan, device: "Test", now: Self.start)
    }

    func at(_ seconds: Double) -> Date { Self.start.addingTimeInterval(seconds) }

    /// The leg curl's warm-up and its straight set at 45 × `reps`, rated, a minute and three minutes in.
    func warmUpAndFirstSet(_ live: inout LiveSession, reps: Int = 12, rating: SetRating? = .orange) {
        live.log(item: 0, set: 0, reps: 10, loadKg: 25, rating: nil, environment: Self.environment, now: at(60))
        live.log(item: 0, set: 1, reps: reps, loadKg: 45, rating: rating, environment: Self.environment, now: at(180))
    }

    func openWork(_ live: LiveSession, item: Int) -> [SetPrescription] {
        live.items[item].sets.filter { $0.isOpen && $0.prescription.kind != .warmup }.map(\.prescription)
    }

    @Test func logsTheStyleAndItsParts() throws {
        var live = session()
        warmUpAndFirstSet(&live)
        let parts = [SetPart(loadKg: 35, reps: 8), SetPart(loadKg: 25, reps: 6)]
        live.log(item: 0, set: 2, reps: 12, loadKg: 45, rating: .orange, parts: parts, environment: Self.environment, now: at(380))
        let logged = try #require(live.items[0].sets[2].logged)
        #expect(logged.style == .dropSet && logged.parts == parts)
        // Logged at its end: the drops' time isn't rest.
        #expect(logged.restBeforeSeconds == 200 - SetStyles.seconds(of: try #require(logged.parts), style: .dropSet))
        #expect(logged.volumeSets == 2)
        // A straight set logs no style, and parts sent for one are dropped: they'd count it as two.
        let straight = try #require(live.items[0].sets[1].logged)
        #expect(straight.style == nil && straight.parts == nil)
        live.log(item: 1, set: 0, reps: 12, loadKg: 60, rating: .orange, parts: parts, environment: Self.environment, now: at(500))
        #expect(live.items[1].sets[0].logged?.parts == nil)
    }

    @Test func undoPutsTheStyledSetBackAsPlanned() throws {
        var live = session()
        warmUpAndFirstSet(&live)
        let before = live
        live.log(item: 0, set: 2, reps: 12, loadKg: 45, rating: .orange, parts: Self.drops, environment: Self.environment, now: at(380))
        #expect(live.undoableSet?.set == 2)
        let undone = live.undoLastSet(now: at(390))
        #expect(undone)
        #expect(live.items == before.items)
        let set = live.items[0].sets[2]
        #expect(set.isOpen && set.prescription.style == .dropSet && set.prescription.parts == before.items[0].sets[2].prescription.parts)
    }

    @Test func editReplacesOrKeepsParts() throws {
        var live = session()
        warmUpAndFirstSet(&live)
        live.log(item: 0, set: 2, reps: 12, loadKg: 45, rating: .orange, parts: Self.drops, environment: Self.environment, now: at(380))
        let fewer = [SetPart(loadKg: 35, reps: 6)]
        live.edit(item: 0, set: 2, reps: 11, loadKg: 45, rating: .red, parts: fewer, environment: Self.environment, now: at(400))
        var logged = try #require(live.items[0].sets[2].logged)
        #expect(logged.parts == fewer && logged.reps == 11 && logged.rating == .red)
        // The rest before follows the parts as corrected.
        #expect(logged.restBeforeSeconds == 200 - SetStyles.seconds(of: fewer, style: .dropSet))
        live.edit(item: 0, set: 2, reps: 12, loadKg: 45, rating: .orange, environment: Self.environment, now: at(410))
        logged = try #require(live.items[0].sets[2].logged)
        #expect(logged.parts == fewer && logged.reps == 12)
        live.edit(item: 0, set: 2, reps: 12, loadKg: 45, rating: .orange, parts: [], environment: Self.environment, now: at(420))
        logged = try #require(live.items[0].sets[2].logged)
        #expect(logged.parts == nil && logged.style == .dropSet && logged.volumeSets == 1)
        #expect(logged.restBeforeSeconds == 200)
    }

    @Test func aRatingBeforeItMovesTheDropsWithTheWeight() throws {
        var live = session()
        warmUpAndFirstSet(&live, reps: 9, rating: .red)
        let adjusted = live.items[0].sets[2].prescription
        let load = try #require(adjusted.loadKg)
        let parts = try #require(adjusted.parts)
        #expect(load < 45)
        #expect(adjusted.style == .dropSet)
        #expect(!parts.isEmpty && parts.allSatisfy { $0.loadKg < load })
        #expect(
            parts.map(\.loadKg)
                == SetStyles.dropLoads(from: load, increments: Self.environment.increments(for: Fixture.catalog.resolve("seated-leg-curl"))))
        // Corrected to the same thing, the open sets are worked out again to the same.
        live.edit(item: 0, set: 1, reps: 9, loadKg: 45, rating: .red, environment: Self.environment, now: at(200))
        #expect(live.items[0].sets[2].prescription == adjusted)
    }

    @Test func aShorterRestReworksTheBurstReps() throws {
        var live = session()
        live.skip(item: 0, now: at(10))
        live.log(item: 1, set: 0, reps: 13, loadKg: 60, rating: .orange, environment: Self.environment, now: at(60))
        let rated = live.items[1].sets[1].prescription
        #expect(rated.style == .restPause)
        #expect(rated.parts == Array(repeating: SetPart(loadKg: 60, reps: SetStyles.burstReps(firstSetReps: rated.targetReps)), count: 3))
        _ = try #require(live.items[1].sets[1].fatigue)
        // The rest skipped after twenty seconds: fewer reps (11 down to 9), and shorter bursts with them.
        live.endRest(now: at(80))
        let shorter = live.items[1].sets[1].prescription
        #expect(shorter.targetReps < rated.targetReps)
        #expect(shorter.style == .restPause && shorter.parts != rated.parts)
        #expect(shorter.parts == Array(repeating: SetPart(loadKg: 60, reps: SetStyles.burstReps(firstSetReps: shorter.targetReps)), count: 3))
    }

    @Test func addASetAfterIsStraight() throws {
        var live = session()
        live.addSet(item: 0, now: at(10))
        let added = try #require(live.items[0].sets.last)
        #expect(added.prescription.style == nil && added.prescription.parts == nil)
        #expect(added.planned?.style == nil && added.planned?.parts == nil)
        #expect(added.prescription.loadKg == 45 && added.prescription.targetReps == 12)
        // A rating before both moves each its own way: the drop set keeps its style, the added set stays straight.
        warmUpAndFirstSet(&live)
        #expect(live.items[0].sets[2].prescription.style == .dropSet)
        let after = try #require(live.items[0].sets.last?.prescription)
        #expect(after.style == nil && after.parts == nil)
    }

    @Test func straightSetsInstead() throws {
        var live = session()
        #expect(!live.canStraightenSets(item: 5) && live.canStraightenSets(item: 0) && live.canStraightenSets(item: 1))
        warmUpAndFirstSet(&live, rating: nil)
        #expect(live.undoableSet != nil)
        live.straightSets(item: 0, now: at(200))
        let open = live.items[0].sets.filter(\.isOpen)
        #expect(open.count == 2 && open.allSatisfy { $0.prescription.style == nil && $0.prescription.targetReps == 12 })
        #expect(open.allSatisfy { $0.prescription.parts == nil && $0.prescription.loadKg == 45 && $0.planned == $0.prescription })
        #expect(!live.canStraightenSets(item: 0) && live.undoableSet == nil)
        #expect(live.updatedAt == at(200))
        // An exercise done has nothing to straighten.
        live.skip(item: 1, now: at(210))
        #expect(!live.canStraightenSets(item: 1))
    }

    @Test func swapKeepsTheStyleWhereItCan() throws {
        var live = session()
        warmUpAndFirstSet(&live)
        live.swap(item: 0, to: Fixture.catalog.resolve("cable-curl"), environment: Self.environment, now: at(200))
        let open = openWork(live, item: 0)
        #expect(open.count == 1)
        let styled = try #require(open.first)
        let load = try #require(styled.loadKg)
        #expect(styled.style == .dropSet && styled.volumeSets == 2)
        #expect(styled.parts?.isEmpty == false && styled.parts?.allSatisfy { $0.loadKg < load } == true)
        // A pulldown swapped for leg press takes rest-pause, its own style.
        live.swap(item: 1, to: Fixture.catalog.resolve("leg-press"), environment: Self.environment, now: at(210))
        #expect(openWork(live, item: 1).map(\.style) == [nil, .restPause])
    }

    @Test func swapToAnUnsafeLiftGivesStraightSets() throws {
        var live = session()
        warmUpAndFirstSet(&live)
        live.swap(item: 0, to: Fixture.catalog.resolve("cable-curl"), environment: Self.environment, now: at(200))
        live.swap(item: 0, to: Fixture.catalog.resolve("barbell-bench-press"), environment: Self.environment, now: at(210))
        let open = openWork(live, item: 0)
        // The drop set stood for two sets: two straight ones take its place.
        #expect(open.count == 2)
        #expect(open.allSatisfy { $0.style == nil && $0.parts == nil && $0.loadKg != nil })
    }

    @Test func theWatchSendsParts() throws {
        var phone = session()
        var watch = MirroredSession(phone, sentAt: Self.start)
        let id = phone.items[0].id
        let parts = [SetPart(loadKg: 35, reps: 9), SetPart(loadKg: 25, reps: 5)]
        _ = watch.make(
            .log(item: id, set: 0, reps: 10, loadKg: 25, rating: nil, seconds: nil, heartRatePeak: nil, parts: nil),
            environment: Self.environment, now: at(60))
        _ = watch.make(
            .log(item: id, set: 1, reps: 12, loadKg: 45, rating: .orange, seconds: nil, heartRatePeak: nil, parts: nil),
            environment: Self.environment, now: at(180))
        _ = watch.make(
            .log(item: id, set: 2, reps: 11, loadKg: 45, rating: .orange, seconds: nil, heartRatePeak: 150, parts: parts),
            environment: Self.environment, now: at(380))
        #expect(watch.pending.count == 3)
        for change in watch.pending { phone.take(change, environment: Self.environment) }
        let logged = try #require(phone.items[0].sets[2].logged)
        #expect(logged.style == .dropSet && logged.parts == parts && logged.reps == 11)
        #expect(logged.restBeforeSeconds == 200 - SetStyles.seconds(of: parts, style: .dropSet))
        let taken = watch.receive(phone.withoutHeartRate, sentAt: at(381), environment: Self.environment)
        #expect(taken && watch.pending.isEmpty && watch.session == phone)
        // Sent again as a correction (both devices logged it), the parts replace the ones logged.
        let fewer = [SetPart(loadKg: 35, reps: 9)]
        _ = watch.make(
            .log(item: id, set: 2, reps: 11, loadKg: 45, rating: .orange, seconds: nil, heartRatePeak: 150, parts: fewer),
            environment: Self.environment, now: at(390))
        for change in watch.pending { phone.take(change, environment: Self.environment) }
        #expect(phone.items[0].sets[2].logged?.parts == fewer)
    }

    @Test func olderWatchLogsTheFirstSetAlone() throws {
        var phone = session()
        let id = phone.items[0].id
        let change = SessionChange(
            .log(item: id, set: 2, reps: 12, loadKg: 45, rating: .orange, seconds: nil, heartRatePeak: nil, parts: Self.drops),
            session: phone.id, sequence: 1, date: at(380))
        // What a Watch a version behind sends: the same change, with no parts in it.
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(change)) as? [String: Any])
        var kind = try #require(json["kind"] as? [String: Any])
        var log = try #require(kind["log"] as? [String: Any])
        let removed = log.removeValue(forKey: "parts")
        #expect(removed != nil)
        kind["log"] = log
        json["kind"] = kind
        let older = try JSONDecoder().decode(SessionChange.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(older.kind == .log(item: id, set: 2, reps: 12, loadKg: 45, rating: .orange, seconds: nil, heartRatePeak: nil, parts: nil))
        let taken = phone.take(older, environment: Self.environment)
        #expect(taken)
        var logged = try #require(phone.items[0].sets[2].logged)
        #expect(logged.style == .dropSet && logged.parts == nil && logged.volumeSets == 1)
        // The phone adds the drops afterwards: two sets' work.
        phone.edit(item: 0, set: 2, reps: 12, loadKg: 45, rating: .orange, parts: Self.drops, environment: Self.environment, now: at(400))
        logged = try #require(phone.items[0].sets[2].logged)
        #expect(logged.parts == Self.drops && logged.volumeSets == 2)
    }

    @Test func aStyledSessionRoundTrips() throws {
        var live = session()
        warmUpAndFirstSet(&live)
        live.log(item: 0, set: 2, reps: 12, loadKg: 45, rating: .orange, parts: Self.drops, environment: Self.environment, now: at(380))
        let decoded = try JSONDecoder().decode(LiveSession.self, from: JSONEncoder().encode(live))
        #expect(decoded == live)
        #expect(decoded.items[0].sets[2].logged?.parts == Self.drops && decoded.items[1].sets[1].prescription.style == .restPause)
    }
}
