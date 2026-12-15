import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// Another machine for today's cardio: what it asks, what's offered and when.
@Suite("Swapping a cardio piece")
struct CardioSwapTests {
    static let stairs = "stairmaster-zone-2"
    static let bike = "bike-zone-2"
    static let rower = "rower-zone-2"

    let planning = CardioPlanningTests()

    func exercise(_ id: String) -> Exercise { Fixture.catalog.resolve(id) }

    var logs: [ConditioningLog] {
        [planning.log(8, 110, minutes: 14), planning.log(Self.bike, 9, 5000, minutes: 12)]
    }

    var environment: SessionEnvironment {
        var environment = DockSupport.environment
        environment.cardio = Dictionary(grouping: logs, by: \.exerciseID)
        return environment
    }

    /// A planned session, and where its cardio is.
    func session(on day: Day = Fixture.start, logs: [ConditioningLog]? = nil, life: LifeModeEffects = .init(), slices: [Int] = [20]) throws -> (
        live: LiveSession, cardio: Int
    ) {
        let context = planning.context(cardio: logs ?? self.logs, life: life)
        let live = LiveSession(plan: planning.plan(planning.block(slices: slices), on: day, context), device: "Test", now: DockSupport.start)
        return (live, try #require(live.items.firstIndex { $0.plan.conditioning != nil }))
    }

    func plan(_ id: String, easy: Bool = false, slice: Int = 20) -> ConditioningPlan {
        CardioProgression.plan(
            for: exercise(id), slice: slice, window: 10...20, easy: easy, logs: logs.filter { $0.exerciseID == id }, distance: .km)
    }

    @Test func swappingAsksTheOtherMachinesTarget() throws {
        var (live, index) = try session()
        let before = live.items[index]
        #expect(before.plan.conditioning?.target?.numbers == CardioNumbers(intensity: 8, amount: 120))

        live.swap(item: index, to: exercise(Self.bike), environment: environment, now: DockSupport.at(60))
        let onTheBike = live.items[index]
        #expect(onTheBike.exerciseID == Self.bike && onTheBike.plan.substitutedFor == Self.stairs && onTheBike.id == before.id)
        #expect(onTheBike.plan.conditioning == plan(Self.bike) && onTheBike.plan.conditioning?.target?.kind == .progress)
        #expect(onTheBike.plan.conditioning?.target?.numbers == CardioNumbers(intensity: 9, amount: 5500))
        // One piece to log, as long as it takes, and not the set the clock was for.
        let minutes = try #require(onTheBike.plan.conditioning?.minutes)
        #expect(onTheBike.sets.map(\.prescription.seconds) == [minutes * 60] && onTheBike.plan.seconds == minutes * 60)
        #expect(onTheBike.sets[0].id != before.sets[0].id && onTheBike.sets[0].isOpen && live.updatedAt == DockSupport.at(60))

        // Never used, so it asks for a baseline; and back on the StairMaster it's as it was.
        live.swap(item: index, to: exercise(Self.rower), environment: environment)
        #expect(live.items[index].plan.conditioning?.target?.kind == .baseline && live.items[index].plan.conditioning?.minutes == 20)
        #expect(live.items[index].plan.substitutedFor == Self.stairs)
        live.swap(item: index, to: exercise(Self.stairs), environment: environment)
        #expect(live.items[index].plan.conditioning == before.plan.conditioning && live.items[index].plan.substitutedFor == nil)

        live.swap(item: index, to: exercise(Self.bike), environment: environment)
        let kept = try JSONDecoder().decode(LiveSession.self, from: JSONEncoder().encode(live))
        #expect(kept.items[index] == live.items[index])
        // It's logged as the bike's, against what the bike asked.
        live.logConditioning(
            item: index, minutes: 14, averageHeartRate: nil, zoneMinutes: [:],
            result: CardioResult(numbers: CardioNumbers(intensity: 9, amount: 5500), rating: .orange))
        let log = live.items[index].conditioning
        #expect(log?.exerciseID == Self.bike && log?.asked == CardioNumbers(intensity: 9, amount: 5500) && log?.counts == true)
    }

    @Test func theMachineItHasIsNoSwap() throws {
        var (live, index) = try session()
        for id in [Self.stairs, Self.bike] {
            live.swap(item: index, to: exercise(id), environment: environment, now: DockSupport.at(60))
            let before = live
            live.swap(item: index, to: exercise(id), environment: environment, now: DockSupport.at(90))
            #expect(live == before, "\(id)")
        }
    }

    /// The phone and the Watch each make the swap on their own copy, and the clock goes by the set's id.
    @Test func theSameSwapMakesTheSameSet() throws {
        let (live, index) = try session()
        var (phone, watch) = (live, live)
        phone.swap(item: index, to: exercise(Self.bike), environment: environment, now: DockSupport.at(60))
        let change = watch.apply(.swap(item: live.items[index].id, to: Self.bike), environment: environment, now: DockSupport.at(60))
        #expect(change && phone.items[index].sets == watch.items[index].sets && phone == watch)
        // Back on a machine it's a new piece, however often they go back and forth: its clock was put away with the swap.
        var ids = [live.items[index].id, live.items[index].sets[0].id, phone.items[index].sets[0].id]
        for id in [Self.rower, Self.bike, Self.rower, Self.bike, Self.stairs, Self.bike] {
            phone.swap(item: index, to: exercise(id), environment: environment, now: DockSupport.at(70))
            watch.swap(item: index, to: exercise(id), environment: environment, now: DockSupport.at(70))
            #expect(phone.items[index].sets == watch.items[index].sets)
            ids.append(phone.items[index].sets[0].id)
        }
        #expect(Set(ids).count == ids.count)
    }

    @Test func theSliceStaysTheDays() throws {
        // Eleven minutes, where the other days' twenty keep the window's top.
        var (live, index) = try session(slices: [11, 20])
        live.swap(item: index, to: exercise(Self.bike), environment: environment)
        let piece = try #require(live.items[index].plan.conditioning)
        #expect(piece == plan(Self.bike, slice: 11) && piece.target?.kind == .held && piece.minutes == 11)
    }

    @Test func anEasyWeeksSwapIsEasy() throws {
        var back = LifeModeEffects()
        back.reentry = true
        let deload = planning.deload(planning.block())
        for (day, life) in [(deload, LifeModeEffects()), (Fixture.start, back)] {
            // A day with room, and one with no more than the window's bottom, whose pieces are no shorter for being easy.
            for slice in [20, 10] {
                // From a target, and from a first time, which asks for none.
                for before in [logs, []] {
                    var (live, index) = try session(on: day, logs: before, life: life, slices: [slice, 20])
                    // Saved and read back, as it is when the app is opened again.
                    live = try JSONDecoder().decode(LiveSession.self, from: JSONEncoder().encode(live))
                    live.swap(item: index, to: exercise(Self.bike), environment: environment)
                    #expect(live.items[index].plan.conditioning == plan(Self.bike, easy: true, slice: slice))
                    #expect(live.items[index].plan.conditioning?.target?.kind == .easy)
                    // By way of a machine never used, and of intervals, which ask for rounds the first time.
                    for id in [Self.rower, "stairmaster-intervals"] {
                        live.swap(item: index, to: exercise(id), environment: environment)
                        #expect(live.items[index].plan.conditioning?.target?.kind == .baseline && live.items[index].plan.conditioning?.minutes == 10)
                        live.swap(item: index, to: exercise(Self.bike), environment: environment)
                        #expect(live.items[index].plan.conditioning?.target?.kind == .easy, "\(slice) min, by way of \(id)")
                    }
                }
            }
        }
        // Any other week, short pieces or not, asks what it would.
        var (usual, at) = try session(slices: [10, 20])
        usual.swap(item: at, to: exercise(Self.bike), environment: environment)
        #expect(usual.items[at].plan.conditioning == plan(Self.bike, slice: 10))
    }

    /// Planned by the version before, or in an easy week with nothing steady on the machine: no target to take the window from.
    @Test func aPieceWithNoTargetCanBeSwapped() throws {
        func swapped(_ id: String, _ piece: ConditioningPlan, on day: Day = Fixture.start) throws -> ConditioningPlan {
            var (live, index) = try session(on: day)
            live.items[index].exerciseID = id
            live.items[index].plan.conditioning = piece
            live.swap(item: index, to: exercise(Self.bike), environment: environment)
            return try #require(live.items[index].plan.conditioning)
        }
        let before = try swapped(Self.stairs, ConditioningPlan(minutes: 20, zones: 2...2, style: .steady))
        #expect(before == plan(Self.bike))
        let easy = try swapped(
            "stairmaster-intervals", ConditioningPlan(minutes: 10, zones: 2...2, style: .steady), on: planning.deload(planning.block()))
        #expect(easy.target?.kind == .easy && easy.minutes <= 10)
    }

    @Test func aLoggedPieceOffersNoSwap() throws {
        let catalog = Fixture.catalog
        var (live, index) = try session()
        #expect(ItemOptions.of(index, in: live, current: false, catalog: catalog).swap)
        var skipped = live
        skipped.skip(item: index)
        live.logConditioning(item: index, minutes: 15, averageHeartRate: nil, zoneMinutes: [:])
        for done in [live, skipped] {
            #expect(!ItemOptions.of(index, in: done, current: false, catalog: catalog).swap)
            // A swap from the Watch that the phone's log got ahead of.
            var after = done
            let changed = after.apply(.swap(item: done.items[index].id, to: Self.bike), environment: environment)
            #expect(!changed)
            after.swap(item: index, to: exercise(Self.bike), environment: environment)
            #expect(after == done)
        }
        // A lift isn't a stand-in for it.
        var (open, at) = try session()
        let before = open
        open.swap(item: at, to: exercise("leg-press"), environment: environment)
        #expect(open == before)
    }

    @Test func theWatchCanSwapItToo() throws {
        var (live, index) = try session()
        let changed = live.apply(.swap(item: live.items[index].id, to: Self.bike), environment: environment)
        #expect(changed && live.items[index].plan.conditioning == plan(Self.bike))
    }

    // MARK: What's offered

    @Test func theOptionsAreTheGymsCardio() {
        func options(_ query: String, avoid: Set<String> = [], gym: Gym = DockSupport.gym) -> [String] {
            SwapOptions.options(
                for: exercise(Self.stairs), query: query, catalog: Fixture.catalog, availability: gym.availability, injuries: [], avoid: avoid
            ).map(\.id)
        }
        let best = options("")
        #expect(best.contains(Self.bike) && best.contains(Self.rower) && !best.contains(Self.stairs))
        #expect((best + options("row") + options("bike")).allSatisfy { exercise($0).kind == .conditioning })
        #expect(options("row").first == Self.rower && options("bench press").isEmpty)
        #expect(!options("", avoid: [Self.bike]).contains(Self.bike))
        let home = options("", gym: Gym.preset(.bodyweightOnly, unit: .kg)) + options("bike", gym: Gym.preset(.bodyweightOnly, unit: .kg))
        #expect(home.contains("brisk-walk") && !home.contains(Self.bike))
    }

    @Test func theReasonSaysHowItsDone() {
        func line(_ id: String, _ replacing: String, _ injuries: [Injury] = []) -> String {
            SwapReason.line(for: exercise(id), replacing: exercise(replacing), injuries: injuries)
        }
        #expect(line(Self.rower, Self.stairs) == "Steady · Rower")
        #expect(line("rower-500m-repeats", "stairmaster-intervals") == "Intervals · Rower")
        #expect(line(Self.bike, "rower-500m-repeats").hasPrefix("Steady · Bike"))
        let ankle = Injury(parts: [InjuredPart(.ankle)], severity: .mild)
        #expect(line(Self.rower, Self.stairs, [ankle]) == "Steady · Rower · Easier on your ankle")
    }
}
