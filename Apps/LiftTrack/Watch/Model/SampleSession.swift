#if DEBUG
import Foundation
import ExerciseLibrary
import LiftEngine
import SystemCore

/// Debug launch arguments for trying the app without a phone:
/// `-sampleContext` seeds a small context; `-sampleScreen set|superset|rest-pause|drop-set|rating|rest|go|last|timed|conditioning|
/// cardioConfirm|intervals|mobility|mobility-test|mobility-hold|finish`
/// also starts a fresh sample session (without HealthKit) and moves it to that screen (`go` is the set
/// face in the accent as a rest running out leaves it, `last` the bench's last set, `controls` the
/// session's controls left of the set, `superset` the first warm-up of its first two lifts paired,
/// `conditioning` a stair climber until 120 floors and `cardioConfirm` its Done after a quarter of an hour,
/// `intervals` a bike's, with no target, as an iPhone a version behind sends them), and
/// `-sampleScreen home` drops any session to show the home screen. `-sampleScreen phone` shows the
/// sample session as if the iPhone ran it and this Watch were logging into it, and `phone-set`,
/// `phone-rating`, `phone-finish` and so on move it to that screen; `phone-saving` is the wait for the
/// phone after Save. (No phone answers, so what's logged stays pending.) `-sampleHeartRate 118` shows
/// that heart rate, as the workout would; `-sampleRestElapsed 96` starts the rest that long ago.
extension WatchModel {
    func applyLaunchArguments() {
        let launch = LaunchOptions.current
        if let bpm = launch.value(after: "-sampleHeartRate").flatMap(Double.init) { debugHeartRate = bpm }
        guard var screen = launch.value(after: "-sampleScreen") ?? (launch.has("-sampleContext") ? "" : nil) else { return }
        receive(SampleContext.make())
        guard !screen.isEmpty, let samplePlan = context?.plan else { return }
        healthEnabled = false
        if session != nil { discard() }
        guard screen != "home" else { return }
        var plan = samplePlan
        if screen == "rest-pause" || screen == "drop-set" {
            plan.items[0] = styledSampleItem(plan.items[0], style: screen == "rest-pause" ? .restPause : .dropSet, gym: context?.gym)
        }
        if screen == "superset" {
            for index in plan.items.indices.prefix(2) { plan.items[index].supersetGroup = 1 }
            // As much as the face has to hold: a heavy lift's five warm-ups, and one for its partner.
            if let warmup = plan.items[0].sets.first {
                plan.items[0].sets.insert(contentsOf: Array(repeating: warmup, count: 3), at: 0)
                plan.items[1].sets.insert(warmup, at: 0)
            }
        }
        if screen.hasSuffix("mobility-test") || screen.hasSuffix("mobility-hold") {
            plan.items.insert(sampleTest(screen.hasSuffix("hold") ? .deepSquatHold : .hip9090), at: 4)
        }
        if screen.hasSuffix("conditioning") || screen.hasSuffix("cardioConfirm") {
            plan.items[3] = sampleClimb(plan.items[3])
        }
        if screen.hasPrefix("phone") {
            followSample(plan, context: SampleContext.make())
            screen = String(screen.dropFirst("phone".count).drop { $0 == "-" })
        } else {
            start(plan)
        }
        switch screen {
        case "set", "rating", "rest", "go", "last", "controls":
            log(item: 0, set: 0, reps: 10, loadKg: nil, rating: nil)
            log(item: 0, set: 1, reps: 5, loadKg: nil, rating: nil)
            endRest()
            if screen == "rating" {
                debugRoute = "rating"
            } else {
                // An easy first set, so the next one shows the adjustment.
                log(item: 0, set: 2, reps: 8, loadKg: nil, rating: .green)
                if screen == "last" || screen == "go" {
                    endRest()
                    log(item: 0, set: 3, reps: 8, loadKg: nil, rating: .orange)
                }
                if screen != "rest" { endRest() }
                if screen == "go" { showSampleGo() }
                if screen == "controls" { debugRoute = "controls" }
                if screen == "rest", let seconds = launch.value(after: "-sampleRestElapsed").flatMap(Double.init) {
                    ageSampleRest(by: seconds)
                }
            }
        case "rest-pause", "drop-set":
            // The first work set done, so the face is the styled one.
            log(item: 0, set: 0, reps: 12, loadKg: nil, rating: .orange)
            endRest()
        case "conditioning", "intervals":
            for item in 0..<3 { skip(item: item) }
            startTimer(item: 3, set: 0)
        case "cardioConfirm":
            for item in 0..<3 { skip(item: item) }
            startTimer(item: 3, set: 0, now: Date().addingTimeInterval(-15 * 60))
            endCardio(item: 3)
        case "timed", "mobility-test", "mobility-hold":
            // The mobility drill, or the test put before it, under budget so it isn't asked about first.
            for item in 0..<4 { skip(item: item) }
        case "mobility":
            // Lifts and conditioning done or skipped; the clock is past the plan's budget when the drills come up.
            for item in 0..<4 { skip(item: item) }
            ageSampleSession(by: 55 * 60)
        case "finish", "saving":
            log(item: 0, set: 0, reps: 10, loadKg: nil, rating: nil)
            endRest()
            if screen == "saving" {
                // Heavier than last week's 77.5 × 8, so the summary has a lift that moved.
                log(item: 0, set: 1, reps: 5, loadKg: nil, rating: nil)
                endRest()
                log(item: 0, set: 2, reps: 8, loadKg: 82.5, rating: .orange)
                endRest()
            }
            wrapUp()
            if screen == "saving" { finish(feedback: nil) }
        default:
            break
        }
    }
}

