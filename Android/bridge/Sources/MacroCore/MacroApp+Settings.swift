import BridgeSupport
import FoodDatabase
import Foundation
import NutritionEngine

// The Settings page, one setting at a time, and where the foods come from.

extension MacroApp {
    /// The Settings page, as `BridgeJSON` of a `MacroSettingsScreen`. Nothing is analysed for it.
    public func settingsJSON(nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        return BridgeJSON.string(MacroSettingsScreen(try records(at: moment).settings, status: status(moment)))
    }

    /// Changes one setting (a `MacroSettingChange`), and answers with the page as it is then, as `settingsJSON` has it. What's so already
    /// writes nothing. A setting the page doesn't have, or a value it doesn't offer, is `.invalidRequest`; one the store won't take throws, as
    /// any that isn't saved does, so that the page doesn't look as if it had changed. So does one that's saved when the page can't be read
    /// after it: the same again finds it saved.
    public func changeSettingJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroSettingChange = try Self.decode(requestJSON)
        let change = try Self.change(request)
        guard try putSettings(moment, change) else { throw .storage("The setting wasn't saved") }
        return BridgeJSON.string(MacroSettingsScreen(try records(at: moment).settings, status: status(moment)))
    }

    /// The food lists' names, sizes and licences, as `BridgeJSON` of a `MacroFoodData`. They're the catalog's own, so there's no moment to it.
    public func foodDataJSON() -> String {
        BridgeJSON.string(
            MacroFoodData(
                sources: catalog.sources.map(MacroFoodSource.init), packagedFoods: catalog.hasPackagedFoods,
                labels: supplementCatalog.map(MacroLabelSource.init)))
    }

    /// Changes the settings on the store's own copy of them, whoever asks: the Settings page, a plan that starts, a check-in put away. More
    /// than one of them can be waiting to try again, and a copy kept since any of them began would bring back what another has changed.
    /// Nothing is written for a change that makes no difference. Whether the store has it now.
    func putSettings(
        _ moment: Moment, _ change: (inout MacroSettings) throws(MacroCoreError) -> Void
    ) throws(MacroCoreError) -> Bool {
        let stored = MacroReading.settings(try all(MacroSettings.self))
        var settings = stored
        try change(&settings)
        guard settings != stored else { return true }
        // Past the store's own stamp too, which is ahead when this clock has been set back: under it, the change would be passed over.
        settings.updatedAt = try later(than: MacroSettings.self, id: settings.id, moment.now)
        return try save([settings], moment)[settings.id] == .written
    }

    /// What `request` does to the settings. One that says anything beside what goes with its name is refused with the rest. An hour with
    /// nothing beside it is automatic.
    private static func change(_ request: MacroSettingChange) throws(MacroCoreError) -> (inout MacroSettings) -> Void {
        switch (MacroSettingName(rawValue: request.name), request.on, request.choice, request.hour) {
        case (.allMacros, let on?, nil, nil): return { $0.showAllMacros = on }
        case (.lately, nil, let choice?, nil): if let history = DietHistory(rawValue: choice) { return { $0.dietHistory = history } }
        case (.firstHour, nil, nil, let hour): if isOnTheClock(hour) { return { $0.logFirstHour = hour } }
        case (.lastHour, nil, nil, let hour): if isOnTheClock(hour) { return { $0.logLastHour = hour } }
        default: break
        }
        // Without what was asked for: a setting's value is the person's own business.
        throw .invalidRequest("There's no such setting, or not one to set to that")
    }

    /// Whether an hour is one of the day's, or none, which is automatic.
    private static func isOnTheClock(_ hour: Int?) -> Bool { hour.map((0..<24).contains) ?? true }
}

extension MacroSettingsScreen {
    init(_ settings: MacroSettings, status: MacroAppStatus) {
        let automatic = LogHours.window(bed: settings.doseTimes?[.bedtime])
        self.init(
            allMacros: settings.showAllMacros, lately: settings.dietHistory.rawValue,
            latelyChoices: DietHistory.allCases.map { MacroChoice(id: $0.rawValue, label: $0.label) }, firstHour: settings.logFirstHour,
            lastHour: settings.logLastHour, automaticFirst: automatic.lowerBound, automaticLast: automatic.upperBound, status: status)
    }
}

extension MacroFoodSource {
    init(_ catalog: CatalogInfo) {
        self.init(
            name: catalog.name, foods: catalog.foods, license: catalog.license, attribution: catalog.attribution,
            links: catalog.links.map(MacroLink.init))
    }
}

extension MacroLabelSource {
    /// Its file says neither its name nor its licence apart, so they're as the iPhone's Settings has them.
    init(_ catalog: SupplementCatalog) {
        self.init(
            name: "NIH Dietary Supplement Label Database", labels: catalog.count, license: "Public domain", attribution: catalog.attribution,
            links: catalog.links.map(MacroLink.init))
    }
}

extension MacroLink {
    init(_ link: CatalogLink) { self.init(title: link.title, url: link.url.absoluteString) }
}
