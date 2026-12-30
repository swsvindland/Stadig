import Foundation
import NutritionEngine
import SystemCore

@testable import MacroCore

// What the stack of supplements, its editor, the cut-back on caffeine and Settings' Tracking send and are sent, for `MacroContractTests`' golden
// files.

extension MacroSupplementsScreen {
    /// Two that are taken, one of them on days of its own, and one that's paused: `macro-supplements.json`, and Kotlin's fixture too.
    static let contractThree = MacroSupplementsScreen(
        today: "2026-12-14", revision: 3, analysis: 2, isOn: true, count: 3, pausedCount: 1,
        active: [
            MacroStackItem(
                id: contractID(1).uuidString, name: "Fish oil", form: "softgel",
                schedule: [MacroSchedule(serving: MacroServing(count: 2, unit: "softgels"), times: ["morning", "evening"])], paused: false),
            MacroStackItem(
                id: contractID(2).uuidString, name: "Pre-workout", brand: "Own", form: "powder",
                schedule: [
                    MacroSchedule(serving: MacroServing(count: 1.5, unit: "scoops"), times: ["afternoon"], days: "training days"),
                    MacroSchedule(serving: MacroServing(count: 0.5, unit: "scoops"), times: ["morning"], days: "sat, sun"),
                ], paused: false),
        ],
        paused: [
            MacroStackItem(
                id: contractID(3).uuidString, name: "Zinc", form: "tablet",
                schedule: [MacroSchedule(serving: MacroServing(count: 1, unit: "tablet"), times: ["midday"])], paused: true)
        ])
}

extension MacroSupplementDraft {
    /// One read from its label, with a line of each kind and a dose on each kind of days, and an amount that isn't a number.
    static let contractTyped = MacroSupplementDraft(
        id: contractID(40).uuidString, isNew: false, name: "Night mix", brand: "Own", serving: "2.5", unit: "wafer",
        lines: [
            MacroLineDraft(id: 0, name: "Calories", amount: "15", unit: "kcal"), MacroLineDraft(id: 1, name: "Magnesium", amount: "50", unit: "mg"),
            MacroLineDraft(id: 2, name: "Vitamin D3", amount: "1,000", unit: "IU"), MacroLineDraft(id: 3, name: "EPA", amount: "216", unit: "mg"),
            MacroLineDraft(id: 4, name: "Sugar", amount: "2", unit: "g"), MacroLineDraft(id: 5, name: "Melatonin", amount: "3", unit: "mg"),
            MacroLineDraft(id: 7, name: "Zinc", amount: "11 mg", unit: "mg"),
        ], nextLine: 8,
        doses: [
            MacroDoseDraft(id: contractID(41).uuidString, time: "morning", count: 1, days: MacroDoseDays(kind: "everyDay", weekdays: [])),
            MacroDoseDraft(id: contractID(42).uuidString, time: "midday", count: 2, days: MacroDoseDays(kind: "weekdays", weekdays: [1, 4])),
            MacroDoseDraft(
                id: contractID(43).uuidString, time: "evening", count: 50,
                days: MacroDoseDays(kind: "everyOtherDay", weekdays: [], from: "2026-12-14")),
            MacroDoseDraft(id: contractID(44).uuidString, time: "bedtime", count: 1, days: MacroDoseDays(kind: "trainingDays", weekdays: [])),
        ], paused: true, showsAll: false, mark: ".")
}

extension MacroSupplementEditorScreen {
    /// `macro-supplement-editor.json`, and Kotlin's fixture too: what's said of `contractTyped` by the app itself.
    static func contractTyped() throws -> MacroSupplementEditorScreen {
        let draft = MacroSupplementDraft.contractTyped
        let facts = SupplementFacts(id: "label:1", name: draft.name, unit: draft.unit, ingredients: [], source: .label)
        let stored = Supplement(id: contractID(40), facts: facts, doses: [], updatedAt: MacroCoreSuites.MacroAppTests.date(HandLog.now))
        let read = try ReadSupplement(
            draft, over: stored, today: MacroCoreSuites.MacroAppTests.monday, now: MacroCoreSuites.MacroAppTests.date(HandLog.now))
        return MacroSupplementEditorScreen(editor: MacroSupplementEditor(draft, read))
    }
}

/// What the stack's pages ask for: `macro-supplement-requests.json`, and Kotlin's fixture too.
struct MacroSupplementRequests: Codable, Equatable {
    var open: MacroSupplementEditorRequest
    var add: MacroSupplementEditorRequest
    var label: MacroSupplementEditorRequest
    var typed: MacroSupplementEditorRequest
    var more: MacroSupplementEditorRequest
    var save: MacroSupplementSave
    var pause: MacroSupplementPause
    var remove: MacroSupplementRemove

