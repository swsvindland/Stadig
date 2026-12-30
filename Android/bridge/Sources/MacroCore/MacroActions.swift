import Foundation
import NutritionEngine
import SystemRecords

/// What takes the last action back.
enum UndoStep: Equatable {
    /// Foods that were logged: they're deleted.
    case added([UUID])
    /// Foods as they were before an edit.
    case edited([FoodEntry])
    /// Foods as they were before a move, and the copies it left on other days.
    case moved([FoodEntry], copies: [UUID])
    /// Foods as they were, and a time past their deletion, which bringing them back has to be stamped with at the least.
    case deleted([FoodEntry], past: Date)
    /// The same for a saved meal.
    case meal(SavedMeal, past: Date)
    /// Water that was added: it's deleted.
    case water(UUID)
    /// Doses that were marked taken, each with the stamp it got: those that have been marked again since stay.
    case doses([UUID: Date])
    /// A fast that was started: it's deleted.
    case fastStarted(UUID)
    /// One that was ended by hand: its end is taken off.
    case fastEnded(UUID)

    /// The records it changes.
    var ids: Set<UUID> {
        switch self {
        case .added(let ids): Set(ids)
        case .edited(let foods), .deleted(let foods, _): Set(foods.map(\.id))
        case .moved(let foods, let copies): Set(foods.map(\.id) + copies)
        case .meal(let meal, _): [meal.id]
        case .water(let id), .fastStarted(let id), .fastEnded(let id): [id]
        case .doses(let marks): Set(marks.keys)
        }
    }
}

/// An answer to an action, given again when the action is sent again.
protocol MacroAnswer {
    /// Whether the action wrote anything.
    var wrote: Bool { get }

    /// What the line about it says was done; nil for an answer that has none. One with a receipt in it gives that one's.
    var said: MacroReceiptKind? { get }

    /// Given again: what it did stays as it was, and the status is the one now.
    func again(with status: MacroAppStatus) -> Self
}

extension MacroAnswer {
    var said: MacroReceiptKind? { nil }
}

extension MacroComposerLogged: MacroAnswer {
    var wrote: Bool { receipt.wrote }
    var said: MacroReceiptKind? { receipt.said }

    func again(with status: MacroAppStatus) -> MacroComposerLogged {
        var logged = self
        logged.receipt = receipt.again(with: status)
        return logged
    }
}

extension MacroReceipt: MacroAnswer {
    var wrote: Bool { said?.wrote ?? false }
    var said: MacroReceiptKind? { MacroReceiptKind(rawValue: kind) }

    func again(with status: MacroAppStatus) -> MacroReceipt {
        var receipt = self
        receipt.repeated = true
        receipt.status = status
        return receipt
    }
}

/// The last actions that wrote something, by their id with the call each was sent to and its answer, and what takes the last few
/// back. In memory only: after the app has been ended there's nothing to send again and nothing to undo.
struct MacroActions {
    struct Answered {
        var action: UUID
        var call: String
        var answer: any MacroAnswer
    }

    /// How many answers are kept: enough that a retry finds its own, whatever was tapped meanwhile.
    static let kept = 32

    /// How many actions can still be taken back. The page offers one's Undo until the next one's receipt is there, which is after that was
    /// written, and an Undo that failed is tried again whenever the person likes.
    static let keptSteps = 8

    private var answers: [Answered] = []
    private var steps: [(token: Int, step: UndoStep)] = []
    private var tokens = 0
    /// The tokens that have been used.
    private var undone: Set<Int> = []
    /// The foods logged by the action of a token, the last one's or not.
    private var logged: [Int: Set<UUID>] = [:]

    func answered(_ action: UUID) -> Answered? { answers.first { $0.action == action } }

    mutating func keep(_ answer: any MacroAnswer, to action: UUID, sentTo call: String) {
        answers.append(Answered(action: action, call: call, answer: answer))
        if answers.count > Self.kept { answers.removeFirst() }
    }

    /// Keeps `step`, and gives the token that takes it back. An earlier action on any of the same records can't be taken back any more: it
    /// would undo this one with it.
    mutating func undoable(_ step: UndoStep) -> Int {
        steps.removeAll { !$0.step.ids.isDisjoint(with: step.ids) }
        tokens += 1
        steps.append((tokens, step))
        if steps.count > Self.keptSteps { steps.removeFirst() }
        if case .added(let ids) = step { logged[tokens] = Set(ids) }
        return tokens
    }

