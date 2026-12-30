import Foundation

// Which of the big food lists are on the phone, as Kotlin says it and hears back. The mirror of `:macro:shared`'s `CatalogContract.kt`, held
// to it as `MacroContract.swift` is, by the same rules.

/// Where the packaged foods and the supplements' labels are now, for `MacroApp.openCatalogsJSON`. Android can move them from one launch to
/// the next, and brings them a while after the app itself.
struct MacroCatalogsOpen: Codable, Equatable {
    /// The packaged foods' file, `off.db`. Nil when it isn't here. The first that's opened is the process's only one.
    var foods: String?
    /// The labels', `supplements.db`.
    var supplements: String?
    /// The phone's region, "us", which has the foods sold there come first. Empty when the phone says none.
    var region: String
}

struct MacroCatalogsOpened: Codable, Equatable {
    /// Whether each is open now. One that was given and isn't is no file that can be read, or foods that wait.
    var foods: Bool
    /// Whether the foods that were given are another list than the one this process has had open. They open when the app is started anew,
    /// so there's nothing to fetch again. `foods` is false then.
    var foodsNextTime = false
    var supplements: Bool
    /// Whether anything is another than before the call, so that a page that names foods asks again.
    var changed: Bool
}

/// The two, as an answer names one that isn't here. Kotlin's names for them are `MacroCatalogNames`.
enum MacroCatalogName: String, CaseIterable {
    case foods, supplements
}
