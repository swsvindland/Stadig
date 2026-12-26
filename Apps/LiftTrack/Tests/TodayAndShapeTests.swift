import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import SystemStore
import Testing

@testable import LiftTrack

/// What Today's week strip, the session's dock and Your shape read from the model.
@MainActor
struct TodayAndShapeTests {
    @Test("The week strip is this week from Monday, with today and the training days still to come")
    func weekStrip() {
        let model = TestApp().onboarded()
        let days = model.weekStrip
        #expect(days.count == 7)
        #expect(days.first?.day.weekday == .monday)
        #expect(days.filter(\.isToday).map(\.day) == [model.today])
        let training = Set(model.profile?.schedule.trainingDays ?? [])
        for day in days {
            #expect(day.planned == (!day.trained && day.day >= model.today && training.contains(day.day.weekday)), "\(day.day)")
        }
    }

    @Test("Today's card counts the session's lifting sets, as the summary does, not its drills")
    func todaysSetsAreLiftingSets() throws {
        let model = TestApp().model()
        SampleData.seedIfEmpty(model)
        let plan = try #require(model.plan())
        let lifting = plan.items.filter(\.isStrength).flatMap(\.workSets).reduce(0) { $0 + $1.volumeSets }
        #expect(lifting > 0)
        #expect(plan.items.contains { !$0.isStrength && !$0.workSets.isEmpty }, "the sample's session has drills with sets of their own")
        #expect(HeroLine.contents(plan: plan, catalog: model.catalog).hasSuffix("· \(lifting) sets"))
    }

    @Test("Today's card says a rest-pause or drop set, and counts it as the two sets it stands in for")
    func todaysCardSaysTheStyle() throws {
        let model = TestApp().hardWeek()
        let plan = try #require(model.plan())
        let item = try #require(plan.items.first { $0.workSets.contains { $0.style != nil } })
        let style = try #require(item.workSets.compactMap(\.style).first)
        let first = try #require(item.workSets.first)
        let sets = item.workSets.reduce(0) { $0 + $1.volumeSets }
        let line = try #require(SessionContents.line(item, exercise: model.catalog.resolve(item.exerciseID), unit: .kg))
        #expect(line.hasPrefix(SetStyles.summary(sets: sets, reps: "\(first.targetReps)", style: style)))

        let lifts = plan.items.filter(\.isStrength)
        let lifting = lifts.flatMap(\.workSets).reduce(0) { $0 + $1.volumeSets }
        #expect(lifting > lifts.reduce(0) { $0 + $1.workSets.count }, "a styled set counts twice")
        #expect(HeroLine.contents(plan: plan, catalog: model.catalog).hasSuffix("· \(lifting) sets"))
    }

