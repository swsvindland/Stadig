import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// What a first session at the gym turned up: the warm-up's timing, a short hour, a busy gym,
/// a mistyped weight, a starting weight far from the real one, and the sauna.
@Suite("On the gym floor")
struct GymFloorTests {
    func context(_ profile: SharedProfile, gym: Gym? = nil) -> PlanningContext {
        PlanningContext(
            catalog: Fixture.catalog, gym: gym ?? Gym.preset(profile.equipment, unit: .kg), profile: profile,
            settings: LiftSettings(), trust: TrustState(experience: profile.experience), phase: .assumedMaintenance,
            life: LifeModeEffects(), history: [:], bodyweightKg: 84, enduranceScore: 50, sessionIndexInWeek: 0)
    }

    func environment(_ ctx: PlanningContext) -> SessionEnvironment {
        SessionEnvironment(
            catalog: Fixture.catalog, gym: ctx.gym, trust: ctx.trust, phase: ctx.phase.effects, bodyweightKg: 84,
            history: [:], enduranceScore: 50, heartRateGuidedRest: false)
    }

    @Test("a session starts with its first main lift's ramp-up sets")
    func warmup() throws {
        let profile = Fixture.profile(days: 4, minutes: 60)
        let m = ProgramGenerator.generate(Fixture.input(profile))
        for day in m.days {
            let plan = SessionPlanner.plan(day, of: m, on: Fixture.start, context: context(profile))
            let first = try #require(plan.items.first)
            #expect(first.block == .main, "\(day.name) starts with \(first.block)")
            #expect(first.sets.first?.kind == .warmup, "\(day.name)")
        }
    }

    @Test("no lift gets a single set, spare time goes to more sets, and cardio never grows past its slice")
    func fillsTheHour() {
        for minutes in [45, 60, 75, 90] {
            for days in [3, 4] {
                let m = ProgramGenerator.generate(Fixture.input(Fixture.profile(days: days, minutes: minutes), kind: .assessment))
                let slice = ProgramGenerator.cardioWindow(minutes: minutes, raised: false)?.upperBound ?? 0
                for day in m.days {
                    #expect(day.strengthSlots.allSatisfy { $0.sets(week: 0) >= 2 }, "\(minutes) min \(day.name)")
                    #expect(day.minutes <= minutes, "\(day.name) is \(day.minutes) of \(minutes) min")
                    #expect(Fixture.conditioning(day) <= slice, "\(minutes) min \(day.name)")
                }
            }
        }
        // An hour and a half is the longest a session can run, not a time to fill: the block's first
        // weeks are an hour's lifting, and the weeks it builds to are more lifting, not a longer
        // StairMaster.
        func workSets(_ minutes: Int, week: Int) -> Int {
            ProgramGenerator.generate(Fixture.input(Fixture.profile(days: 4, minutes: minutes))).days
                .flatMap(\.strengthSlots).map { $0.sets(week: week) }.reduce(0, +)
        }
        #expect(workSets(90, week: 0) == workSets(60, week: 0))
        #expect(workSets(90, week: 3) > workSets(60, week: 3))
    }

    @Test("an exercise can be done now, ahead of the plan, with its superset partner")
    func doNext() throws {
        let profile = Fixture.profile()
        let m = ProgramGenerator.generate(Fixture.input(profile))
        var live = LiveSession(plan: SessionPlanner.plan(m.days[0], of: m, on: Fixture.start, context: context(profile)), device: "Test")
        let last = try #require(live.items.lastIndex { $0.plan.isStrength })
        let id = live.items[last].id
        live.doNext(item: last)
        #expect(live.items.first?.id == id)
        #expect(live.current?.item == 0)
        #expect(live.items.count == live.plan.items.count)

        let short = Fixture.profile(days: 3, minutes: 30)
        let sm = ProgramGenerator.generate(Fixture.input(short))
        var superset = LiveSession(plan: SessionPlanner.plan(sm.days[0], of: sm, on: Fixture.start, context: context(short)), device: "Test")
        let group = try #require(superset.items.lastIndex { $0.plan.supersetGroup != nil })
        let partners = superset.items.filter { $0.plan.supersetGroup == superset.items[group].plan.supersetGroup }.map(\.id)
        let other = try #require(superset.items.indices.last { superset.items[$0].plan.supersetGroup == nil && superset.items[$0].plan.isStrength })
        superset.doNext(item: other)
        superset.doNext(item: group)
        #expect(Set(superset.items.prefix(partners.count).map(\.id)) == Set(partners), "the pair stays together")
    }

