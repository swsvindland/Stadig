import Foundation
import NutritionEngine
import SystemRecords

/// What takes the last action back.
enum UndoStep: Equatable {
    /// Foods that were logged: they're deleted.
    case added([UUID])
    /// Foods as they were before an edit or a move.
    case edited([FoodEntry])
    /// Foods as they were, and a time past their deletion, which bringing them back has to be stamped with at the least.
    case deleted([FoodEntry], past: Date)
    /// The same for a saved meal.
    case meal(SavedMeal, past: Date)
}

/// An answer to an action, given again when the action is sent again. What it did stays as it was, and the status is the one now.
protocol MacroAnswer {
    func with(_ status: MacroAppStatus) -> Self
}

extension MacroReceipt: MacroAnswer {
    func with(_ status: MacroAppStatus) -> MacroReceipt {
        var receipt = self
        receipt.status = status
        return receipt
    }
}

/// The last answers given, by their action's id, and what takes the last action back. In memory only: after the app has been ended
/// there's nothing to send again and nothing to undo.
struct MacroActions {
    /// How many answers are kept: enough that a retry finds its own, whatever was tapped meanwhile.
    static let kept = 32

    private var answers: [(action: UUID, answer: any MacroAnswer)] = []
    private var last: (token: Int, step: UndoStep)?
    private var tokens = 0

    func answer(to action: UUID) -> (any MacroAnswer)? { answers.first { $0.action == action }?.answer }

    mutating func keep(_ answer: any MacroAnswer, to action: UUID) {
        answers.append((action, answer))
        if answers.count > Self.kept { answers.removeFirst() }
    }

    /// Makes `step` what Undo takes back, in place of the action before it, and gives its token. Nil for an action that can't be
    /// undone, after which nothing can.
    mutating func undoable(_ step: UndoStep?) -> Int? {
        last = nil
        guard let step else { return nil }
        tokens += 1
        last = (tokens, step)
        return tokens
    }

    /// What `token` takes back, while it's the last action's and hasn't been used.
    func step(_ token: Int) -> UndoStep? { last?.token == token ? last?.step : nil }

    mutating func undone() { last = nil }

    /// A time past the deletion, at `moment`, of records with these stamps. The store stamps a deletion with the moment, or a
    /// millisecond past the copy it replaces when that's later (`RecordRules.deletionStamp`), and ignores what's older than it.
    static func past(_ stamps: [Date], _ moment: MacroApp.Moment) -> Date {
        let copy = stamps.max().map { $0.wholeMilliseconds + 1 } ?? .min
        return Date(wholeMilliseconds: max(moment.now.wholeMilliseconds, copy) + 1)
    }
}

extension MacroApp {
    /// Does what `action` asks for, once: sent again, it gets the answer it got, with the status as it is now. Only an answer is
    /// kept, so one that threw can be tried again. `work` is given the records at the moment, and nothing in it may throw once it
    /// has written.
    func once<Answer: MacroAnswer>(
        _ action: String, _ moment: Moment, _ work: (MacroRecords) throws(MacroCoreError) -> Answer
    ) throws(MacroCoreError) -> Answer {
        guard let id = UUID(uuidString: action) else { throw .invalidRequest("An action's id is a UUID, not '\(action)'") }
        let held = try records(at: moment)
        if let given = actions.answer(to: id) {
            guard let given = given as? Answer else { throw .invalidRequest("The action \(action) was another kind of action") }
            return given.with(status(moment))
        }
        let answer = try work(held)
        actions.keep(answer, to: id)
        return answer
    }
}