    /// The words of a row under "In today's session", letter for letter.
    @Test("A lift in today's session is its sets and its first weight")
    func aLiftInTodaysSession() {
        let catalog = ExerciseCatalog()
        func line(_ id: String, _ sets: [SetPrescription], unit: WeightUnit = .kg) -> String? {
            let item = PlannedItem(
                slotID: nil, block: .main, exerciseID: id, role: .main, sets: sets, repRange: RepRange(6, 8),
                rest: RestPlan(target: 120, minimum: 60, heartRateGuided: false))
            return SessionContents.line(item, exercise: catalog.resolve(id), unit: unit)
        }
        func sets(_ count: Int, _ kg: Double?, _ reps: Int, seconds: Int? = nil, kind: SetKind = .working) -> [SetPrescription] {
            (0..<count).map { _ in SetPrescription(kind: kind, loadKg: kg, targetReps: reps, targetRIR: 2, seconds: seconds) }
        }
        let bench = "barbell-bench-press"
        #expect(line(bench, sets(2, 40, 8, kind: .warmup) + sets(3, 70, 7)) == "3 × 7 · 70 kg")
        #expect(line(bench, sets(3, 45.359237, 7), unit: .lb) == "3 × 7 · 100 lb")
        #expect(line(bench, sets(1, 65, 9) + sets(2, 70, 7)) == "3 × 9 · 65 kg", "the first set's reps and weight speak for all")
        #expect(line(bench, sets(3, nil, 8)) == "3 × 8", "no weight to work from yet")
        #expect(line("db-curl", sets(3, 12, 10)) == "3 × 10 · 12 kg each")
        #expect(line("pull-up", sets(3, 0, 6)) == "3 × 6 · Bodyweight")
        #expect(line("pull-up", sets(3, 10, 6)) == "3 × 6 · +10 kg")

        // Fast sets are said after, and a set in a style is the two it stands in for.
        #expect(line(bench, sets(3, 80, 5) + sets(2, 60, 3, kind: .fast)) == "3 × 5, then 2 fast · 80 kg")
        var drop = sets(2, 45, 12)
        drop[1].style = .dropSet
        #expect(line("seated-leg-curl", drop) == "2 × 12, then a drop set · 45 kg")
        #expect(line("seated-leg-curl", drop + sets(2, 30, 3, kind: .fast)) == "2 × 12, then a drop set · 45 kg")

        // Held for a time, whatever weight the set has; and nothing for an exercise that takes none.
        #expect(line("plank", sets(3, nil, 1, seconds: 45)) == "3 × 45 s")
        #expect(line("plank", sets(2, 10, 1, seconds: 90)) == "2 × 1:30")
        #expect(line("band-row", sets(3, 20, 10)) == "3 × 10")
        #expect(line(bench, sets(2, 40, 8, kind: .warmup)) == nil, "no work sets")
        #expect(line(bench, []) == nil)
    }

    /// The session's rows: what an exercise is while it's still to do, and how far along it is.
    @Test("An exercise in the session says its cardio, its block or how many of its sets are done")
    func anExerciseInTheSession() {
        #expect(Format.words(ItemLine.conditioning("20 min · steady"), unit: .kg) == "20 min · steady")
        #expect(Format.words(ItemLine.block(.cooldown), unit: .kg) == "Mobility")
        #expect(Format.words(ItemProgress.sets(done: 2, of: 4)) == "2 of 4 sets")
        #expect(Format.words(ItemProgress.sets(done: 1, of: 1)) == "1 of 1 set")
        #expect(Format.words(ItemProgress.sets(done: 0, of: 2)) == "0 of 2 sets")
        #expect(Format.words(ItemProgress.block(.accessory)) == "Accessories")
        #expect(Format.words(ItemProgress.conditioning("Level 8 · 50 floors · 25 min")) == "Level 8 · 50 floors · 25 min")
        #expect(Format.words(ItemProgress.skipped) == "Skipped")
    }

    @Test("Your shape has Stadig Lift's scores, and Stadig Macro's once it publishes")
    func stats() throws {
        let app = TestApp()
        let model = app.model()
        SampleData.seedIfEmpty(model)
        #expect(model.stats.map(\.stat) == StatsBoard.shown)
        #expect(!model.stats.contains { $0.apps.contains(.macroTrack) })
        let strength = try #require(model.stats.first { $0.stat == .strength })
        #expect(strength.apps == [.liftTrack])
        #expect(strength.score != nil)
        #expect(model.stats.first { $0.stat == .vitality }?.score == nil)

        let macro = AppSummary(
            app: .macroTrack, updated: Date(),
            stats: [StatReading(stat: .vitality, score: 72, label: "Logged 26 of the last 28 days", trend: .onPace)])
        try app.shared.write(macro, to: .summary(.macroTrack), by: .macroTrack)
        model.readShared()
        let vitality = try #require(model.stats.first { $0.stat == .vitality })
        #expect(vitality.score == 72)
        #expect(vitality.apps == [.macroTrack])
    }

