import Foundation

// The composer's words as Kotlin sends them, and what they come to. `MacroContract.swift` says how the contract is kept; Kotlin's
// mirror of these is `:macro:shared`'s `ComposerContract.kt`.

/// What's typed in a composer's field, and the day that field logs to.
struct MacroComposerRequest: Codable, Equatable {
    var text: String
    /// "2026-12-14", or nil for today, whichever day that is by now.
    var day: String?
    /// Whether to search for the words that have no answer yet. Without it only what's known already answers, at once: the person's own
    /// foods, and what was found before.
    var search: Bool
    /// The text that was logged while the person typed on, for `text` to be told from it (`MacroComposerScreen.text`), and what that log
    /// answered to keep of it. Nil when nothing was logged since the field was last put right.
    var submitted: String?
    var keeping: String?
}

/// What the words typed come to, and what logging them would leave of the day.
struct MacroComposerScreen: Codable, Equatable {
    /// The text this is about: the one it was asked for, or what's left of that once what was `submitted` is taken out.
    var text: String
    /// Whether some of the words have no answer yet, so that asking with `search` would say more.
    var searching: Bool
    /// Whether there's a food catalog to search. Without one only the person's own foods are found, and words that nothing was found for
    /// aren't said to be in no catalog.
    var hasCatalog: Bool
    /// What the food being typed could be, best first, at the amount typed.
    var matches: [MacroMatch]
    /// The foods typed before it, as they'd be logged with it.
    var earlier: [MacroComposerPart]
    /// The one-tap foods, best first. Only with nothing typed, and where the composer logs to today. The screens keep the first they get
    /// while the field is open, and after a log too, as iOS does: the next answer has others, and a second tap would land on one of them.
    var tiles: [MacroTile]
    /// The food the tiles go with, in lower case: "chicken" for "Goes with chicken". Nil when they're what's usually eaten around now.
    var goesWith: String?
    var header: MacroTypingHeader
    /// How many foods and quick adds Return would log.
    var foods: Int
}

/// One thing the food being typed could be.
struct MacroMatch: Codable, Equatable {
    /// What a tap on it sends back (`MacroComposerLog.pick`): that logs what this row says, whatever has been logged or found since. It's
    /// another in each answer, also for a row that says the same.
    var id: String
    /// "food"; "quickAdd", calories with no food; "unmatched", words that nothing was found for.
    var kind: String
    /// The name a food is said by, or the words nothing was found for.
    var name: String
    /// The rest of the catalog's name, which tells it from the next one.
    var rest: String?
    /// As the catalog has it, "Yogurt, Greek, plain, nonfat", for the line that says it couldn't be saved.
    var fullName: String
    /// Nil for what isn't a food.
    var amount: String?
    var kcal: Int
    var protein: Int
    /// The food's emoji. Nil for what isn't a food.
    var marker: String?
}

/// A food typed before the one being typed. With neither `kcal` nor `unmatched` there's no answer for it yet.
struct MacroComposerPart: Codable, Equatable {
    /// As typed.
    var text: String
    /// The food's name and amount; nil for calories with no food.
    var name: String?
    var amount: String?
    var marker: String?
    var kcal: Int?
    /// Whether nothing was found for it.
    var unmatched: Bool
}

/// A food logged with one tap, at its usual amount.
struct MacroTile: Codable, Equatable {
    /// What a tap on it sends back (`MacroComposerLog.tile`).
    var id: String
    var name: String
    /// The name it's said by, with how it was cooked when the catalog says.
    var spokenName: String
    /// As the catalog has it, for the line that says it couldn't be saved.
    var fullName: String
    var amount: String
    var kcal: Int
    var marker: String
}

/// What's left of the day now, and after what's typed (`TypingSummary`, field for field).
struct MacroTypingHeader: Codable, Equatable {
    /// "left", under a calorie target; or "logged".
    var reading: String
    /// Calories now: below 0 when more than the target is logged.
    var now: Int
    /// Calories with what's typed. Nil while nothing typed would add any food.
    var after: Int?
    /// How much of the calorie target is counted after it, 0 to 1. Nil without one.
    var fraction: Double?
    /// Grams left of each target after it, never below 0. Nil without a target.
    var protein: Int?
    var carbs: Int?
    var fat: Int?
}

/// A tap that logs from the composer. With neither `pick` nor `tile` it's Return: every food typed.
struct MacroComposerLog: Codable, Equatable {
    /// A UUID of the tap's own. The same request tried again has the same one, since it can be several foods: none goes in twice. It then
    /// logs on the first tap's day and at its time, however much later it is, so anything typed or tapped anew has an id of its own.
    var action: String
    /// What's typed; for a `pick`, the text its answer was about (`MacroComposerScreen.text`).
    var text: String
    /// The day to log to; nil for today.
    var day: String?
    /// The `MacroMatch` tapped: it's logged with the foods typed before it.
    var pick: String?
    /// The `MacroTile` tapped: it's logged by itself, and what's typed stays.
    var tile: String?
}

/// What a tap in the composer logged, and what of its words is still to be logged.
struct MacroComposerLogged: Codable, Equatable {
    /// "nothing", which isn't said, when nothing typed could be logged.
    var receipt: MacroReceipt
    /// What stays in the field. With nothing logged it's all of it, with what hasn't been read yet in front for the next Return: a field
    /// takes this then too. Else it's that, the words nothing was found for, and after Return a last letter, which is a food still being
    /// typed. A tap on a match drops that one, and either drops an amount of nothing ("200"), as on iOS.
    var keeping: String
    /// The words nothing was found for, for the logger to open with. They're in `keeping` too, for as long as Android has no logger that
    /// takes them.
    var find: String?
}