    /// What `token` takes back, while it's kept and hasn't been used.
    func step(_ token: Int) -> UndoStep? { steps.first { $0.token == token }?.step }

    /// Whether what `token` takes back has been taken back, whatever has been done since.
    func isUndone(_ token: Int) -> Bool { undone.contains(token) }

    /// The foods that `token` takes back by deleting them, whatever has been done since. Nil for one that takes back something else.
    func logged(_ token: Int) -> Set<UUID>? { logged[token] }

    /// `token` has been used.
    mutating func use(_ token: Int) {
        undone.insert(token)
        steps.removeAll { $0.token == token }
    }

    /// Lets go of what takes the last actions back: it holds records as they were, and others have come in their place.
    mutating func forgetSteps() { steps = [] }

    /// Lets go of all of it. The tokens go on: an old one stays one that takes nothing back.
    mutating func forget() {
        let last = tokens
        self = MacroActions()
        tokens = last
    }

    /// A time past the deletion, at `moment`, of records with these stamps. The store stamps a deletion with the moment, or a
    /// millisecond past the copy it replaces when that's later (`RecordRules.deletionStamp`), and ignores what's older than it.
    static func past(_ stamps: [Date], _ moment: MacroApp.Moment) -> Date {
        let copy = stamps.max().map { $0.wholeMilliseconds + 1 } ?? .min
        return Date(wholeMilliseconds: max(moment.now.wholeMilliseconds, copy) + 1)
    }
}

extension MacroApp {
    /// Does what `action` asks for, once: sent again, it gets the answer it got, with the status as it is now. Only the answer to
    /// what wrote something is kept, so one that threw can be tried again, and so can one that found nothing to do or that the
    /// store took none of. An id is one call's: another call sent with it is refused, or a delete could be answered with a log's
    /// receipt. `call` is the calling function's name, and isn't given. `work` is given the records at the moment, and nothing in
    /// it may throw once it has written.
    func once<Answer: MacroAnswer>(
        _ action: String, _ moment: Moment, call: String = #function, _ work: (MacroRecords) throws(MacroCoreError) -> Answer
    ) throws(MacroCoreError) -> Answer {
        let id = try Self.actionID(action)
        let held = try records(at: moment)
        if let given: Answer = try answer(to: id, sentTo: call, moment) { return given }
        let before = revision
        let answer: Answer
        do throws(MacroCoreError) {
            answer = try work(held)
        } catch {
            // The person is told that nothing was done, and may do it again.
            assert(revision == before, "\(call) wrote and then threw")
            throw error
        }
        assert(!(answer.said.map(MacroReceiptKind.unsent.contains) ?? false), "\(call) answers with a kind that Kotlin has no words for")
        if answer.wrote { actions.keep(answer, to: id, sentTo: call) }
        return answer
    }

    static func actionID(_ action: String) throws(MacroCoreError) -> UUID {
        guard let id = UUID(uuidString: action) else { throw .invalidRequest("An action's id is a UUID, not '\(action)'") }
        return id
    }

    /// The answer `action` got from `call`, with the status as it is now; nil when it has had none. Only once the records are read
    /// for the moment, which the status is of.
    func answer<Answer: MacroAnswer>(to action: UUID, sentTo call: String, _ moment: Moment) throws(MacroCoreError) -> Answer? {
        guard let given = actions.answered(action) else { return nil }
        guard given.call == call, let answer = given.answer as? Answer else {
            throw Self.anothers(action.uuidString, sentTo: given.call, now: call)
        }
        return answer.again(with: status(moment))
    }

    /// `action` was sent for something else before. Only the calls are named, and nothing of what was asked of them: this ends in the log,
    /// where nobody's answers belong.
    static func anothers(_ action: String, sentTo call: String, now other: String) -> MacroCoreError {
        func name(_ call: String) -> Substring { call.prefix { $0 != " " } }
        return .invalidRequest("The action \(action) was sent to \(name(call)), and now to \(name(other)), or for something else")
    }
}
