import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords

/// The store's records as every call takes them. They're read once and then kept in step by each write (`take`), so what a tap
/// logs shows without the years before it being read again. After a write they are what a fresh read would give, down to the order
/// of foods eaten at one moment (`MacroPatchTests`).
struct MacroRecords: Equatable {
    var profile: SharedProfile?
    var settings: MacroSettings
    /// Food in date order, split at the moment of a call that found the split out of date.
    var foodLog: FoodLog
    var weighIns: [WeighIn]
    var dayStatus: [DayStatus]
    var plan: PhasePlan?
    var checkIns: [CheckIn]
    var supplements: [Supplement]
    var supplementLogs: [SupplementLog]
    var water: [WaterLog]
    var fasts: [Fast]
    var lifeModes: [LifeModePeriod]
    /// Newest first, as the store has them.
    var savedMeals: [SavedMeal]
    var ownRecords: OwnRecords

    /// The person's own foods, stars and corrections, which are asked before a catalog is.
    var own: OwnFoods { ownRecords.own }

    var onboarded: Bool { MacroReading.onboarded(profile: profile, settings: settings) }

    /// The person's choice, or until they've made one, whether there's a stack: paused ones count, as a pause is a break.
    var tracksSupplements: Bool { settings.supplements(hasStack: !supplements.isEmpty) }

    /// The records as NutritionEngine takes them for `moment`, without what Stadig Lift publishes on iOS: no training calendar
    /// and no strength or measurements until the Android apps share them. Nil without a profile.
    func macroState(_ moment: MacroApp.Moment) -> MacroState? {
        guard let profile else { return nil }
        return MacroState(
            profile: profile, settings: settings, entries: foodLog.all, weighIns: weighIns, dayStatus: dayStatus, plan: plan,
            lifeModes: lifeModes, calendar: nil, lift: nil, checkIns: checkIns, supplements: supplements,
            supplementLogs: supplementLogs, water: water, fasts: fasts, today: moment.today, now: moment.now, readsLift: false)
    }

    /// All of a day's food in date order, food for later included. By place, since copying years of entries about to look at their
    /// days costs more than the looking.
    func entries(on days: ClosedRange<Day>) -> [FoodEntry] {
        let all = foodLog.all
        return all.indices.filter { days.contains(all[$0].day) }.map { all[$0] }
    }

    func entries(on day: Day) -> [FoodEntry] { entries(on: day...day) }

    /// The entries with these ids, in date order.
    func entries(_ ids: Set<UUID>) -> [FoodEntry] {
        let all = foodLog.all
        return all.indices.filter { ids.contains(all[$0].id) }.map { all[$0] }
    }

    // MARK: Keeping in step

    /// Puts what a write stored in its place, and takes out what it deleted. Says when that has to be analysed, and nil for a kind
    /// that isn't kept in step: then everything has to be read again. The kinds here are those saved from the pages food is logged
    /// on, minutes apart, and the settings, where a switch waits for its answer; a plan changes once in weeks, and can wait for the
    /// reading. Another kind gets a case here and one in `MacroPatchTests`, which compares with a fresh read.
    mutating func take<Record: StoredRecord>(
        _ type: Record.Type, saved: [Record], deleted: Set<UUID>, now: Date
    ) -> MacroApp.AnalysisDue? {
        // Each in the order `MacroReading` has it, and the store's own where that leaves two equal.
        switch type {
        case is FoodEntry.Type:
            let all = Self.merged(foodLog.all, saved, deleted) { a, b in a.date != b.date ? a.date < b.date : Self.comesBefore(a, b) }
            foodLog = FoodLog(sorted: all, now: now)
            return .settle
        case is SavedMeal.Type:
            savedMeals = Self.merged(savedMeals, saved, deleted, by: Self.comesBefore)
            return .settle
        case is DayStatus.Type:
            dayStatus = Self.merged(dayStatus, saved, deleted, by: Self.comesBefore)
            return .settle
        case is WeighIn.Type:
            weighIns = Self.merged(weighIns, saved, deleted) { a, b in a.date != b.date ? a.date < b.date : Self.comesBefore(a, b) }
            return .now
        case is CheckIn.Type:
            checkIns = Self.merged(checkIns, saved, deleted) { a, b in
                if a.day != b.day { return a.day < b.day }
                return a.updatedAt != b.updatedAt ? a.updatedAt < b.updatedAt : Self.comesBefore(a, b)
            }
            return .now
        // What a dose holds, a glass and a fast count toward the day where it's shown, straight from the records. The week's vitamins, the
        // check-in and the actions are the analysis's, and wait as they do for food.
        case is Supplement.Type:
            supplements = MacroReading.supplements(Self.merged(supplements, saved, deleted, by: Self.comesBefore))
            return .settle
        case is SupplementLog.Type:
            supplementLogs = Self.merged(supplementLogs, saved, deleted) { a, b in
                a.date != b.date ? a.date < b.date : Self.comesBefore(a, b)
            }
            return .settle
        case is WaterLog.Type:
            water = Self.merged(water, saved, deleted) { a, b in a.date != b.date ? a.date < b.date : Self.comesBefore(a, b) }
            return .settle
        case is Fast.Type:
            fasts = Self.merged(fasts, saved, deleted) { a, b in a.start != b.start ? a.start < b.start : Self.comesBefore(a, b) }
            return .settle
        // What's logged keeps its numbers, so there's nothing in these to analyse.
        case is CustomFoodRecord.Type:
            ownRecords.foods = Self.merged(ownRecords.foods, saved, deleted, by: Self.comesBefore)
            return .no
        case is FoodCorrection.Type:
            ownRecords.corrections = Self.merged(ownRecords.corrections, saved, deleted, by: Self.comesBefore)
            return .no
        case is FavoriteRecord.Type:
            ownRecords.favorites = Self.merged(ownRecords.favorites, saved, deleted, by: Self.comesBefore)
            return .no
        case is MacroSettings.Type:
            // The ones in force are held, and not the others there may be: any other change can put another in force, which only a reading finds.
            guard deleted.isEmpty, saved.count == 1, let changed = Self.asRead(saved[0]) as? MacroSettings, changed.id == settings.id,
                changed.onboardedAt == settings.onboardedAt
            else { return nil }
            let before = settings
            settings = changed
            if changed.differsOnlyInWhatsShown(from: before) { return .no }
            // The day's caffeine and water are worked out by what's tracked, and no target is.
            return changed.differsOnlyInTracking(from: before) ? .settle : .now
        default: return nil
        }
    }

