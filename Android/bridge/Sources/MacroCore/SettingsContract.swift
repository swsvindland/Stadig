// The Settings page and its "Food data" as Kotlin reads them: held to Kotlin's own of the same names by `ContractTests` and the golden files. The
// words on the page are Kotlin's, but for the answers to "Lately" and what the food list says of itself.

/// What's set on the Settings page, and what each can be set to. A change is answered with all of it.
struct MacroSettingsScreen: Codable, Equatable {
    /// Whether carbs and fat are shown beside calories and protein.
    var allMacros: Bool
    /// How the person has been eating, as they last said: the `id` of one of `latelyChoices`.
    var lately: String
    /// Every answer to it, in the order to list them.
    var latelyChoices: [MacroChoice]
    /// The first and the last hour the Log tab offers, 0 to 23 on the clock, each nil while it's automatic. They can be the wrong way round:
    /// Log reads them the right way.
    var firstHour: Int?
    var lastHour: Int?
    /// The hours automatic comes to now, whether or not it's what's set.
    var automaticFirst: Int
    var automaticLast: Int
    /// As of this answer: a change moves the revision, and every page is asked for again.
    var status: MacroAppStatus
}

/// One setting as it should be, never a turn of what it was, so that a tap sent twice comes to the same. Only what goes with its name is
/// there: `on` for carbs and fat, `choice` for Lately, and for an hour `hour`, or nothing for automatic.
struct MacroSettingChange: Codable, Equatable {
    /// A `MacroSettingName` raw value.
    var name: String
    var on: Bool?
    /// The `id` of one of `latelyChoices`.
    var choice: String?
    /// 0 to 23.
    var hour: Int?
}

/// The settings the page changes here. Tracking and the life modes have calls of their own.
enum MacroSettingName: String, CaseIterable {
    case allMacros, lately, firstHour, lastHour
}

/// Where the foods to search come from, and what their licences ask to be shown.
struct MacroFoodData: Codable, Equatable {
    /// Each food list that's open. None means it couldn't be opened, or that there isn't one.
    var sources: [MacroFoodSource]
    /// Whether packaged foods are among them.
    var packagedFoods: Bool
    /// The database of supplements' labels, when it's here.
    var labels: MacroLabelSource?
}

/// A food list, in its own words.
struct MacroFoodSource: Codable, Equatable {
    var name: String
    /// How many foods it has.
    var foods: Int
    var license: String
    /// Its whole notice.
    var attribution: String
    /// The addresses in the notice, to open.
    var links: [MacroLink]
}

/// The label database, in its own words, as a food list is.
struct MacroLabelSource: Codable, Equatable {
    var name: String
    /// How many labels it has.
    var labels: Int
    var license: String
    var attribution: String
    var links: [MacroLink]
}

struct MacroLink: Codable, Equatable {
    var title: String
    var url: String
}