    static let contractEach = MacroSupplementRequests(
        open: MacroSupplementEditorRequest(id: contractID(1).uuidString, mark: ","), add: MacroSupplementEditorRequest(mark: "."),
        label: MacroSupplementEditorRequest(start: MacroSupplementStart(label: "dsld:12345"), mark: "."),
        typed: MacroSupplementEditorRequest(start: MacroSupplementStart(barcode: "2000000008882", name: "Fish oil"), mark: "."),
        more: MacroSupplementEditorRequest(
            draft: .contractTyped, edit: MacroSupplementEdit(kind: "more", id: contractID(42).uuidString), mark: "."),
        save: MacroSupplementSave(action: contractAction, draft: .contractTyped),
        pause: MacroSupplementPause(action: contractAction, id: contractID(2).uuidString, paused: true),
        remove: MacroSupplementRemove(action: contractAction, id: contractID(3).uuidString))
}

/// A search for a bottle and what it finds, one of theirs and one of the database's, nothing, and nothing while that isn't here:
/// `macro-supplement-labels.json`, and Kotlin's fixture too.
struct MacroSupplementLabelContract: Codable, Equatable {
    var search: MacroSupplementSearch
    var found: MacroSupplementMatches
    var none: MacroSupplementMatches
    var notHere: MacroSupplementMatches

    static let contractEach = MacroSupplementLabelContract(
        search: MacroSupplementSearch(text: "energy"),
        found: MacroSupplementMatches(
            isHere: true, noMatches: false,
            matches: [
                MacroSupplementMatch(
                    stack: contractID(1).uuidString, name: "Energy bites", serving: MacroServing(1, of: "capsule"),
                    highlights: [
                        MacroNutrientAmount(amount: MacroQuantity(value: 100, unit: "mg"), name: "caffeine"),
                        MacroNutrientAmount(amount: MacroQuantity(value: 1.1, unit: "g"), name: "omega-3"),
                    ]),
                MacroSupplementMatch(
                    label: "dsld:12345", name: "Energy shot", brand: "Made Up Labs", serving: MacroServing(2, of: "capsule"), highlights: []),
            ]),
        none: MacroSupplementMatches(isHere: true, noMatches: true, matches: []),
        notHere: MacroSupplementMatches(isHere: false, noMatches: false, matches: []))
}

extension MacroCaffeineScreen {
    /// One to start, from the week's average: `macro-caffeine.json`, and Kotlin's fixture too.
    static let contractNew = MacroCaffeineScreen(
        today: "2026-12-14", revision: 3, analysis: 2, from: MacroStepped(value: 300, less: 290, more: 310),
        goal: MacroStepped(value: 150, less: 125, more: 175), average: 304, canStart: true,
        weeks: [
            MacroCutBackWeek(day: "2026-12-14", isThis: true, limit: 240), MacroCutBackWeek(day: "2026-12-21", isThis: false, limit: 180),
            MacroCutBackWeek(day: "2026-12-28", isThis: false, limit: 150),
        ], bedtimeMinutes: 1_350)

    /// One that runs: `macro-caffeine-running.json`.
    static let contractRunning = MacroCaffeineScreen(
        today: "2026-12-14", revision: 3, analysis: 2,
        running: MacroCutBack(start: "2026-12-06", thisWeek: 240, goal: 200, reaches: "2026-12-20"), canStart: false, weeks: [], bedtimeMinutes: 30)
}

extension MacroTracking {
    /// All of it on, with a fast that runs: `macro-tracking.json`, and Kotlin's fixture too.
    static let contractOn = MacroTracking(
        today: "2026-12-14", revision: 3, analysis: 2, supplements: true, stackCount: 3, allPaused: false, drinks: true,
        water: MacroWaterTarget(volume: MacroQuantity(value: 3, unit: "L"), less: 2750, more: 3250),
        caffeineLimit: MacroStepped(value: 400, less: 375, more: 425), mealTiming: true, fasting: true)
    /// None of it: `macro-tracking-off.json`.
    static let contractOff = MacroTracking(
        today: "2026-12-14", revision: 1, analysis: 1, supplements: false, stackCount: 0, allPaused: false, drinks: false, mealTiming: false,
        fasting: false)
}

/// What the cut-back's sheet and Settings' Tracking ask for: `macro-tracking-requests.json`, and Kotlin's fixture too.
struct MacroTrackingRequests: Codable, Equatable {
    var sheet: MacroCaffeineRequest
    var off: MacroTrackingChange
    var water: MacroTrackingChange
    var cutBack: MacroTrackingChange
    var stop: MacroTrackingChange

    static let contractEach = MacroTrackingRequests(
        sheet: MacroCaffeineRequest(from: 300, goal: 150), off: MacroTrackingChange(action: contractAction, kind: "mealTiming", on: false),
        water: MacroTrackingChange(action: contractAction, kind: "water", value: 3250),
        cutBack: MacroTrackingChange(action: contractAction, kind: "cutBack", value: 300, goal: 150),
        stop: MacroTrackingChange(action: contractAction, kind: "stopCutBack"))
}
