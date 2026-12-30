import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore

// What's tracked: the switches and steppers in Settings, and the cut-back on caffeine. What a step comes to and where it ends are
// NutritionEngine's (`Hydration`, `Caffeine`, `CutBackDraft`), and so is what starting or stopping a cut-back does to the settings.

extension MacroApp {
    // MARK: - Calls

    /// Settings' Tracking, as `BridgeJSON` of a `MacroTracking`. Nothing is analysed for it.
    public func trackingJSON(nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let records = try records(at: moment)
        return BridgeJSON.string(MacroTracking(records, fasting: records.runningFast(at: moment.now) != nil, status: status(moment)))
    }

    /// The cut-back that runs, or one to start (a `MacroCaffeineRequest`), as `BridgeJSON` of a `MacroCaffeineScreen`.
    public func caffeineJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroCaffeineRequest = try Self.decode(requestJSON)
        let (records, analysed) = try analysed(at: moment)
        let average = records.person(moment).flatMap { person in
            let eaten = records.eaten(on: moment.today.adding(days: -7)...moment.today)
            let known = Set((analysed.analysis?.usable ?? [:]).keys)
            return records.caffeine(on: moment.today, person, eaten: eaten, known: known, moment.calendar).weekAverage
        }
        var draft = CutBackDraft(average: average)
        switch (request.from, request.goal) {
        case (nil, nil): break
        case (let from?, let goal?):
            (draft.from, draft.goal) = (Double(from), Double(goal))
            guard Self.canCutBack(from: draft.from), draft.goal >= 0 else { throw .invalidRequest("Nobody cuts back from or to that") }
        default: throw .invalidRequest("A cut-back is from an amount a day to another")
        }
        return BridgeJSON.string(MacroCaffeineScreen(draft, average: average, settings: records.settings, status: status(moment), moment))
    }

    /// Changes one of what's tracked (a `MacroTrackingChange`), as `BridgeJSON` of a `MacroReceipt`: "saved", which the page shows, and
    /// "nothing" for what's so already. A value that no page offers is `.invalidRequest`.
    public func changeTrackingJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroTrackingChange = try Self.decode(requestJSON)
        let action = try Self.actionID(request.action)
        let change = try Self.change(request, today: moment.today)
        // A write of its own, before the switch. Not for the same tap again: another fast may have been started since.
        if request.kind == MacroTrackingKind.mealTiming.rawValue, request.on == false, actions.answered(action) == nil {
            guard try endFasts(moment) else { return BridgeJSON.string(notSaved([], moment)) }
        }
        let receipt = try once(request.action, moment) { _ throws(MacroCoreError) in
            let before = revision
            guard try putSettings(moment, change) else { return notSaved([], moment) }
            return revision == before ? nothing(moment) : tracked(.saved, moment)
        }
        return BridgeJSON.string(receipt)
    }

    // MARK: - What a change does

    /// What `request` does to the settings. One that says anything beside what goes with its kind is refused with the rest, without what was
    /// asked for: how much somebody drinks is their own business.
    private static func change(
        _ request: MacroTrackingChange, today: Day
    ) throws(MacroCoreError) -> (inout MacroSettings) throws(MacroCoreError) -> Void {
        switch (MacroTrackingKind(rawValue: request.kind), request.on, request.value, request.goal) {
        case (.supplements, let on?, nil, nil): return { $0.tracksSupplements = on }
        case (.drinks, let on?, nil, nil): return { $0.tracksDrinks = on }
        case (.mealTiming, let on?, nil, nil): return { $0.tracksMealTiming = on }
        case (.water, nil, let ml?, nil) where Hydration.targetRange.contains(ml): return { $0.waterTarget = ml }
        case (.caffeineLimit, nil, let mg?, nil) where Caffeine.limitRange.contains(mg):
            return { settings throws(MacroCoreError) in
                // The week's own is the limit then, and the page has no stepper for another.
                guard settings.caffeineCutBack == nil else { throw .invalidRequest("There's no limit to set while cutting back") }
                settings.caffeineLimit = mg
            }
        case (.bedtime, nil, let minutes?, nil) where (0..<1_440).contains(minutes) && minutes == minutes.rounded():
            return { $0 = $0.withBedtime(Int(minutes)) }
        case (.cutBack, nil, let from?, let goal?) where canCutBack(from: from) && (0..<from).contains(goal):
            return { $0 = $0.startingCutBack(from: from, goal: goal, today: today) }
        case (.stopCutBack, nil, nil, nil): return { $0 = $0.endingCutBack(today: today) }
        default: throw .invalidRequest("What's tracked has no such change")
        }
    }

    /// Whether there's a cut-back from this much a day. The stepper ends at a thousand, but the sheet opens on the week's average, which can
    /// be over it.
    private static func canCutBack(from: Double) -> Bool { (CutBackDraft.fromRange.lowerBound...1_000_000).contains(from) }
}

// MARK: - The pages

extension MacroTracking {
    init(_ records: MacroRecords, fasting: Bool, status: MacroAppStatus) {
        let (settings, stack) = (records.settings, SupplementStack(records.supplements))
        self.init(
            today: status.today, revision: status.revision, analysis: status.analysis, supplements: records.tracksSupplements,
            stackCount: stack.count, allPaused: stack.count > 0 && stack.active.isEmpty, drinks: settings.drinks, mealTiming: settings.mealTiming,
            fasting: settings.mealTiming && fasting)
        guard settings.drinks else { return }
        water = MacroWaterTarget(settings.waterTarget ?? Hydration.target(sex: records.profile?.sex ?? .unspecified), ounces: records.fluidOunces)
        if settings.caffeineCutBack == nil {
            let limit = settings.caffeineLimit ?? Caffeine.defaultLimit
            caffeineLimit = MacroStepped(limit, less: Caffeine.limit(before: limit), more: Caffeine.limit(after: limit))
        }
    }
}

extension MacroWaterTarget {
    init(_ ml: Double, ounces: Bool) {
        self.init(
            volume: MacroQuantity(ml: ml, ounces: ounces), less: Hydration.target(before: ml, ounces: ounces),
            more: Hydration.target(after: ml, ounces: ounces))
    }
}

extension MacroStepped {
    init(_ value: Double, less: Double?, more: Double?) {
        self.init(value: Int(whole: value), less: less.map { Int(whole: $0) }, more: more.map { Int(whole: $0) })
    }
}

extension MacroCaffeineScreen {
    init(_ draft: CutBackDraft, average: Double?, settings: MacroSettings, status: MacroAppStatus, _ moment: MacroApp.Moment) {
        self.init(
            today: status.today, revision: status.revision, analysis: status.analysis, average: average.map { Int(whole: $0) }, canStart: false,
            weeks: [], bedtimeMinutes: settings.minutes(.bedtime))
        if let cut = settings.caffeineCutBack {
            running = MacroCutBack(
                start: cut.start.iso, thisWeek: Int(whole: cut.limit(on: moment.today)), goal: Int(whole: cut.goal), reaches: cut.reachesGoal.iso)
            return
        }
        from = MacroStepped(draft.from, less: draft.previousFrom, more: draft.nextFrom)
        goal = MacroStepped(draft.goal, less: draft.previousGoal, more: draft.nextGoal)
        canStart = draft.canStart
        weeks = draft.weeks(from: moment.today).enumerated().map {
            MacroCutBackWeek(day: $1.first.iso, isThis: $0 == 0, limit: Int(whole: $1.limit))
        }
    }
}
