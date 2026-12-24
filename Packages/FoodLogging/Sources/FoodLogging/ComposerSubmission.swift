import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore

/// What Return logs: every part typed, each as its best food at the amount typed. Search for what's
/// ``unanswered(_:answers:)`` first, since here a query with no answer is a food that isn't there.
/// All three are empty when nothing was typed, and then there's nothing to log and the field stays.
public struct ComposerSubmission: Sendable {
    /// The foods and quick adds, in the order typed.
    public var entries: [FoodEntry]
    /// The parts nothing matched, as typed.
    public var unmatched: [String]
    /// What's still being typed, which stays in the field.
    public var keeping: String

    /// The queries to search for before Return can log.
    public static func unanswered(_ text: String, answers: [String: [FoodMatch]]) -> Set<String> {
        KnownFoods.unanswered(AddFoodText.parse(text), answers: answers)
    }

    /// The entries are all for `date`, on its day in the device's time zone, and stamped by the device's
    /// clock (`updatedAt`): ``timed(_:from:calendar:)`` gives each its own time, and its day.
    public init(_ text: String, answers: [String: [FoodMatch]], personal: [PersonalFood], date: Date) {
        let known = KnownFoods(answers: answers, personal: personal, date: date)
        var entries: [FoodEntry] = []
        var unmatched: [String] = []
        var unfinished: [String] = []
        for part in AddFoodText.loggable(AddFoodText.parse(text)) {
            switch part.kind {
            case .typing: continue
            case .quickAdd(let kcal): entries.append(ComposerReading.quickAdd(part, kcal: kcal, date: date))
            case .food:
                // "2 eggs, t": a letter on its own is a food still being typed, unless it's the end
                // of one of the person's own ("special k"). Otherwise it stays in the field.
                guard ComposerReading.searchable(part) else {
                    if let own = known.foods(for: part).first {
                        entries.append(known.entry(part, food: own.food))
                    } else {
                        unfinished.append(part.text)
                    }
                    continue
                }
                if let best = answers[part.query]?.first {
                    entries.append(known.entry(part, food: best.food))
                } else {
                    unmatched.append(part.text)
                }
            }
        }
        self.entries = entries
        self.unmatched = unmatched
        keeping = unfinished.joined(separator: ", ")
    }

    /// A second apart from `start`, so a meal keeps the order it was typed in, each on its day in
    /// `calendar`.
    public static func timed(_ entries: [FoodEntry], from start: Date, calendar: Calendar) -> [FoodEntry] {
        entries.enumerated().map { index, entry in
            var entry = entry
            entry.date = start.addingTimeInterval(Double(index))
            entry.day = Day(entry.date, calendar: calendar)
            return entry
        }
    }

    /// What stays in the field once `submitted` is logged: `keeping`, the part of it that wasn't. Typed
    /// on while Return's foods were found, it keeps what came after too: left whole, a second Return
    /// would log them again. Typed over, it's left as it is.
    public static func left(in text: String, submitted: String, keeping: String) -> String {
        guard text != submitted else { return keeping }
        guard text.hasPrefix(submitted) else { return text }
        let after = String(text.dropFirst(submitted.count).drop { $0 == "," || $0.isWhitespace })
        return [keeping, after].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}