    @Test("a mistyped weight can be corrected, and the next sets follow the correction")
    func editSet() throws {
        let profile = Fixture.profile()
        let m = ProgramGenerator.generate(Fixture.input(profile, kind: .assessment))
        let ctx = context(profile)
        var live = LiveSession(plan: SessionPlanner.plan(m.days[0], of: m, on: Fixture.start, context: ctx), device: "Test")
        let env = environment(ctx)
        let finding = { (item: LiveItem) in item.sets.filter { $0.prescription.kind == .findingWeight }.count >= 2 }
        let index = try #require(live.items.firstIndex { $0.plan.isStrength && finding($0) })
        // After any warm-ups toward a guess at the weight.
        let first = try #require(live.items[index].sets.firstIndex { $0.prescription.kind == .findingWeight })
        // 30 kg typed instead of 100, rated easy: the next set builds on 30.
        live.log(item: index, set: first, reps: 10, loadKg: 30, rating: .green, environment: env)
        let fromTypo = try #require(live.items[index].sets[first + 1].prescription.loadKg)
        #expect(fromTypo < 50)
        live.edit(item: index, set: first, reps: 10, loadKg: 100, rating: .green, environment: env)
        #expect(live.items[index].sets[first].logged?.loadKg == 100)
        let corrected = try #require(live.items[index].sets[first + 1].prescription.loadKg)
        #expect(corrected >= 100, "\(corrected)")
        // A rating tapped too fast: red to orange holds the weight instead of dropping it.
        live.edit(item: index, set: first, reps: 10, loadKg: 100, rating: .orange, environment: env)
        #expect(live.items[index].sets[first + 1].prescription.loadKg == 100)
    }

    @Test("starting weights land near what people lift, not an empty bar")
    func startingLoads() throws {
        func estimate(_ id: String, reps: Int = 10, sex: BiologicalSex = .male, experience: TrainingExperience = .intermediate) -> Double? {
            StartingLoad.estimate(Fixture.catalog.resolve(id), reps: reps, bodyweightKg: 84, sex: sex, experience: experience)
        }
        let legPress = try #require(estimate("leg-press"))
        #expect((90...170).contains(legPress), "\(legPress) kg")
        let dbBench = try #require(estimate("db-bench-press"))
        #expect((15...35).contains(dbBench), "\(dbBench) kg a hand")
        let pulldown = try #require(estimate("lat-pulldown"))
        #expect((35...70).contains(pulldown), "\(pulldown) kg")
        let squat = try #require(estimate("barbell-back-squat", reps: 5))
        #expect((60...130).contains(squat), "\(squat) kg")
        #expect(try #require(estimate("leg-press", experience: .novice)) < legPress)
        #expect(try #require(estimate("leg-press", sex: .female)) < legPress)
        #expect(try #require(estimate("leg-press", reps: 15)) < legPress)
        #expect(estimate("push-up") == nil)
    }

