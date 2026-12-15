import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftTrack

/// Looking at another exercise mid-session, in the app: what the page says about doing it now, and
/// that the session in the model only moves when something is done. When the page goes back by itself
/// is LiftEngine's `SessionLookTests`.
@MainActor
@Suite("Looking at another exercise")
struct ExerciseLookTests {
    /// A bench press, then a cable row and a pulldown paired.
    private func session() -> LiveSession {
        func item(_ id: String, _ role: SlotRole, _ block: SessionBlockKind, group: Int? = nil) -> PlannedItem {
            PlannedItem(
                slotID: UUID(), block: block, exerciseID: id, role: role,
                sets: Array(repeating: SetPrescription(kind: .working, loadKg: 60, targetReps: 8, targetRIR: 2), count: 2),
                repRange: RepRange(6, 10), rest: RestPlan(target: 120, minimum: 0, heartRateGuided: false), supersetGroup: group)
        }
        let plan = SessionPlan(
            day: CalendarDay(year: 2026, month: 12, day: 14), title: "Upper A", mesocycleID: nil, dayID: nil, week: 1, deload: false,
            checkIn: false, assessment: false, minimumEffectiveDose: false,
            items: [
                item("barbell-bench-press", .main, .main), item("cable-row", .accessory, .accessory, group: 1),
                item("lat-pulldown", .accessory, .accessory, group: 1),
            ], notes: [], quests: [])
        return LiveSession(plan: plan, device: "iPhone", now: Date(timeIntervalSince1970: 1_797_000_000))
    }

    private func words(_ index: Int, _ live: LiveSession, _ catalog: ExerciseCatalog) -> String? {
        DoNowOffer.of(index, in: live, catalog: catalog)?.words(for: index, in: live, catalog: catalog)
    }

    @Test("What Do this now says it does, or why it isn't offered")
    func doNowWords() {
        let catalog = TestApp().onboarded().catalog
        var live = session()
        func name(_ index: Int) -> String { catalog.resolve(live.items[index].exerciseID).name }
        let (bench, row, pulldown) = (name(0), name(1), name(2))

        #expect(words(0, live, catalog) == nil)
        #expect(words(1, live, catalog) == "A superset with \(pulldown). \(bench) waits until they're done.")
        #expect(words(2, live, catalog) == "A superset with \(row), which goes first. \(bench) waits until they're done.")

        live.doNext(item: 1)
        #expect(words(1, live, catalog) == "A superset with \(row). You alternate, so it comes up by itself.")
        #expect(words(2, live, catalog) == "\(row) waits until it's done.")

        live.skip(item: 1)
        #expect(words(1, live, catalog) == "Skipped. To do it after all, add a set from its menu.")
        live.items[0].sets[0].logged = LoggedSet(exerciseID: "cable-row", loadKg: 60, reps: 8, rating: .orange)
        live.items[0].sets[1].skipped = true
        #expect(words(0, live, catalog) == "Done. Tap a set to correct it.")
    }

    @Test("Looking leaves the session alone; logging, and doing it now, bring the page back to it")
    func lookingThenLogging() throws {
        let model = TestApp().onboarded()
        model.start(try #require(model.plan()))
        let before = try #require(model.live)
        let first = try #require(before.current?.item)
        let other = try #require(before.items.indices.last { $0 != first && before.items[$0].plan.supersetGroup == nil })

        var look = SessionLook()
        look.open(other, in: before)
        #expect(look.shown(in: before) == other)
        #expect(model.live == before)

        model.logNext(1)
        let logged = try #require(model.live)
        #expect(look.shown(in: logged) == logged.current?.item)

        look.open(other, in: logged)
        let id = logged.items[other].id
        model.update { $0.doNext(item: other) }
        let moved = try #require(model.live)
        #expect(look.away(in: moved) == nil)
        #expect(look.shown(in: moved).map { moved.items[$0].id } == id)
    }
}