extension WatchModel {
    /// A session's mobility test, rated or a hold.
    fileprivate func sampleTest(_ test: MobilityTest) -> PlannedItem {
        let hold = test.measure == .seconds ? MobilityTest.longestHold : nil
        return PlannedItem(
            slotID: nil, block: .cooldown, exerciseID: test.exerciseID, role: .mobility,
            sets: [SetPrescription(kind: .working, loadKg: nil, targetReps: 10, targetRIR: 5, seconds: hold)],
            repRange: RepRange(10, 10), rest: RestPlan(target: 0, minimum: 0, heartRateGuided: false), seconds: hold)
    }

    /// The sample's cardio as a stair climber with a target: level 8 until 120 floors, about a quarter of an hour.
    fileprivate func sampleClimb(_ item: PlannedItem) -> PlannedItem {
        var item = item
        item.exerciseID = "stairmaster-zone-2"
        guard let cardio = catalog.resolve(item.exerciseID).conditioning, let spec = cardio.progression else { return item }
        item.conditioning = ConditioningPlan(
            minutes: 15, zones: cardio.zones, style: cardio.style,
            target: CardioTarget(kind: .progress, spec: spec, distance: .km, intensity: 8, amount: 120, slice: 20, window: 10...20))
        item.seconds = 15 * 60
        return item
    }

    /// The sample's first exercise as a lat pulldown (rest-pause) or a seated leg curl (a drop set),
    /// three work sets with the last two made one styled set, as the rule does.
    fileprivate func styledSampleItem(_ item: PlannedItem, style: SetStyle, gym: Gym?) -> PlannedItem {
        var item = item
        item.exerciseID = style == .restPause ? "lat-pulldown" : "seated-leg-curl"
        let load = style == .restPause ? 60.0 : 45.0
        let set = SetPrescription(kind: .working, loadKg: load, targetReps: 12, targetRIR: 1)
        let increments = (gym ?? Gym.preset(.fullGym, unit: .kg)).increments(for: catalog.resolve(item.exerciseID))
        item.sets = SetStyles.styled([set, set, set], style: style, increments: increments)
        item.role = .accessory
        item.note = nil
        return item
    }
}

