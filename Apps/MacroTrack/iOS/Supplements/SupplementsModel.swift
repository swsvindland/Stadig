import FoodDatabase
import Foundation
import HealthBridge
import NutritionEngine
import SystemCore
import SystemStore

extension AppModel {
    // MARK: The stack

    /// Supplements being taken, by name.
    var activeSupplements: [Supplement] { supplements.filter { !$0.paused } }

    /// Supplements kept with their history but not being taken.
    var pausedSupplements: [Supplement] { supplements.filter(\.paused) }

    /// How big the stack is, for the Settings row: "None", "3", or "3, all paused". The stack is
    /// everything kept, paused included, as `tracksSupplements` counts it, so a paused stack is
    /// never "None".
    var stackCount: String {
        guard !supplements.isEmpty else { return "None" }
        return activeSupplements.isEmpty ? "\(supplements.count), all paused" : "\(supplements.count)"
    }

    /// The same for the Plan card's header, which lists only what's being taken, so it says how many are
    /// paused too: "3 in your stack, 1 paused". Nil when there's no stack.
    var stackSummary: String? {
        guard !supplements.isEmpty else { return nil }
        let paused = pausedSupplements.count
        let count = "\(supplements.count) in your stack"
        if paused == 0 { return count }
        return count + (paused == supplements.count ? ", all paused" : ", \(paused) paused")
    }

    /// The times of day the stack's doses are at, morning first: the ones a reminder can be for.
    var doseTimesInUse: [DoseTime] {
        DoseTime.allCases.filter { time in activeSupplements.contains { $0.doses.contains { $0.time == time } } }
    }

    /// The reminders in a line, for the row that opens them: "7:30 AM, 6:30 PM and 10:00 PM", or "Off".
    var remindersLabel: String {
        guard settings.supplementReminders == true else { return "Off" }
        let times = doseTimesInUse.map { Format.time(today.at(minutes: settings.minutes($0))) }
        guard let last = times.last else { return "On" }
        return times.count == 1 ? last : times.dropLast().joined(separator: ", ") + " and " + last
    }

    /// Whether supplements are on: the person's choice, or until they've made one, whether there's a
    /// stack, paused ones included (a pause is a break, not stopping). A device that hasn't synced
    /// its stack yet reads as off, never as a choice.
    var tracksSupplements: Bool { settings.supplements(hasStack: !supplements.isEmpty) }

    /// Off takes the tab and the reminders away; the stack and its doses are kept.
    func setTracksSupplements(_ on: Bool) {
        updateSettings { $0.tracksSupplements = on }
        if !on { leaveSupplementsTab() }
    }

    func save(supplement: Supplement) {
        var supplement = supplement
        supplement.updatedAt = Date()
        let isNew = !supplements.contains { $0.id == supplement.id }
        store.save(supplement)
        // Adding one is a sign they want them, even after turning them off. Only here, not for a
        // record that syncs in, so a new device keeps following the stack.
        if isNew && settings.tracksSupplements != true {
            updateSettings { $0.tracksSupplements = true }
        } else {
            reload()
        }
    }

    /// Takes a supplement out of the stack. Doses already taken keep counting on their days.
    func delete(supplement id: UUID) {
        store.delete(Supplement.self, id: id)
        reload()
    }

    /// Off, there's no Supplements tab to be on: Today. `reload` does this too, for a stack that
    /// empties by a delete or a sync.
    func leaveSupplementsTab() {
        if tab == .supplements { tab = .today }
    }

    func setPaused(_ paused: Bool, supplement: Supplement) {
        var supplement = supplement
        supplement.paused = paused
        save(supplement: supplement)
    }

    /// A supplement already in the stack, by any of its barcode's forms.
    func ownSupplement(barcode: String, symbology: Barcode.Symbology? = nil) -> Supplement? {
        let keys = Set(Barcode.keys(for: barcode, symbology: symbology))
        return supplements.first { $0.facts.barcode.map(keys.contains) ?? false }
    }

    /// A label from the NIH catalog. Packaged foods sold as supplements (protein powders, meal
    /// replacements) are foods when the food catalog knows them too.
    func supplementFacts(barcode: String, symbology: Barcode.Symbology? = nil) -> SupplementFacts? {
        supplementCatalog?.supplement(barcode: barcode, symbology: symbology)
    }