    @Test("a sauna is offered after training where the gym has one, outside the session's time")
    func sauna() throws {
        let profile = Fixture.profile()
        let m = ProgramGenerator.generate(Fixture.input(profile))
        let plain = SessionPlanner.plan(m.days[0], of: m, on: Fixture.start, context: context(profile))
        #expect(!plain.items.contains { $0.block == .recovery }, "a full gym doesn't assume one")
        var gym = Gym.preset(.fullGym, unit: .kg)
        gym.apparatus.insert(.sauna)
        let plan = SessionPlanner.plan(m.days[0], of: m, on: Fixture.start, context: context(profile, gym: gym))
        let last = try #require(plan.items.last)
        #expect(last.block == .recovery && last.exerciseID == "sauna" && last.seconds == 600, "a first time is ten minutes")
        #expect(plan.estimatedMinutes == plain.estimatedMinutes)
        gym.apparatus = gym.apparatus.subtracting([.sauna]).union([.steamRoom])
        let steam = SessionPlanner.plan(m.days[0], of: m, on: Fixture.start, context: context(profile, gym: gym))
        #expect(steam.items.last?.exerciseID == "steam-room")
    }

    @Test("the thermometer starts at 175 °F on a Fahrenheit one and 80 °C on a Celsius one, then where it was last read")
    func heatDefaults() throws {
        func f(_ celsius: Double) -> Int { Int((celsius * 9 / 5 + 32).rounded()) }
        let fahrenheit = HeatDose.plan([], room: "sauna", fahrenheit: true)
        #expect(f(fahrenheit.temperatureC) == 175 && fahrenheit.minutes(at: fahrenheit.temperatureC, room: "sauna") == 10)
        let celsius = HeatDose.plan([], room: "sauna", fahrenheit: false)
        #expect(celsius.temperatureC == 80 && celsius.minutes(at: 80, room: "sauna") == 10)
        #expect(HeatDose.plan([], room: "steam-room", fahrenheit: true).temperatureC == 45)
        let read = HeatLog(exerciseID: "sauna", date: Fixture.start.date(), minutes: 12, temperatureC: 88, rating: .orange)
        #expect(HeatDose.plan([read], room: "sauna", fahrenheit: true).temperatureC == 88)
        // Not read (or logged on the Watch, which has no thermometer): it was the usual heat.
        var unread = read
        unread.temperatureC = nil
        let plan = HeatDose.plan([unread], room: "sauna", fahrenheit: true)
        #expect(f(plan.temperatureC) == 175 && plan.minutes(at: plan.temperatureC, room: "sauna") == 12)
    }

    @Test("Today, the plan and the session offer the same room and minutes, in the person's degrees")
    func heatOffer() throws {
        var profile = Fixture.profile()
        profile.units.weight = .lb
        let m = ProgramGenerator.generate(Fixture.input(profile))
        var gym = Gym.preset(.fullGym, unit: .lb)
        #expect(HeatDose.offer(catalog: Fixture.catalog.all, availability: gym.availability, history: [], fahrenheit: true) == nil)
        gym.apparatus.formUnion([.sauna, .steamRoom])
        let ctx = context(profile, gym: gym)
        #expect(ctx.fahrenheit)
        let offer = try #require(HeatDose.offer(catalog: Fixture.catalog.all, availability: gym.availability, history: [], fahrenheit: true))
        #expect(offer.room.id == "sauna" && offer.minutes == 10, "the sauna before the steam room, ten minutes at 175 °F")
        let planned = try #require(SessionPlanner.plan(m.days[0], of: m, on: Fixture.start, context: ctx).items.last)
        #expect(planned.exerciseID == offer.room.id && planned.seconds == offer.minutes * 60)
    }

    @Test("the sauna is said after a session of an hour or more, where there is one")
    func theSaunaComesAfterAnHour() throws {
        var gym = Gym.preset(.fullGym, unit: .kg)
        gym.apparatus.insert(.sauna)
        let offer = try #require(HeatDose.offer(catalog: Fixture.catalog.all, availability: gym.availability, history: [], fahrenheit: false))
        #expect(HeatDose.offered(offer, afterMinutes: 60) == offer)
        #expect(HeatDose.offered(offer, afterMinutes: 59) == nil)
        #expect(HeatDose.offered(nil, afterMinutes: 90) == nil)
    }

