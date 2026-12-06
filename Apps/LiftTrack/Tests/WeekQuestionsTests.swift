import Foundation
import LiftEngine
import SystemCore
import SystemStore
import Testing

@testable import LiftTrack

/// The week's questions on Today: answers saved as they're tapped and kept across a relaunch, a
/// regular class logged by Went or let go by Didn't, Done, and the sets the answers add.
@MainActor
@Suite("The week's questions")
struct WeekQuestionsTests {
    /// The week Today asks about, whatever day the tests run on.
    let week = WeekReview.weekAsked(on: .today)

    /// A session of one bench set on a day, saved as a finished session is.
    func session(on day: Day) -> SessionRecord {
        let start = day.at(hour: 7, minute: 0)
        let set = LoggedSet(exerciseID: "barbell-bench-press", date: start, kind: .working, loadKg: 60, reps: 8, targetReps: 8, rating: .orange)
        return SessionRecord(
            start: start, end: start.addingTimeInterval(3600), title: "Upper A",
            exercises: [ExerciseLog(exerciseID: set.exerciseID, sets: [set])])
    }

    /// Onboarded a month ago, with BJJ declared every evening, so the week asked about has classes
    /// whichever day it is.
    func withClasses(_ app: TestApp) throws -> AppModel {
        let model = app.onboarded()
        var profile = try #require(model.profile)
        profile.recurring = [RecurringActivity(activity: .bjj, weekdays: Weekday.allCases, minutes: 90, intensity: 8)]
        model.save(profile: profile)
        var settings = model.settings
        settings.onboardedAt = Date().addingTimeInterval(-30 * 86_400)
        model.save(settings: settings)
        return model
    }

    @Test("Each tap is saved at once and is there after a relaunch; every question answered puts the week away")
    func answers() throws {
        let app = TestApp()
        let model = app.onboarded()
        let held = session(on: week)
        app.store.save(held)
        model.reload()
        let review = try #require(model.analysis?.week)
        #expect(review.week == week && review.sessions.map(\.id) == [held.id] && review.asksRecovered)

        model.answer(review.answers.setting(.hard, for: held.id))
        let relaunched = app.model()
        let kept = try #require(relaunched.analysis?.week)
        #expect(kept.answers.effort(for: held.id) == .hard)

        var all = kept.answers
        all.recovered = .mostly
        relaunched.answer(all)
        #expect(relaunched.analysis?.week == nil)
        #expect(app.model().analysis?.week == nil)
    }

    @Test("Went logs the class as declared, on its day; Didn't lets it go; Done puts the week away")
    func classes() throws {
        let app = TestApp()
        let model = try withClasses(app)
        let review = try #require(model.analysis?.week)
        let first = try #require(review.classes.first)
        #expect(first.day >= week && review.classes.allSatisfy { $0.activity.activity == .bjj })

        model.answer(first, went: true)
        let logged = try #require(model.activities.first { $0.source == .declared(first.activity.id) })
        #expect(logged.day == first.day && logged.minutes == 90 && logged.intensity == 8 && logged.type == .bjj)
        let after = try #require(model.analysis?.week)
        #expect(!after.classes.contains { $0.day == first.day })

        let next = try #require(after.classes.first)
        model.answer(next, went: false)
        #expect(model.analysis?.week?.classes.contains { $0.day == next.day } != true)
        #expect(app.model().analysis?.week?.answers.skipped.contains(next.classDay) == true, "kept after a relaunch")

        if model.analysis?.week != nil {
            model.putWeekAway()
            #expect(model.analysis?.week == nil)
            #expect(app.model().analysis?.week == nil)
        }
    }

    @Test("Two weeks of recovering well give today's session two more work sets")
    func moreSets() throws {
        let app = TestApp()
        let model = app.onboarded()
        let profile = try #require(model.profile)
        // A block of loading that began two Mondays before this week, in place of the assessment.
        let start = Day.today.startOfWeek.adding(days: -14)
        for m in model.mesocycles { app.store.delete(Mesocycle.self, id: m.id) }
        let block = ProgramGenerator.generate(
            model.generatorInput(profile: profile, gym: model.gym, kind: .standard, start: start, loadingWeeks: 5, phase: .assumedMaintenance))
        app.store.save(block)
        let held = [0, 2, 7, 9].map { session(on: start.adding(days: $0)) }
        app.store.save(held)
        model.reload()
        #expect(model.analysis?.volumeSteps == 0)
        let before = try #require(model.plan(minutes: 120))

        for monday in [start, start.adding(days: 7)] {
            var answers = WeekAnswers(week: monday, recovered: .yes)
            for s in held where s.day >= monday && s.day < monday.adding(days: 7) { answers = answers.setting(.aboutRight, for: s.id) }
            model.answer(answers)
        }
        #expect(model.analysis?.volumeSteps == 2)
        let after = try #require(model.plan(minutes: 120))
        // As volume counts them: a rest-pause or drop set is the two sets it stands in for.
        let count = { (plan: SessionPlan) in plan.items.filter(\.isStrength).flatMap(\.workSets).reduce(0) { $0 + $1.volumeSets } }
        #expect(count(after) == count(before) + 2)
        #expect(after.notes.contains { $0.hasPrefix("One more set on ") })
    }
}