    /// Whether a scanned code is better logged as a supplement than as a food.
    func isSupplement(_ facts: SupplementFacts, food: Food?) -> Bool {
        guard food != nil else { return true }
        return (facts.nutrients?.kcal ?? 0) < 50
    }

    // MARK: Doses

    /// A tap on a reminder: the Supplements tab (Today while they're off), in place of any sheet that's up. It
    /// comes from outside the app, so it's for today like any other, whichever day it was for: Today
    /// only shows today, and a day left behind it would take the next one-tap log.
    func showDoses() {
        dismissSheets()
        selectedDay = today
        tab = tracksSupplements ? .supplements : .today
    }

    /// The doses due on a day, with whether each was taken.
    func doses(on day: Day) -> [DueDose] {
        let training = profile.map { SupplementPlan.isTrainingDay(day, profile: $0, lift: lift) } ?? false
        return SupplementPlan.due(on: day, stack: supplements, logs: supplementLogs, training: training)
    }

    /// When a dose marked now was taken: now today; on a day being caught up, its time of day there.
    func doseDate(_ time: DoseTime, on day: Day) -> Date {
        guard day != today else { return Date() }
        return day.at(minutes: settings.minutes(time))
    }

    /// Marks doses taken, replacing a skip. Shows Undo when there's more than one.
    func take(_ doses: [DueDose], on day: Day, message: String? = nil) {
        let open = doses.filter { !$0.taken }
        guard !open.isEmpty, day <= today else { return }
        for dose in open {
            if let log = dose.log { store.delete(SupplementLog.self, id: log.id) }
        }
        let logs = open.map {
            SupplementLog(
                supplement: $0.supplement, doseID: $0.dose.id, date: doseDate($0.dose.time, on: day), day: day,
                count: $0.dose.count)
        }
        store.save(logs)
        reload()
        if open.count > 1 || message != nil {
            toast = Toast(message: message ?? "Took \(open.count) supplements", undoDoses: logs.map(\.id))
        }
        saveToHealth(logs)
    }

    /// Unmarks a dose: back to not known either way.
    func untake(_ dose: DueDose) {
        guard let log = dose.log else { return }
        delete(doses: [log.id])
    }

    /// Marks a dose deliberately skipped, so it stops asking.
    func skip(_ dose: DueDose, on day: Day) {
        if let log = dose.log { store.delete(SupplementLog.self, id: log.id) }
        store.save(
            SupplementLog(
                supplement: dose.supplement, doseID: dose.dose.id, date: doseDate(dose.dose.time, on: day), day: day,
                count: dose.dose.count, taken: false))
        reload()
        Task { await HealthBridge.shared.deleteFoods(ids: dose.log.map { [$0.id] } ?? []) }
    }

    /// A dose outside the plan: one more, now.
    func takeExtra(_ supplement: Supplement, count: Double? = nil) {
        guard selectedDay <= today else { return }
        let date = selectedDay == today ? Date() : doseDate(.morning, on: selectedDay)
        let log = SupplementLog(
            supplement: supplement, doseID: nil, date: date, day: selectedDay,
            count: count ?? supplement.doses.first?.count ?? supplement.facts.servingCount)
        store.save(log)
        reload()
        toast = Toast(message: "Took \(supplement.name) · \(log.amountLabel)", undoDoses: [log.id])
        saveToHealth([log])
    }

    func delete(doses ids: [UUID]) {
        for id in ids { store.delete(SupplementLog.self, id: id) }
        reload()
        Task { await HealthBridge.shared.deleteFoods(ids: ids) }
    }

    /// The open doses at a time of day, for a reminder's "Taken" and the Shortcut.
    func takeAll(at time: DoseTime, on day: Day) -> Int {
        let open = doses(on: day).filter { $0.dose.time == time && $0.open }
        take(open, on: day, message: open.count > 1 ? "Took \(open.count) \(time.label.lowercased()) supplements" : nil)
        return open.count
    }

    private func saveToHealth(_ logs: [SupplementLog]) {
        guard settings.saveToHealth else { return }
        let foods = logs.filter(\.taken).map(Self.healthFood)
        Task { await HealthBridge.shared.saveFoods(foods) }
    }

    /// The time of day it is now.
    var currentDoseTime: DoseTime {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: Date())
        let minutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        return DoseTime.nearest(minutes: minutes, times: settings.doseTimes ?? [:])
    }
}
