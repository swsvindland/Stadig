import SystemCore
import Testing

@testable import ExerciseLibrary

@Suite("Mobility drills, stretches and light work")
struct MobilityLibraryTests {
    let library = ExerciseLibrary.bundled

    /// The apps' drawings are looked up by these ids, so a renamed one would lose its drawing without a word.
    @Test("the entries with drawings keep their ids")
    func drawnEntriesKeepTheirIDs() {
        for id in ["wall-slides", "hip-90-90-switches", "couch-stretch", "cat-cow", "worlds-greatest-stretch"] {
            #expect(ExerciseLibrary.byID[id] != nil, "\(id) is gone")
        }
    }

    // MARK: The entries added with mobility you measure

    static let drills: [String: [MobilityTarget]] = [
        "hip-cars": [.hips], "adductor-rock-backs": [.hips], "half-kneeling-adductor-stretch": [.hips],
        "bent-knee-calf-stretch": [.ankles], "tibialis-raises": [.ankles],
        "downward-dog-pedals": [.hamstrings, .ankles],
        "shoulder-cars": [.shoulders], "overhead-wall-lift-offs": [.shoulders, .thoracicSpine],
        "puppy-pose": [.thoracicSpine, .shoulders], "side-lying-windmill": [.thoracicSpine, .shoulders],
        "thoracic-bridge": [.thoracicSpine, .shoulders, .hips],
    ]

    @Test("the new drills loosen what they're tagged for, and say how in one line")
    func newDrillsAreTagged() throws {
        for (id, targets) in Self.drills {
            let drill = try #require(ExerciseLibrary.byID[id], "\(id)")
            #expect(drill.kind == .mobility && drill.mobilityTargets == targets, "\(id)")
            #expect(!drill.joints.isEmpty && drill.equipment == .bodyweight, "\(id)")
        }
    }

    @Test("every mobility drill, warm-up move and stretch has a cue: without a drawing it's all there is to go by")
    func everyoneHasACue() {
        for e in library where [.mobility, .warmup, .stretch].contains(e.kind) {
            #expect(e.cue.count >= 20 && e.cue.hasSuffix("."), "\(e.id): \(e.cue)")
        }
    }

    @Test("a name or alias belongs to one mobility drill, warm-up move or stretch")
    func newNamesDontClash() {
        let new = Set(Self.drills.keys).union(["wrist-circles", "quadruped-wrist-rocks", "wrist-extensor-stretch", "supine-spinal-twist"])
        for entry in library where new.contains(entry.id) {
            for other in library where other.id != entry.id {
                let shared = Set(([entry.name] + entry.aliases).map { $0.lowercased() }).intersection(
                    ([other.name] + other.aliases).map { $0.lowercased() })
                #expect(shared.isEmpty, "\(entry.id) and \(other.id) share \(shared)")
            }
        }
    }

    @Test("wrist work is the moves and stretches that load nothing but the wrists")
    func wristWork() {
        #expect(
            Drills.wristWork(in: library, availability: nil).map(\.id)
                == ["wrist-circles", "quadruped-wrist-rocks", "wrist-flexor-stretch", "wrist-extensor-stretch"])
        // Nothing in it needs equipment, so a hotel room has it too.
        #expect(Drills.wristWork(in: library, availability: Availability(access: .bodyweightOnly)).count == 4)
    }

    @Test("the twist is for the back, after the stretch that's there already")
    func theTwistStretchesTheBack() {
        let ids = Drills.stretches(for: [.lowerBack], in: library).map(\.id)
        #expect(ids.first == "childs-pose" && ids.contains("supine-spinal-twist"))
    }

    // MARK: Rotation

    let monday = Day(year: 2026, month: 12, day: 14)

    @Test("drills rotate: those never done first, then the one done longest ago")
    func leastRecentlyDoneFirst() {
        let drills = Drills.mobility(for: .ankles, in: library, availability: nil)
        #expect(Drills.rotating(drills, lastDone: [:]).map(\.id) == drills.map(\.id))
        var lastDone = Dictionary(uniqueKeysWithValues: drills.map { ($0.id, monday) })
        lastDone[drills[3].id] = monday.adding(days: -9)
        lastDone[drills[1].id] = monday.adding(days: -4)
        lastDone[drills[5].id] = nil
        let order = Drills.rotating(drills, lastDone: lastDone).map(\.id)
        #expect(Array(order.prefix(3)) == [drills[5].id, drills[3].id, drills[1].id])
        // Equals keep the library's order, so a day always gives the same drills.
        #expect(Array(order.dropFirst(3)) == drills.map(\.id).filter { ![drills[5].id, drills[3].id, drills[1].id].contains($0) })
    }

    @Test("two a session go through every drill an area has before any comes round again")
    func everyDrillComesRound() {
        for target in MobilityTarget.allCases {
            let drills = Drills.mobility(for: target, in: library, availability: nil)
            var lastDone: [String: Day] = [:]
            var done: [String] = []
            for session in 0..<(drills.count / 2) {
                let today = monday.adding(days: session * 2)
                let picked = Drills.rotating(drills, lastDone: lastDone).prefix(2).map(\.id)
                for id in picked { lastDone[id] = today }
                done += picked
            }
            #expect(Set(done).count == done.count, "\(target) repeated a drill before its turn")
            #expect(done.count >= drills.count - 1, "\(target)")
        }
    }

    // MARK: The tests as exercises

    @Test("a mobility test reads like an exercise wherever a session shows one, but isn't in the library")
    func testsResolveAsExercises() throws {
        let catalog = ExerciseCatalog()
        for test in MobilityTest.allCases {
            let exercise = try #require(catalog[test.exerciseID])
            #expect(exercise.name == test.label && exercise.cue == test.instructions)
            #expect(exercise.mobilityTargets == [test.target] && exercise.kind == .mobility && !exercise.joints.isEmpty)
            #expect(exercise.timed == (test.measure == .seconds))
            #expect(MobilityTest(exerciseID: test.exerciseID) == test)
            #expect(!catalog.all.contains { $0.id == test.exerciseID })
        }
        #expect(MobilityTest(exerciseID: "open-books") == nil)
        // A drill rotation never picks one.
        #expect(Drills.mobility(for: .hips, in: catalog.all, availability: nil).allSatisfy { MobilityTest(exerciseID: $0.id) == nil })
    }
}
