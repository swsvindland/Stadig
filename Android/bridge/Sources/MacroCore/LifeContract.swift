import Foundation
import SystemCore

// The finish line and the life modes as Kotlin gets them: their rows on Plan, and the sheets that set them. The finish line is
// NutritionEngine's (`FinishWaist`), and a period's dates are SystemCore's (`LifeModePeriod`), as in every app's editor. Kotlin only
// shows them, and says what each kind is for.

// MARK: - The finish line

/// The waist a managed cut runs to: Plan's row, and what the sheet opens on.
struct MacroFinishLine: Codable, Equatable {
    /// In `unit`, to the half centimetre or the quarter inch: "82.5", with a point for its mark.
    var waist: String
    /// "cm" or "in".
    var unit: String
    /// Whether that's the default, 0.46 of their height, rather than their own.
    var isDefault: Bool
    /// The default, the same way.
    var standard: String
}

/// The sheet as it opens, or after a key.
struct MacroFinishLineRequest: Codable, Equatable {
    /// What's in the field, as typed. Nil as it opens.
    var text: String?
}

struct MacroFinishLineScreen: Codable, Equatable {
    var line: MacroFinishLine
    /// Whether what's typed is a waist a line can be set to.
    var canSave: Bool
}

/// Sets the finish line to what's typed, or without `text`, to the default again.
struct MacroFinishLineSave: Codable, Equatable {
    var action: String
    var text: String?
    /// The one it was typed in, "cm" or "in": the person's can have changed from it since.
    var unit: String
}

// MARK: - Life modes

/// A period that isn't over: a row on Plan.
struct MacroLifeRow: Codable, Equatable {
    var id: String
    /// "vacation", "crunch", "injury" or "illness".
    var kind: String
    /// What the kind is called.
    var label: String
    /// Its last day. Nil for one that runs until it's better.
    var end: String?
}

/// A period as its sheet has it.
struct MacroLifeDraft: Codable, Equatable {
    var id: String
    /// The `MacroLifeModes` raw value it's started as: "vacation", "ill" or "crunch". Nil for one that was there when the sheet opened.
    var choice: String?
    var start: String
    /// The end it has. Kept while it's open-ended, for the switch to bring back; the picker shows `MacroLifeScreen.until`.
    var end: String?
    /// "Until it's better": false for a kind that can't be.
    var openEnded: Bool
}

/// The sheet as it opens, on a period that's there (`id`) or a new one (`choice`, a `MacroLifeModes` raw value), or with a `draft` that
/// was changed.
struct MacroLifeRequest: Codable, Equatable {
    var id: String?
    var choice: String?
    var draft: MacroLifeDraft?
    /// The date in the draft that was just picked, "start" or "end", for the other to give way.
    var moved: String?
}

struct MacroLifeAnswer: Codable, Equatable {
    /// Nil when the period has gone: the sheet closes.
    var screen: MacroLifeScreen?
}

struct MacroLifeScreen: Codable, Equatable {
    var draft: MacroLifeDraft
    /// As in `MacroLifeRow`.
    var kind: String
    var label: String
    /// Not saved yet: nothing to end or delete.
    var isNew: Bool
    /// Whether "Until it's better" is asked.
    var allowsOpenEnd: Bool
    /// The end the picker shows while it isn't open-ended, never before the start.
    var until: String
    var canSave: Bool
    /// Whether it has begun, so that today can be its last day.
    var canEndToday: Bool
}

/// Saves the period in the sheet, or ends or deletes it.
struct MacroLifeSave: Codable, Equatable {
    var action: String
    /// A `MacroLifeSaveKind` raw value.
    var kind: String
    var draft: MacroLifeDraft
}

/// What a `MacroLifeSave` does. Kotlin's names for them are `MacroLifeSaves`, and `macro-life-saves.json` holds the two to one list.
enum MacroLifeSaveKind: String, CaseIterable {
    case save, endToday, delete
}
