import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore

// The gym's page, and the step one exercise's machine goes up by. GymContract.kt mirrors these field for field, strictly decoded; the
// gym-edit-*.json and weight-step-*.json files hold the two to one shape (ContractTests).
//
// Every load here is in the gym's own unit, unrounded.

// MARK: The gym's page

/// What the page edits of the gym. Kotlin holds it and sends it back. Of what's here it changes only the name; the rest are Swift's to
/// change, by a `GymTap`.
struct GymDraft: Codable, Equatable {
    var name: String
    /// An `EquipmentAccess` raw value.
    var kind: String
    /// "kg" or "lb".
    var unit: String
    var bar: Double
    var plates: [Double]
    var dumbbellStep: Double
    var dumbbellMax: Double
    var machineStep: Double
    /// `Equipment` and `Apparatus` raw values, in the order the chips have.
    var equipment: [String]
    var apparatus: [String]
    /// By exercise, in the order of their ids.
    var ownSteps: [OwnStepValue]
    /// Whether the person has said that there's a sauna or steam room, or that there isn't. Not on the page, but a tap there answers it.
    var recoveryAnswered: Bool
}

struct OwnStepValue: Codable, Equatable {
    var exerciseID: String
    var step: Double
}

/// One tap on the page.
struct GymTap: Codable, Equatable {
    /// "unit", "kind", "equipment", "fixture", "recovery", "dumbbellMax", "dumbbellStep", "machineStep" or "clearStep".
    var what: String
    /// What was tapped, by its raw value. An exercise's id for "clearStep"; nil for the three steppers.
    var id: String?
    /// Whether the gym should have it: equipment's, a fixture's and a recovery room's.
    var on: Bool?
    /// Which way, for the three steppers.
    var up: Bool?
}

/// The page opened, changed or saved.
struct GymEditRequest: Codable, Equatable {
    /// What the page changed is put onto the gym as it is by now. With nothing changed nothing is written.
    var save: Bool
    /// The two halves of the page's copy, from the last answer. Neither to open one on the gym as it is.
    var original: GymDraft?
    var draft: GymDraft?
    /// Made to the draft.
    var tap: GymTap?
}

struct GymEditScreen: Codable, Equatable {
    /// What the page started from, and what's on it. Both are the gym as it is for as long as nothing on the page has been changed.
    var original: GymDraft
    var draft: GymDraft
    /// Every one there is, of which the draft has some.
    var kinds: [ChoiceOption]
    var equipment: [ChoiceOption]
    var fixtures: [ChoiceOption]
    var recovery: [ChoiceOption]
    var dumbbellMax: StepperEnds
    var dumbbellStep: StepperEnds
    var machineStep: StepperEnds
    /// The draft's, by name.
    var ownSteps: [OwnStepView]
    /// The status after a save, also one that had nothing to write.
    var done: AppStatus?
}

struct StepperEnds: Codable, Equatable {
    var canLower: Bool
    var canRaise: Bool
}

struct OwnStepView: Codable, Equatable {
    var exerciseID: String
    var name: String
    var step: Double
}

// MARK: One machine's step

/// The step of one exercise's machine asked for, typed, or given up for the gym's usual.
struct WeightStepRequest: Codable, Equatable {
    /// "show", "save" or "reset".
    var action: String
    var exerciseID: String
    /// As typed, for "save".
    var text: String?
}

struct WeightStepScreen: Codable, Equatable {
    /// The exercise's.
    var name: String
    /// The person's own gym, also while a life mode has them train somewhere else.
    var gym: String
    var unit: String
    /// The step it has of its own; nil when it goes by the gym's.
    var own: Double?
    /// The gym's for such equipment; nil without plates to make one.
    var usual: Double?
    /// What was typed can't be a step, and nothing is saved.
    var refused: Bool
    /// The status after a save or a reset, also one that had nothing to write.
    var done: AppStatus?
}

// MARK: - From the records and back

extension GymDraft {
    init(_ gym: Gym) {
        self.init(
            name: gym.name, kind: gym.access.rawValue, unit: gym.unit.rawValue, bar: gym.barWeight, plates: gym.plates,
            dumbbellStep: gym.dumbbellStep, dumbbellMax: gym.dumbbellMax, machineStep: gym.machineStep,
            equipment: Equipment.allCases.filter(gym.equipment.contains).map(\.rawValue),
            apparatus: Apparatus.allCases.filter(gym.apparatus.contains).map(\.rawValue),
            ownSteps: gym.exerciseSteps.sorted { $0.key < $1.key }.map { OwnStepValue(exerciseID: $0.key, step: $0.value) },
            recoveryAnswered: gym.recoveryAnswered)
    }