    @Test("Somebody who has Stadig Macro isn't told to get it on its first day, before it has a score")
    func macrosFirstDay() throws {
        let app = TestApp()
        let model = app.model()
        SampleData.seedIfEmpty(model)
        #expect(!model.macroSetUp)
        try app.shared.write(AppSummary(app: .macroTrack, updated: Date()), to: .summary(.macroTrack), by: .macroTrack)
        model.readShared()
        #expect(model.macroSetUp)
        #expect(model.stats.first { $0.stat == .vitality }?.score == nil)
    }

    @Test("Somebody whose Stadig Macro has been quiet for over four weeks is told where to get it again")
    func macroGoneQuiet() throws {
        let app = TestApp()
        let model = app.model()
        SampleData.seedIfEmpty(model)
        for (days, setUp) in [(28, true), (29, false)] {
            let last = model.today.adding(days: -days).at(hour: 12, minute: 0)
            try app.shared.write(AppSummary(app: .macroTrack, updated: last), to: .summary(.macroTrack), by: .macroTrack)
            model.readShared()
            #expect(model.macroSummary?.updated == last)
            #expect(model.macroSetUp == setUp, "\(days) days")
        }
    }

    @Test("VoiceOver says once that a score isn't measured yet")
    func aRowIsSaidOnce() {
        let today = Day(year: 2026, month: 12, day: 25)
        let lift = AppSummary(
            app: .liftTrack, updated: today.at(hour: 12, minute: 0),
            stats: [StatReading(stat: .strength, score: 57, label: "Intermediate", trend: .onPace)])
        let lines = StatsBoard.lines(lift: lift, macro: nil, today: today)
        func spoken(_ stat: StatKind, _ caption: ProgressFacts.ShapeCaption) -> String {
            YourShape.spoken(lines.first { $0.stat == stat }, change: nil, caption: caption)
        }
        #expect(spoken(.vitality, .notMeasured) == "Not measured yet")
        #expect(YourShape.spoken(nil, change: nil, caption: .notMeasured) == "Not measured yet")
        #expect(spoken(.physique, .tapeWaist) == "Not measured yet. Tape your waist on Body to measure it")
        #expect(spoken(.strength, .limiter("Bench press")) == "57. Bench press is the limiter")
    }

