import ExerciseLibrary
import SystemCore
import Testing

@testable import LiftEngine

/// What the life-mode editor opens on, when a period can be ended, and what ending it does.
@Suite("Editing a life mode")
struct LifeModeEditingTests {
    /// A Wednesday.
    let today = Day(year: 2026, month: 12, day: 16)
    let knee = Injury(parts: [InjuredPart(.knee, side: .left)], severity: .mild)

    private func december(_ day: Int) -> Day { Day(year: 2026, month: 12, day: day) }

    private func period(_ kind: LifeModeKind, from start: Int, to end: Int? = nil) -> LifeModePeriod {
        LifeModePeriod(kind: kind, start: december(start), end: end.map(december), createdBy: .macroTrack)
    }

    @Test func newPeriodsOpenAsTheEditorsDo() {
        func opened(_ choice: LifeModeChoice, by app: AppID = .liftTrack) -> LifeModePeriod { choice.newPeriod(today: today, app: app) }
        let vacation = opened(.vacation)
        #expect(vacation.kind == .vacation && vacation.start == december(23) && vacation.end == december(29))
        let crunch = opened(.crunch)
        #expect(crunch.kind == .crunch(CrunchDials()) && crunch.start == today && crunch.end == december(22))
        let injury = opened(.injury)
        #expect(injury.kind == .injury(Injury(parts: [], severity: .mild)) && injury.start == today && injury.end == nil)
        #expect(!injury.isValid, "nothing to save until it says where")
        let illness = opened(.illness)
        #expect(illness.kind == .illness(.aboveNeck) && illness.start == today && illness.end == nil)
        for choice in LifeModeChoice.allCases {
            #expect(opened(choice).createdBy == .liftTrack && opened(choice, by: .macroTrack).createdBy == .macroTrack, "\(choice)")
        }
    }

    @Test func everyKindIsTheChoiceItWasMadeFrom() {
        #expect(LifeModeChoice(.vacation) == .vacation)
        #expect(LifeModeChoice(.crunch(CrunchDials(minutesAvailable: 0))) == .crunch)
        #expect(LifeModeChoice(.injury(knee)) == .injury)
        #expect(LifeModeChoice(.illness(.systemic)) == .illness)
    }

    @Test func onlyAStartedPeriodCanEnd() {
        #expect(period(.vacation, from: 10, to: 20).canEnd(today: today))
        #expect(period(.vacation, from: 16, to: 20).canEnd(today: today), "from its first day")
        #expect(period(.vacation, from: 10, to: 16).canEnd(today: today), "to its last")
        #expect(period(.injury(knee), from: 1).canEnd(today: today))
        #expect(!period(.vacation, from: 17, to: 20).canEnd(today: today), "still to come: deleted instead")
        #expect(!period(.vacation, from: 1, to: 15).canEnd(today: today), "over")
    }

    @Test func endingEndsYesterday() {
        for kind in [LifeModeKind.vacation, .crunch(CrunchDials()), .injury(knee), .illness(.aboveNeck)] {
            let started = period(kind, from: 10, to: 20)
            var ended = started
            ended.end = december(15)
            #expect(started.ending(today: today) == .ends(ended), "\(kind.label)")
        }
        // Started yesterday, so yesterday is all of it.
        guard case .ends(let ended) = period(.vacation, from: 15, to: 20).ending(today: today) else {
            Issue.record("a day of vacation is kept")
            return
        }
        #expect(ended.start == december(15) && ended.end == december(15))
    }

    @Test func endingOnTheFirstDay() {
        #expect(period(.vacation, from: 16, to: 22).ending(today: today) == .callsOff)
        #expect(period(.crunch(CrunchDials()), from: 16, to: 22).ending(today: today) == .callsOff)
        for kind in [LifeModeKind.injury(knee), .illness(.systemic)] {
            let started = period(kind, from: 16)
            var ended = started
            ended.end = today
            #expect(started.ending(today: today) == .ends(ended), "\(kind.label) keeps today, and the way back starts tomorrow")
        }
    }

    @Test func crunchMinutesAreTheEditors() {
        #expect(LifeModeChoice.crunchMinutes == [0, 15, 20, 30, 45])
        #expect(LifeModeChoice.crunchMinutes.contains(CrunchDials().minutesAvailable), "a new crunch opens on one of them")
    }

    @Test func aKneeSetsAsideSquatsNotPresses() {
        let aside = knee.setAside(from: Fixture.catalog)
        let ids = Set(aside.map(\.id))
        #expect(ids.contains("barbell-back-squat") && !ids.contains("barbell-bench-press"))
        var allowed = knee
        allowed.allowed = ["barbell-back-squat"]
        #expect(allowed.setAside(from: Fixture.catalog).count == aside.count - 1, "added back by hand")

        // A severe one rules out cardio and drills too, which the editor doesn't count.
        let severe = Injury(parts: [InjuredPart(.knee)], severity: .severe)
        let others = Fixture.catalog.all.filter { $0.kind != .strength && severe.excludes($0) }
        #expect(!others.isEmpty)
        for exercise in severe.setAside(from: Fixture.catalog) { #expect(exercise.kind == .strength, "\(exercise.id)") }
    }

    // MARK: Changes to its exercises that aren't saved yet

    let squat = "barbell-back-squat"

    private func change(_ id: String, out: Bool) -> Injury.Change { Injury.Change(exerciseID: id, out: out) }

    @Test func changesGoOverTheListsThereAre() {
        var stored = knee
        (stored.allowed, stored.removed) = (["leg-press", "a"], ["db-curl", "b"])
        #expect(stored.applying([]) == stored)
        let changed = stored.applying([change(squat, out: false), change("db-curl", out: false), change("leg-press", out: true)])
        #expect(changed.allowed == ["a", squat, "db-curl"] && changed.removed == ["b", "leg-press"])
        #expect(changed.applying([change(squat, out: false)]).allowed.count == 3, "one that's so already is there once")
        #expect(changed.parts == stored.parts && changed.severity == stored.severity)
    }

    @Test func aTapTurnsWhatTheListShows() throws {
        let (lift, spared) = (try #require(Fixture.catalog[squat]), try #require(Fixture.catalog["barbell-bench-press"]))
        let once = knee.tapping(lift, after: [])
        #expect(once == [change(squat, out: false)], "the filter had it out")
        #expect(knee.tapping(spared, after: once) == [change(squat, out: false), change(spared.id, out: true)])
        // Tapped again it's set aside by hand, as it is on iOS, and there's one change for it.
        #expect(knee.tapping(lift, after: knee.tapping(spared, after: once)) == [change(spared.id, out: true), change(squat, out: true)])
        var allowed = knee
        allowed.allowed = [squat]
        #expect(allowed.tapping(lift, after: []) == [change(squat, out: true)], "over what's stored")
    }

    /// Taps end up as the same two lists that iOS's editor makes of them at once.
    @Test func tapsEndAsTheEditorsDo() throws {
        let taps = try [squat, "leg-press", "barbell-bench-press", squat, "leg-press", squat].map { try #require(Fixture.catalog[$0]) }
        var (editor, changes) = (knee, [Injury.Change]())
        for exercise in taps {
            editor.toggleOverride(for: exercise)
            changes = knee.tapping(exercise, after: changes)
            #expect(knee.applying(changes) == editor)
        }
    }
}