    /// `latest` with the page's fields in it. Both halves of a page's copy are laid over the same one, so what isn't on the page (which
    /// exercises are ruled out or in here) is never a change.
    func gym(over latest: Gym) throws(LiftCoreError) -> Gym {
        var gym = latest
        gym.name = name
        gym.access = try LiftApp.named(kind, "kind of gym")
        gym.unit = try LiftApp.named(unit, "weight unit")
        (gym.barWeight, gym.plates) = (bar, plates)
        (gym.dumbbellStep, gym.dumbbellMax, gym.machineStep) = (dumbbellStep, dumbbellMax, machineStep)
        gym.equipment = []
        for raw in equipment { gym.equipment.insert(try LiftApp.named(raw, "equipment")) }
        gym.apparatus = []
        for raw in apparatus { gym.apparatus.insert(try LiftApp.named(raw, "fixture")) }
        gym.exerciseSteps = [:]
        for own in ownSteps { gym.exerciseSteps[own.exerciseID] = own.step }
        gym.recoveryAnswered = recoveryAnswered
        return gym
    }
}

extension Gym {
    private enum Tapped: String {
        case unit, kind, equipment, fixture, recovery, dumbbellMax, dumbbellStep, machineStep, clearStep
    }

    /// The gym after a tap on its page. What it does is the engine's (`GymEditing.swift`).
    func tapped(_ tap: GymTap) throws(LiftCoreError) -> Gym {
        let what: Tapped = try LiftApp.named(tap.what, "tap on the gym")
        var gym = self
        switch what {
        case .unit: return converted(to: try LiftApp.named(tap.id, "weight unit"))
        case .kind: return switched(to: try LiftApp.named(tap.id, "kind of gym"))
        case .equipment:
            let equipment: Equipment = try LiftApp.named(tap.id, "equipment")
            return try tap.isOn() == self.equipment.contains(equipment) ? self : toggling(equipment)
        case .fixture, .recovery:
            let apparatus: Apparatus = try LiftApp.named(tap.id, "fixture")
            return try tap.isOn() == self.apparatus.contains(apparatus) ? self : toggling(apparatus)
        case .dumbbellMax: gym.dumbbellMax = try tap.stepped(dumbbellMax, by: dumbbellStep, in: dumbbellMaxRange)
        case .dumbbellStep: gym.dumbbellStep = try tap.stepped(dumbbellStep, by: Gym.stepOfSteps, in: Gym.dumbbellStepRange)
        case .machineStep: gym.machineStep = try tap.stepped(machineStep, by: Gym.stepOfSteps, in: Gym.machineStepRange)
        case .clearStep:
            guard let id = tap.id else { throw .invalidRequest("No exercise 'missing'") }
            gym.exerciseSteps[id] = nil
        }
        return gym
    }
}

extension GymTap {
    fileprivate func isOn() throws(LiftCoreError) -> Bool {
        guard let on else { throw .invalidRequest("A tap on \(what) says whether it's there") }
        return on
    }

    /// One step up or down, and no further than the range's end, as iOS's stepper goes.
    fileprivate func stepped(_ value: Double, by step: Double, in range: ClosedRange<Double>) throws(LiftCoreError) -> Double {
        guard let up else { throw .invalidRequest("A step of \(what) goes up or down") }
        return min(max(up ? value + step : value - step, range.lowerBound), range.upperBound)
    }
}

extension StepperEnds {
    init(_ value: Double, in range: ClosedRange<Double>) { self.init(canLower: value > range.lowerBound, canRaise: value < range.upperBound) }
}

extension GymEditScreen {
    init(_ edit: EditedCopy<Gym>, catalog: ExerciseCatalog, done: AppStatus?) {
        let gym = edit.value
        func options(_ apparatus: [Apparatus]) -> [ChoiceOption] { apparatus.map { ChoiceOption(id: $0.rawValue, label: $0.label) } }
        self.init(
            original: GymDraft(edit.original), draft: GymDraft(gym),
            kinds: EquipmentAccess.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label) },
            equipment: Equipment.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label) },
            fixtures: options(Apparatus.allCases.filter { !$0.isRecovery }), recovery: options(Apparatus.allCases.filter(\.isRecovery)),
            dumbbellMax: StepperEnds(gym.dumbbellMax, in: gym.dumbbellMaxRange),
            dumbbellStep: StepperEnds(gym.dumbbellStep, in: Gym.dumbbellStepRange),
            machineStep: StepperEnds(gym.machineStep, in: Gym.machineStepRange),
            ownSteps: gym.ownSteps(in: catalog).map { OwnStepView(exerciseID: $0.id, name: $0.name, step: $0.step) }, done: done)
    }
}