    @Test("Your shape counts the scores it has")
    func shapesWords() {
        #expect(YourShape.words(.whole) == "Six scores, one figure. It grows where you do the work.")
        #expect(YourShape.words(.waiting(known: 5)) == "Five scores so far. The sixth is measured by Stadig Macro.")
        #expect(
            YourShape.words(.waiting(known: 2))
                == "2 of six scores so far. Stadig Macro measures Vitality, and the rest fill in as you train.")
        #expect(YourShape.words(.some(known: 3)) == "3 of six scores so far. The rest fill in as you log and train.")
    }

    @Test("Publishing records today's scores in the store and the shared file; someone new sees no change")
    func scoresAreRecorded() throws {
        let app = TestApp()
        let model = app.onboarded()
        let recorded = try #require(app.shared.read(.scores(.liftTrack)))
        let published = try #require(app.shared.read(.summary(.liftTrack)))
        #expect(!published.stats.isEmpty)
        #expect(app.store.all(ScoreDayRecord.self).map(\.day) == [model.today])
        for reading in published.stats {
            let score = try #require(reading.score)
            #expect(recorded.points(reading.stat) == [ScorePoint(day: model.today, score: (score * 10).rounded() / 10)], "\(reading.stat)")
        }
        #expect(model.stats.allSatisfy { $0.change == nil }, "nothing to measure from on the first day")
        #expect(model.earlierShape == nil)
        #expect(model.physiqueChange == nil)
        // A relaunch with nothing changed writes nothing.
        let written = app.shared.envelope(.scores(.liftTrack))?.writtenAt
        _ = app.model()
        #expect(app.shared.envelope(.scores(.liftTrack))?.writtenAt == written)
    }

    @Test("A month of recorded scores says how each moved, here and in Stadig Macro's numbers too")
    func scoresHaveMoved() throws {
        let app = TestApp()
        let model = app.model()
        SampleData.seedIfEmpty(model)
        let strength = try #require(model.stats.first { $0.stat == .strength }?.change)
        #expect(strength.direction == .up)
        #expect(model.stats.first { $0.stat == .agility }?.change?.short == "steady")
        let monthAgo = model.today.adding(months: -1)
        try app.shared.write(
            AppSummary(
                app: .macroTrack, updated: Date(),
                stats: [StatReading(stat: .vitality, score: 72, label: "Logged 26 of the last 28 days", trend: .onPace)]),
            to: .summary(.macroTrack), by: .macroTrack)
        try app.shared.write(
            ScoreHistory(app: .macroTrack, stats: [.vitality: [ScorePoint(day: monthAgo, score: 73.2)]]), to: .scores(.macroTrack), by: .macroTrack)
        model.readShared()
        #expect(model.stats.first { $0.stat == .vitality }?.change?.short == "\u{2212}1")
    }

    @Test("A day another device recorded, arriving through iCloud, joins the history and its change")
    func anotherDevicesDays() throws {
        let app = TestApp()
        let model = app.onboarded()
        let (stat, points) = try #require(app.shared.read(.scores(.liftTrack))?.stats.first)
        let today = try #require(points.last)
        let earlier = model.today.adding(days: -9)
        // Whichever score comes first can be 0, and one under that is read as 0.
        let sign: Double = today.score > 50 ? -1 : 1
        app.store.save(ScoreDayRecord(day: earlier, scores: [stat: today.score + sign * 3], updatedAt: Date()))
        model.reloadIfChanged()
        #expect(app.shared.read(.scores(.liftTrack))?.points(stat) == [ScorePoint(day: earlier, score: today.score + sign * 3), today])
        #expect(model.stats.first { $0.stat == stat }?.change?.whole == -Int(sign) * 3)
    }

    @Test("Progress's Year measures each score from a year ago; its Month, as everywhere, from a month ago")
    func scoresOverTheYear() throws {
        let app = TestApp()
        let model = app.onboarded()
        let (stat, points) = try #require(app.shared.read(.scores(.liftTrack))?.stats.first)
        let today = try #require(points.last)
        // Away from whichever end is nearer, so neither reading is cut at 0 or 100.
        let sign: Double = today.score > 50 ? -1 : 1
        app.store.save(ScoreDayRecord(day: model.today.adding(days: -370), scores: [stat: today.score + sign * 12], updatedAt: Date()))
        app.store.save(ScoreDayRecord(day: model.today.adding(days: -20), scores: [stat: today.score + sign * 4], updatedAt: Date()))
        model.reloadIfChanged()
        #expect(model.changes(over: .month)[stat]?.whole == -Int(sign) * 4)
        let year = try #require(model.changes(over: .year)[stat])
        #expect(year.whole == -Int(sign) * 12)
        #expect(year.period == .thisYear)
        #expect(Array(model.changes(over: .year).keys) == [stat], "the rest have only today's reading")
        #expect(model.changes(over: .month)[stat] == model.stats.first { $0.stat == stat }?.change)
    }

    @Test("Last time is the same set in the last session before today, or that session's last")
    func lastTime() throws {
        let model = TestApp().model()
        SampleData.seedIfEmpty(model)
        let analysis = try #require(model.analysis)
        let id = try #require(analysis.history.keys.sorted().first { key in analysis.history[key]?.contains { $0.kind != .warmup } == true })
        let exercise = model.catalog.resolve(id)
        let work = (analysis.history[id] ?? []).filter { $0.kind != .warmup && Day($0.date) < model.today }
        let lastDay = try #require(work.map { Day($0.date) }.max())
        let session = work.filter { Day($0.date) == lastDay }
        #expect(model.lastTime(exercise, setNumber: 1)?.id == session.first?.id)
        #expect(model.lastTime(exercise, setNumber: 99)?.id == session.last?.id)
    }
}
