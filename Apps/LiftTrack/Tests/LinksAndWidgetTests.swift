import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import SystemStore
import Testing

@testable import LiftTrack

/// The widget's and the Live Activity's links, and the snapshot the widgets draw from.
@MainActor
@Suite("Links and widgets")
struct LinksAndWidgetTests {
    // MARK: Deep links

    @Test("lifttrack://start starts today's session and shows it")
    func startLink() throws {
        let model = TestApp().onboarded()
        let plan = try #require(model.plan())
        model.open(try #require(URL(string: "lifttrack://start")))
        #expect(model.live?.plan.title == plan.title)
        #expect(model.showSession)
    }

    @Test("lifttrack://start with a session running brings that one back rather than starting another")
    func startLinkResumes() throws {
        let model = TestApp().onboarded()
        model.start(try #require(model.plan()))
        model.logNext(2)
        let running = try #require(model.live)
        model.showSession = false
        model.open(try #require(URL(string: "lifttrack://start")))
        #expect(model.live?.id == running.id)
        #expect(model.showSession)
    }

    @Test("lifttrack://session shows the running session, and does nothing without one")
    func sessionLink() throws {
        let model = TestApp().onboarded()
        let link = try #require(URL(string: "lifttrack://session"))
        model.open(link)
        #expect(model.live == nil)
        #expect(!model.showSession)
        model.start(try #require(model.plan()))
        model.showSession = false
        model.open(link)
        #expect(model.showSession)
    }

    @Test("Other links, and links before setup, change nothing")
    func otherLinks() throws {
        let fresh = TestApp().model()
        fresh.open(try #require(URL(string: "lifttrack://start")))
        #expect(fresh.live == nil)
        #expect(!fresh.showSession)

        let model = TestApp().onboarded()
        model.open(try #require(URL(string: "lifttrack://settings")))
        model.open(try #require(URL(string: "https://example.com/start")))
        #expect(model.live == nil)
        #expect(!model.showSession)
    }

    // MARK: Widget snapshot

    @Test("The snapshot is today's session as Today shows it, written where the model was told")
    func snapshotForToday() throws {
        let app = TestApp()
        let model = app.onboarded()
        let snapshot = try #require(WidgetBridge.snapshot(for: model))
        let plan = try #require(model.plan())
        let next = try #require(model.analysis?.next)
        #expect(snapshot.title == plan.title)
        #expect(snapshot.minutes == plan.estimatedMinutes)
        #expect(snapshot.badge == "Assessment week 1")
        #expect(snapshot.day == (next.scheduledToday ? model.today : next.nextDay))
        #expect(snapshot.weekStart == model.today.startOfWeek)
        #expect(snapshot.plannedThisWeek == next.plannedThisWeek)
        #expect(snapshot.exercises.count <= 5)
        #expect(snapshot.exercises == plan.items.filter(\.isStrength).prefix(5).map { model.catalog.resolve($0.exerciseID).name })

        // What the model wrote, in its own folder rather than the App Group.
        var stored = WidgetSnapshot.load(from: app.widgetURL)
        stored.updated = snapshot.updated
        #expect(stored == snapshot)
    }

    /// Onboarded with training days counted from today, so a rest day is one whatever day the test runs on.
    private func onboarded(trainingIn days: [Int], minutes: Int = 60) -> AppModel {
        let model = TestApp().model()
        var profile = TestApp.profile()
        profile.schedule = TrainingSchedule(
            daysPerWeek: days.count, minutesPerSession: minutes, preferredDays: days.map { Day.today.adding(days: $0).weekday })
        model.completeOnboarding(
            profile: profile, settings: LiftSettings(selfReportedPhase: .maintaining, saveToHealth: false), gym: Gym.preset(.fullGym, unit: .kg),
            measurements: BodyMeasurements(day: .today, weightKg: 82, waistCm: 86))
        return model
    }

    /// A block two weeks in, in place of the assessment, whose week of deload begins `days` from today.
    private func block(_ model: AppModel, deloadIn days: Int, change: (inout Mesocycle) -> Void = { _ in }) {
        var block = model.generate(kind: .standard, start: Day.today.adding(days: -14))
        block.block.deloadStart = Day.today.adding(days: days)
        block.block.endOverride = Day.today.adding(days: days + 6)
        change(&block)
        for assessment in model.mesocycles { model.store.delete(Mesocycle.self, id: assessment.id) }
        model.save(block)
    }

    @Test("On a rest day the snapshot is the next training day's session, by its weekday")
    func snapshotOnARestDay() throws {
        let model = onboarded(trainingIn: [2, 4, 5])
        let snapshot = try #require(WidgetBridge.snapshot(for: model))
        let next = Day.today.adding(days: 2)
        #expect(snapshot.day == next)
        #expect(snapshot.detail == "Next: \(next.weekday.name)")
        #expect(snapshot.title == (try #require(model.plan())).title)
        #expect(snapshot.minutes != nil && !snapshot.exercises.isEmpty)
        #expect(snapshot.doneThisWeek == 0 && snapshot.plannedThisWeek == 3)

        // A training day, until its session is done: then the next one, with the week's count.
        let training = onboarded(trainingIn: [0, 3, 5, 6])
        let before = try #require(WidgetBridge.snapshot(for: training))
        #expect(before.day == .today && before.detail == "Today" && before.doneThisWeek == 0)
        training.start(try #require(training.plan()))
        training.logUntilAWorkSet()
        training.finish(feedback: nil)
        let after = try #require(WidgetBridge.snapshot(for: training))
        let following = Day.today.adding(days: 3)
        #expect(after.day == following && after.detail == "Next: \(following.weekday.name)")
        #expect(after.title != before.title)
        #expect(after.doneThisWeek == 1 && after.plannedThisWeek == 4)
        #expect(after.weekStart == Day.today.adding(days: 1 - Day.today.weekday.rawValue))
    }

    @Test("The snapshot's badge is the deload, the assessment's week, or what keeps you from training")
    func snapshotBadges() throws {
        let model = TestApp().onboarded()
        func badge() throws -> String? { try #require(WidgetBridge.snapshot(for: model)).badge }
        #expect(try badge() == "Assessment week 1")
        block(model, deloadIn: 7)
        #expect(try badge() == nil)
        block(model, deloadIn: 0)
        #expect(try badge() == "Deload")
        // Trained around, so the week's own badge stays.
        let injury = LifeModePeriod(kind: .injury(Injury(parts: [InjuredPart(.knee)], severity: .mild)), start: .today, createdBy: .liftTrack)
        #expect(model.save(lifeMode: injury))
        #expect(try badge() == "Deload")
        model.delete(lifeMode: injury.id)
        #expect(model.save(lifeMode: LifeModePeriod(kind: .illness(.systemic), start: .today, createdBy: .liftTrack)))
        #expect(try badge() == "Illness")
    }

    @Test("The assessment's badge counts its weeks from one, and a vacation takes its place")
    func snapshotBadgeOfALaterWeek() throws {
        let model = TestApp().onboarded()
        var assessment = try #require(model.mesocycles.first)
        assessment.block.start = Day.today.adding(days: -9)
        model.save(assessment)
        #expect(try #require(WidgetBridge.snapshot(for: model)).badge == "Assessment week 2")
        #expect(
            model.save(lifeMode: LifeModePeriod(kind: .vacation, start: .today, end: Day.today.adding(days: 6), createdBy: .liftTrack)))
        #expect(try #require(WidgetBridge.snapshot(for: model)).badge == "Vacation")
    }

    /// A day can be made with six or seven. Here the block's first has the others' lifts as well, so that it always has more than fit.
    @Test("The snapshot names the first five lifts of a longer session, and only its lifts")
    func snapshotTakesFiveLifts() throws {
        let model = onboarded(trainingIn: [0, 2, 4], minutes: 120)
        block(model, deloadIn: 7) { block in
            guard let place = block.days[0].blocks.lastIndex(where: { $0.kind == .accessory }) else { return }
            for slot in block.days.dropFirst().flatMap(\.strengthSlots)
            where !block.days[0].strengthSlots.contains(where: { $0.exerciseID == slot.exerciseID }) {
                block.days[0].blocks[place].slots.append(slot)
            }
        }
        let plan = try #require(model.plan())
        let lifts = plan.items.filter { $0.role == .main || $0.role == .accessory }.map { model.catalog.resolve($0.exerciseID).name }
        #expect(lifts.count > 5)
        #expect(lifts.count < plan.items.count)
        #expect(try #require(WidgetBridge.snapshot(for: model)).exercises == Array(lifts.prefix(5)))
    }

    @Test("With a trip from tomorrow, the widget and the Watch name a training day after it, or none when that's more than a week away")
    func beforeATrip() throws {
        let app = TestApp()
        let model = app.onboarded()
        let today = model.today
        // Rests today, whatever day it is, and trains tomorrow and four days on.
        var profile = try #require(model.profile)
        profile.schedule = TrainingSchedule(
            daysPerWeek: 2, minutesPerSession: 60, preferredDays: [1, 4].map { today.adding(days: $0).weekday })
        model.save(profile: profile)
        func weekday(_ days: Int) -> String { Format.day(today.adding(days: days), style: .dateTime.weekday(.wide)) }
        func said() throws -> (widget: WidgetSnapshot, watch: String?) {
            (try #require(WidgetBridge.snapshot(for: model)), try #require(WatchLink.context(for: model)).upNext)
        }
        let name = try #require(model.analysis?.next).day.name
        #expect(try said().widget.detail == "Next: \(weekday(1))" && said().watch == "\(name) on \(weekday(1))")

        let trip = LifeModePeriod(kind: .vacation, start: today.adding(days: 1), end: today.adding(days: 2), createdBy: .liftTrack)
        #expect(model.save(lifeMode: trip))
        #expect(try said().widget.day == today.adding(days: 4) && said().widget.detail == "Next: \(weekday(4))")
        #expect(try said().watch == "\(name) on \(weekday(4))")

        var longer = trip
        longer.end = today.adding(days: 12)
        #expect(model.save(lifeMode: longer))
        let (widget, watch) = try said()
        #expect(widget.day == nil && widget.detail == "Up next" && watch == name)
        // It still holds when the app isn't opened on the trip.
        #expect(widget.reading(on: today.adding(days: 9)).detail == "Up next")
    }

    @Test("On a trip's own training day the widget says Today, and names it to nobody where it's still the day before")
    func onATripsTrainingDay() throws {
        let app = TestApp()
        let model = app.onboarded()
        let today = model.today
        var profile = try #require(model.profile)
        profile.schedule = TrainingSchedule(daysPerWeek: 1, minutesPerSession: 60, preferredDays: [today.weekday])
        model.save(profile: profile)
        let home = try #require(WidgetBridge.snapshot(for: model))
        let weekday = Format.day(today, style: .dateTime.weekday(.wide))
        #expect(home.detail == "Today" && home.reading(on: today.adding(days: -1)).detail == "Next: \(weekday)")

        #expect(model.save(lifeMode: LifeModePeriod(kind: .vacation, start: today, end: today.adding(days: 3), createdBy: .liftTrack)))
        let away = try #require(WidgetBridge.snapshot(for: model))
        #expect(away.detail == "Today" && away.badge == "Vacation" && away.reading(on: today) == away)
        #expect(away.reading(on: today.adding(days: -1)).detail == "Up next")
        #expect(away.reading(on: today.adding(days: 1)).detail == "Open Stadig Lift for today's plan")
    }

    @Test("No snapshot before setup")
    func noSnapshotBeforeSetup() {
        #expect(WidgetBridge.snapshot(for: TestApp().model()) == nil)
    }

    @Test("A snapshot round-trips through its file, and saving the same one again reports no change")
    func snapshotRoundTrip() throws {
        let url = URL.temporaryDirectory.appending(path: "widget-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        var snapshot = WidgetSnapshot.sample
        snapshot.day = Day(year: 2026, month: 10, day: 19)
        snapshot.weekStart = Day(year: 2026, month: 10, day: 19)
        #expect(snapshot.save(to: url))
        #expect(WidgetSnapshot.load(from: url) == snapshot)
        var later = snapshot
        later.updated = snapshot.updated.addingTimeInterval(60)
        #expect(!later.save(to: url))
        #expect(WidgetSnapshot.load(from: url.appending(path: "missing")) == .empty)
    }

    @Test("A snapshot written before it had a day still reads")
    func olderSnapshotDecodes() throws {
        let json = #"{"title":"Upper A","detail":"Today","exercises":[],"doneThisWeek":1,"plannedThisWeek":4,"updated":0}"#
        let snapshot = try JSONDecoder().decode(WidgetSnapshot.self, from: Data(json.utf8))
        #expect(snapshot.day == nil)
        #expect(snapshot.reading(on: Day(year: 2026, month: 10, day: 20)).detail == "Today")
    }

    @Test("The iPhone widget reads the session's day against the day it's drawn on")
    func readingOnADay() {
        let monday = Day(year: 2026, month: 10, day: 19)
        var snapshot = WidgetSnapshot.sample
        snapshot.day = monday.adding(days: 2)
        snapshot.weekStart = monday
        snapshot.doneThisWeek = 2
        #expect(snapshot.reading(on: monday).detail == "Next: Wednesday")
        #expect(snapshot.reading(on: monday.adding(days: 2)).detail == "Today")
        let late = snapshot.reading(on: monday.adding(days: 3))
        #expect(late.detail == "Open Stadig Lift for today's plan")
        #expect(late.minutes == nil)
        #expect(late.doneThisWeek == 2)
        // A new week starts the count again.
        #expect(snapshot.reading(on: monday.adding(days: 7)).doneThisWeek == 0)
    }

    /// The day it's for and the week it counts turn on days of their own: the session is next week's, so the count starts again
    /// before its day has come.
    @Test("The iPhone widget on each day of three weeks")
    func readingEveryDayForThreeWeeks() {
        let monday = Day(year: 2026, month: 10, day: 19)
        func readings(_ snapshot: WidgetSnapshot) -> [String] {
            (0..<21).map { offset in
                let shown = snapshot.reading(on: monday.adding(days: offset))
                // What it doesn't change it leaves as it was written.
                #expect(shown.title == snapshot.title && shown.exercises == snapshot.exercises && shown.badge == snapshot.badge)
                return "\(shown.detail), \(shown.doneThisWeek) done, \(shown.minutes.map { "\($0) min" } ?? "no time")"
            }
        }
        var snapshot = WidgetSnapshot.sample
        snapshot.badge = "Deload"
        snapshot.minutes = 57
        snapshot.weekStart = monday
        snapshot.doneThisWeek = 2
        snapshot.day = monday.adding(days: 8)
        #expect(
            readings(snapshot)
                == Array(repeating: "Next: Tuesday, 2 done, 57 min", count: 7) + ["Next: Tuesday, 0 done, 57 min", "Today, 0 done, 57 min"]
                + Array(repeating: "Open Stadig Lift for today's plan, 0 done, no time", count: 12))

        // This week's: its day is gone while the week still counts.
        snapshot.day = monday.adding(days: 1)
        #expect(
            readings(snapshot)
                == ["Next: Tuesday, 2 done, 57 min", "Today, 2 done, 57 min"]
                + Array(repeating: "Open Stadig Lift for today's plan, 2 done, no time", count: 5)
                + Array(repeating: "Open Stadig Lift for today's plan, 0 done, no time", count: 14))

        // With no day it never passes, and its words are the ones it was written with.
        snapshot.day = nil
        snapshot.detail = "Up next"
        #expect(
            readings(snapshot) == Array(repeating: "Up next, 2 done, 57 min", count: 7) + Array(repeating: "Up next, 0 done, 57 min", count: 14))

        // One from before the week was written counts for good.
        snapshot.weekStart = nil
        #expect(readings(snapshot) == Array(repeating: "Up next, 2 done, 57 min", count: 21))
    }

    @Test("The Watch complication's count starts again with the week, but only once its day has gone by")
    func shownAcrossTheWeek() {
        let monday = Day(year: 2026, month: 10, day: 19)
        var snapshot = WidgetSnapshot.sample
        snapshot.detail = "Rest day"
        snapshot.weekStart = monday
        snapshot.doneThisWeek = 3
        snapshot.day = monday.adding(days: 8)
        for offset in 0...8 { #expect(snapshot.shown(on: monday.adding(days: offset)) == snapshot) }
        #expect(snapshot.shown(on: monday.adding(days: 9)).doneThisWeek == 0)
        snapshot.day = monday.adding(days: 1)
        #expect(snapshot.shown(on: monday.adding(days: 6)).doneThisWeek == 3)
        #expect(snapshot.shown(on: monday.adding(days: 7)).doneThisWeek == 0)
    }

    @Test("The Watch complication keeps its own wording until its day has gone by")
    func shownOnADay() {
        let monday = Day(year: 2026, month: 10, day: 19)
        var snapshot = WidgetSnapshot.sample
        snapshot.detail = "Done today"
        snapshot.day = monday
        #expect(snapshot.shown(on: monday) == snapshot)
        let tuesday = snapshot.shown(on: monday.adding(days: 1))
        #expect(tuesday.detail == "Open Stadig Lift on iPhone")
        #expect(tuesday.exercises.isEmpty)
        #expect(tuesday.minutes == nil)
        #expect(tuesday.badge == nil)
        #expect(tuesday.title == snapshot.title)
        var inProgress = snapshot
        inProgress.day = nil
        #expect(inProgress.shown(on: monday.adding(days: 5)) == inProgress)
    }
}