    /// `held` with what was saved in place of its older copies and without what was deleted, in the order a fresh read has.
    private static func merged<Held: StoredRecord, Record: StoredRecord>(
        _ held: [Held], _ saved: [Record], _ deleted: Set<UUID>, by areInOrder: (Held, Held) -> Bool
    ) -> [Held] {
        // The last one given under an id is the one the store has.
        var stored: [UUID: Held] = [:]
        for record in saved { stored[record.id] = asRead(record) as? Held }
        let replaced = deleted.union(saved.map(\.id))
        // A few new ones after years in order: Swift's sort finds the run and merges the rest into it.
        return (held.filter { !replaced.contains($0.id) } + stored.values).sorted(by: areInOrder)
    }

    /// A record as the store gives it back: through its JSON, so that its dates are to the millisecond. Nil for one that wouldn't
    /// be read, which a fresh read leaves out too.
    private static func asRead<Record: StoredRecord>(_ record: Record) -> Record? {
        guard let payload = try? SystemJSON.encoder().encode(record) else { return nil }
        return try? RecordCoding.decode(Record.self, payload: payload, schemaVersion: Record.schemaVersion, decoder: SystemJSON.decoder())
    }

    /// The store's own order of two records.
    private static func comesBefore<Record: StoredRecord>(_ a: Record, _ b: Record) -> Bool {
        func order(_ record: Record) -> RecordOrder {
            RecordOrder(
                RecordVersion(
                    kind: Record.kind, uuid: record.id, updatedAt: record.updatedAt, schemaVersion: Record.schemaVersion, payload: Data(),
                    deleted: false))
        }
        return order(a).comesBefore(order(b))
    }
}

/// The three kinds of a person's own foods as the store has them, each newest first, with what they come to beside them: every food that's
/// found is looked up in that.
struct OwnRecords: Equatable {
    var foods: [CustomFoodRecord] { didSet { own.foods = OwnFoods(foods: foods).foods } }
    var corrections: [FoodCorrection] { didSet { own.corrections = OwnFoods(corrections: corrections).corrections } }
    var favorites: [FavoriteRecord] { didSet { own.favorites = OwnFoods(favorites: favorites).favorites } }
    private(set) var own: OwnFoods

    init(foods: [CustomFoodRecord], corrections: [FoodCorrection], favorites: [FavoriteRecord]) {
        (self.foods, self.corrections, self.favorites) = (foods, corrections, favorites)
        own = OwnFoods(foods: foods, corrections: corrections, favorites: favorites)
    }

    /// When the record a food's numbers are from was written. Nil for one that goes by the catalog's.
    func stamp(of food: String) -> Date? {
        corrections.first { $0.food.id == food }?.updatedAt ?? foods.first { $0.food.id == food }?.updatedAt
    }
}
