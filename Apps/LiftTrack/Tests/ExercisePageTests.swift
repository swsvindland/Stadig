import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftTrack

/// An exercise's page as it reads on iOS. What it decides is ExerciseLibrary's and LiftEngine's, which Android's page asks too: these
/// hold the words here to what they were before that moved.
@MainActor
@Suite("An exercise's page")
struct ExercisePageTests {
    private func exercise(_ id: String) throws -> Exercise { try #require(ExerciseLibrary.byID[id]) }

    private func rows(_ id: String) throws -> [String] { ExerciseFacts.rows(try exercise(id)).map { "\($0.title): \($0.value)" } }

    @Test("A lift's facts say how far to push it, what it costs, its reps and its rest")
    func factsOfALift() throws {
        #expect(
            try rows("barbell-back-squat") == [
                "Failure: Fail with setup", "Whole-body cost: Very high", "Local cost: High", "Stimulus: Very high",
                "Reps: 5–8 for size · 3–6 for strength", "Rest: 2 min", "Also called: Back Squat, Squat",
            ])
        #expect(try rows("db-split-squat").contains("Sides: One at a time"))
        // Held for time, and a lift all the same: its reps and rest, not a set's length.
        #expect(
            try rows("plank") == [
                "Failure: Safe to fail", "Whole-body cost: Low", "Local cost: Low", "Stimulus: High", "Reps: 1 for size · 1 for strength",
                "Rest: 1 min · 1:15 heavy", "Also called: Front Plank, Forearm Plank",
            ])
    }

    @Test("A drill's facts say what it helps, and how long a set is when it's held")
    func factsOfADrill() throws {
        #expect(try rows("wall-slides") == ["Also called: Wall Angels, Forearm Wall Slides", "Also helps: Shoulders, Upper back"])
        #expect(try rows("couch-stretch").first == "Each set: 45 s")
    }

    @Test("The cue gives way to the steps")
    func cue() throws {
        #expect(ExerciseDetailView.cue(try exercise("wall-slides")) == nil)
        let squat = try exercise("barbell-back-squat")
        #expect(ExerciseDetailView.cue(squat) == "Brace, sit down between the hips, and keep the knees tracking over the toes.")
        var quiet = squat
        quiet.cue = ""
        #expect(ExerciseDetailView.cue(quiet) == nil)
    }

    @Test("The line over the name says its part in the block, else what it is")
    func eyebrow() throws {
        let model = TestApp().hardWeek()
        let slots = try #require(model.currentMesocycle).days.flatMap(\.strengthSlots)
        let mains = Set(slots.filter { $0.role == .main }.map(\.exerciseID))
        let main = model.catalog.resolve(try #require(mains.min()))
        let accessory = model.catalog.resolve(try #require(slots.first { $0.role == .accessory && !mains.contains($0.exerciseID) }).exerciseID)
        func line(_ exercise: Exercise) -> String { ExerciseDetailView.eyebrow(exercise, model.standing(of: exercise)) }
        #expect(line(main) == "Main lift · \(main.equipment.label)")
        #expect(line(accessory) == "Accessory · \(accessory.equipment.label)")
        #expect(line(try exercise("wall-slides")) == "Mobility drills · Bodyweight")
        let nowhere = ExerciseStanding(try exercise("leg-press"), block: nil, settings: model.settings, lifeModes: [], today: model.today)
        #expect(ExerciseDetailView.eyebrow(try exercise("leg-press"), nowhere) == "Leg press · Plate-loaded machines")
        #expect(ExerciseDetailView.hasStatus(model.standing(of: main)) && !ExerciseDetailView.hasStatus(nowhere))
        var aside = model.settings
        aside.avoid = ["leg-press"]
        #expect(
            ExerciseDetailView.hasStatus(
                ExerciseStanding(try exercise("leg-press"), block: nil, settings: aside, lifeModes: [], today: model.today)))
    }

    @Test("A line takes two sessions, and the dates under it end in Today only when it does")
    func line() throws {
        let app = TestApp()
        let model = app.hardWeek()
        let lift = try #require(
            model.sessions.first?.exercises.map { model.catalog.resolve($0.exerciseID) }.first { !$0.timed && $0.loadBasis == .external })
        let before = ExerciseDetailContent(exercise: lift, model: model)
        #expect(before.drawsLine && before.points.count == 2)
        #expect(before.scale.count == 3 && !before.scale.contains("Today"))
        let now = Date()
        let set = LoggedSet(exerciseID: lift.id, date: now, kind: .working, loadKg: 45, reps: 10, targetReps: 10, rating: .orange)
        model.keep(SessionRecord(start: now, end: now, title: "Extra", exercises: [ExerciseLog(exerciseID: lift.id, sets: [set])]))
        let after = ExerciseDetailContent(exercise: lift, model: model)
        #expect(after.drawsLine && after.points.count == 3)
        #expect(after.scale.count == 3 && after.scale.last == "Today" && after.scale.first == before.scale.first)

        let once = TestApp().onboarded()
        once.keep(SessionRecord(start: now, end: now, title: "First", exercises: [ExerciseLog(exerciseID: lift.id, sets: [set])]))
        let first = ExerciseDetailContent(exercise: lift, model: once)
        #expect(!first.drawsLine && first.points.count == 1 && first.scale.isEmpty)
    }
}