/// A context like the phone's: an upper-body day with a main lift with ramp-up sets,
/// a finding-weight accessory, a bodyweight lift with a rep-out, intervals, then mobility (the drill and a stretch).
enum SampleContext {
    static func make() -> PhoneContext {
        let gym = Gym.preset(.fullGym, unit: .kg)
        let heavy = Rest.plan(role: .heavyCompound, reps: 8, seconds: 120, hrGuidance: true)
        let accessory = Rest.plan(role: .accessory, reps: 12, seconds: 75, hrGuidance: true)
        let compound = Rest.plan(role: .compound, reps: 8, seconds: 120, hrGuidance: true)
        let work = { (load: Double?, reps: Int) in SetPrescription(kind: .working, loadKg: load, targetReps: reps, targetRIR: 2) }
        let intervals = ConditioningPlan(minutes: 10, zones: 4...5, style: .intervals, workSeconds: 30, restSeconds: 30)
        let items = [
            PlannedItem(
                slotID: nil, block: .main, exerciseID: "barbell-bench-press", role: .main,
                sets: [
                    SetPrescription(kind: .warmup, loadKg: 20, targetReps: 10, targetRIR: 5),
                    SetPrescription(kind: .warmup, loadKg: 50, targetReps: 5, targetRIR: 5),
                    work(80, 8), work(80, 8), work(80, 8),
                ],
                repRange: RepRange(6, 10), rest: heavy, restFiller: "hip-90-90-switches",
                note: "Up 2.5 kg: every set last time was just right."),
            PlannedItem(
                slotID: nil, block: .accessory, exerciseID: "db-lateral-raise", role: .accessory,
                sets: Array(repeating: SetPrescription(kind: .findingWeight, loadKg: nil, targetReps: 12, targetRIR: 2), count: 3),
                repRange: RepRange(10, 15), rest: accessory,
                note: "Pick a weight you think you can do for 12, then rate it. The next set adjusts."),
            PlannedItem(
                slotID: nil, block: .accessory, exerciseID: "pull-up", role: .accessory,
                sets: [work(0, 8), work(0, 8), SetPrescription(kind: .repOut, loadKg: 0, targetReps: 8, targetRIR: 0)],
                repRange: RepRange(6, 10), rest: compound),
            PlannedItem(
                slotID: nil, block: .conditioning, exerciseID: "bike-30-30-intervals", role: .conditioning,
                sets: [SetPrescription(kind: .working, loadKg: nil, targetReps: 1, targetRIR: 3, seconds: 600)],
                repRange: RepRange(1, 1), rest: RestPlan(target: 0, minimum: 0, heartRateGuided: false), seconds: 600,
                conditioning: intervals),
            PlannedItem(
                slotID: nil, block: .cooldown, exerciseID: "couch-stretch", role: .mobility,
                sets: Array(repeating: SetPrescription(kind: .working, loadKg: nil, targetReps: 1, targetRIR: 5, seconds: 45), count: 2),
                repRange: RepRange(1, 1), rest: RestPlan(target: 15, minimum: 0, heartRateGuided: false), seconds: 45),
            PlannedItem(
                slotID: nil, block: .cooldown, exerciseID: "doorway-chest-stretch", role: .stretch,
                sets: [SetPrescription(kind: .working, loadKg: nil, targetReps: 1, targetRIR: 5, seconds: 30)],
                repRange: RepRange(1, 1), rest: RestPlan(target: 0, minimum: 0, heartRateGuided: false), seconds: 30),
        ]
        let plan = SessionPlan(
            day: .today, title: "Upper A", mesocycleID: nil, dayID: nil, week: 1, deload: false, checkIn: false,
            assessment: false, minimumEffectiveDose: false, items: items,
            notes: ["Week 2: leave about two reps in the tank on every set."], quests: [], minutesBudget: 50)
        let lastWeek = Date().addingTimeInterval(-7 * 86400)
        let bench = (0..<3).map { _ in
            LoggedSet(exerciseID: "barbell-bench-press", date: lastWeek, kind: .working, loadKg: 77.5, reps: 8, targetReps: 8, rating: .orange)
        }
        var context = PhoneContext(
            plan: plan, upNext: nil, gym: gym, trust: TrustState(prior: 0.6), phase: NutritionPhase.assumedMaintenance.effects,
            bodyweightKg: 80, history: ["barbell-bench-press": bench], enduranceScore: 55, heartRateGuidedRest: true,
            zones: .estimated(age: 35, resting: 58), units: UnitPreference(weight: .kg, length: .cm))
        // The design's summary: Strength 58, up 1 this month, and Your shape.
        let month = Day.today.adding(days: -Calendar.current.component(.day, from: Date()) + 1)
        context.scores = WatchScores(
            scores: [.strength: 58, .endurance: 48, .agility: 61, .vitality: 72, .discipline: 86, .physique: 64],
            strengthChange: ScoreChange(points: 1.2, then: 56.8, from: month, period: .thisMonth), strengthNext: "2 to Intermediate")
        return context
    }
}
#endif