    @Test("a stand-in gym is never asked about a sauna: its answer would be saved over the person's own")
    func onlyASavedGymNeverAnsweredIsAsked() {
        let preset = Gym.preset(.fullGym, unit: .kg)
        #expect(preset.asksAboutRecovery(saved: true) && !preset.asksAboutRecovery(saved: false))
        #expect(!preset.answeringRecovery([]).asksAboutRecovery(saved: true))
        var sauna = preset
        sauna.apparatus.insert(.sauna)
        #expect(!sauna.asksAboutRecovery(saved: true))
    }

    @Test("a gym set up before setup asked about a sauna is asked once, and the answer sticks")
    func recoveryQuestion() throws {
        var gym = Gym.preset(.fullGym, unit: .lb)
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(gym)) as? [String: Any])
        #expect(json.keys.contains("recoveryAnswered"))
        json.removeValue(forKey: "recoveryAnswered")
        let older = try JSONDecoder().decode(Gym.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(older.asksAboutRecovery, "a gym from before the question was never asked")
        let neither = older.answeringRecovery([])
        #expect(!neither.asksAboutRecovery && neither.apparatus == older.apparatus, "neither is an answer")
        let sauna = older.answeringRecovery([.sauna])
        #expect(sauna.apparatus.contains(.sauna) && !sauna.asksAboutRecovery)
        gym.apparatus.insert(.steamRoom)
        #expect(!gym.asksAboutRecovery, "a room ticked in Settings already says")
        #expect(neither.switched(to: .homeGym).recoveryAnswered && neither.converted(to: .kg).recoveryAnswered)
        // Answered here while another device's settings screen was open on the old copy: its save keeps the answer.
        var renamed = older
        renamed.name = "Downtown"
        let merged = neither.applying(renamed, from: older)
        #expect(merged.recoveryAnswered && merged.name == "Downtown")
        #expect(older.applying(neither, from: older).recoveryAnswered)
    }

    @Test("minutes in each heart-rate zone come from the readings")
    func zones() {
        let profile = Fixture.profile()
        let m = ProgramGenerator.generate(Fixture.input(profile))
        let start = Fixture.start.date()
        var live = LiveSession(plan: SessionPlanner.plan(m.days[0], of: m, on: Fixture.start, context: context(profile)), device: "Test", now: start)
        let zones = HeartRateZones(resting: 60, maximum: 190)
        for second in stride(from: 0, to: 600, by: 5) {
            live.record(heartRate: second < 300 ? 145 : 165, zones: zones, now: start.addingTimeInterval(TimeInterval(second)))
        }
        let minutes = live.zoneMinutes(from: start, to: start.addingTimeInterval(600), zones: zones)
        #expect(abs((minutes[2] ?? 0) - 5) < 0.2 && abs((minutes[4] ?? 0) - 5) < 0.2, "\(minutes)")
        #expect(live.averageHeartRate(from: start, to: start.addingTimeInterval(600)) == 155)
    }

    @Test("a hotter room means fewer minutes for the same heat, and 10 at 190 °F is more than 20 at 175 °F")
    func heatDose() {
        func c(_ f: Double) -> Double { (f - 32) * 5 / 9 }
        #expect(HeatDose.dose(minutes: 10, temperatureC: c(190), room: "sauna") > HeatDose.dose(minutes: 20, temperatureC: c(175), room: "sauna"))
        let last = HeatLog(exerciseID: "sauna", date: Date(), minutes: 20, temperatureC: c(175), rating: .orange)
        let plan = HeatDose.plan([last], room: "sauna")
        #expect(plan.change == .same && plan.minutes(at: c(175), room: "sauna") == 20)
        let hot = plan.minutes(at: c(190), room: "sauna")
        #expect((6...10).contains(hot), "\(hot) min at 190 °F")
        #expect(plan.minutes(at: c(160), room: "sauna") == 25, "never past what's sensible, however cool")
        #expect(plan.minutes(at: 100, room: "sauna") <= 12)
        #expect(HeatDose.plan([], room: "sauna").minutes(at: 95, room: "sauna") == 5, "a first time in a very hot room is short")
    }

    @Test("how the last session felt moves the next, like a set's rating")
    func heatProgression() {
        let base = HeatLog(exerciseID: "sauna", date: Date(), minutes: 10, temperatureC: 80, rating: .orange)
        let dose = HeatDose.dose(minutes: 10, temperatureC: 80, room: "sauna")
        var easy = base
        easy.rating = .green
        var hard = base
        hard.rating = .red
        #expect(abs(HeatDose.plan([easy], room: "sauna").dose - dose * 1.15) < 0.01)
        #expect(abs(HeatDose.plan([hard], room: "sauna").dose - dose * 0.8) < 0.01)
        var earlier = base
        earlier.date = base.date.addingTimeInterval(-86_400 * 3)
        #expect(HeatDose.plan([earlier, base], room: "sauna").change == .more, "two just-rights in a row creep up")
        #expect(HeatDose.plan([base], room: "steam-room").change == .first, "rooms are counted apart")
        var long = base
        long.minutes = 25
        long.rating = .green
        #expect(HeatDose.plan([long], room: "sauna").dose == 25, "past twenty minutes' worth, easy holds rather than grows")
    }

    @Test("the sauna is kept apart from the lifting")
    func heatRecord() throws {
        let profile = Fixture.profile()
        let m = ProgramGenerator.generate(Fixture.input(profile))
        var gym = Gym.preset(.fullGym, unit: .kg)
        gym.apparatus.insert(.sauna)
        var live = LiveSession(plan: SessionPlanner.plan(m.days[0], of: m, on: Fixture.start, context: context(profile, gym: gym)), device: "Test")
        let index = try #require(live.items.firstIndex { $0.plan.role == .recovery })
        live.logHeat(item: index, minutes: 12, temperatureC: 88, rating: .orange)
        #expect(live.items[index].isDone)
        let record = live.record(feedback: nil)
        #expect(record.heat?.first?.minutes == 12 && record.heat?.first?.temperatureC == 88)
        #expect(!record.exercises.contains { $0.exerciseID == "sauna" } && !record.mobility.contains("sauna"))
    }

    @Test("spare time never buys sets the recovery budget can't pay for, and a short day says why")
    func fatigueFirst() throws {
        let bjj = RecurringActivity(activity: .bjj, weekdays: [.monday, .tuesday, .thursday, .saturday], minutes: 90, intensity: 8)
        let busy = Fixture.profile(days: 4, minutes: 90, recurring: [bjj])
        let calm = Fixture.profile(days: 4, minutes: 90)
        // The weeks the block builds to may run past the hour, to 90 minutes, but only on recovery left over.
        func sets(_ profile: SharedProfile) -> Int {
            ProgramGenerator.generate(Fixture.input(profile)).days.flatMap(\.strengthSlots).map { $0.sets(week: 3) }.reduce(0, +)
        }
        #expect(sets(busy) < sets(calm), "four BJJ sessions a week leave less room for lifting")
        let m = ProgramGenerator.generate(Fixture.input(busy))
        #expect(m.days.flatMap(\.strengthSlots).allSatisfy { $0.sets(week: 0) >= 2 })
        // A day short of the hour it aims for says why, outside training included.
        var short = m.days[0]
        short.blocks = short.blocks.filter { $0.kind == .main }
        let plan = SessionPlanner.plan(short, of: m, on: Fixture.start, context: context(busy))
        #expect(plan.notes.contains { $0.contains("under the hour sessions aim for") && $0.contains("outside the gym") }, "\(plan.notes)")
    }
}
