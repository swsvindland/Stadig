import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore

// What shows outside the window, and which reminders there are. When a reminder comes and until when it's worth giving, what a running fast
// comes to and what a widget says at a moment are NutritionEngine's (`DoseReminders`, `FastOutlook`, `LeftTodayReading`, `FastReading`). None of
// it is kept here or logged: a dose, its time and a fast's hours are health data.

extension MacroApp {
    /// What shows outside the window from the moment on, as `BridgeJSON` of a `MacroOutside`: from the records as they are, so a tap is in it
    /// without waiting for `settleJSON`, and the last analysis, which has the targets. There's no moment to ask it again at, as all of it is
    /// said ahead, and a new day moves the status: it's asked once a write has.
    public func outsideJSON(nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let (records, analysed) = try analysed(at: moment)
        return BridgeJSON.string(MacroOutside(records, analysed.analysis, status: status(moment), moment))
    }

    /// Which reminders there are, as `BridgeJSON` of a `MacroReminderSettings`. Nothing is analysed for it.
    public func remindersJSON(nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        return BridgeJSON.string(MacroReminderSettings(try records(at: moment), revision: revision))
    }

    /// Changes one of them (a `MacroReminderChange`), and answers with how they are then, as `remindersJSON` has it: also the same tap sent
    /// again, which isn't done again. What's so already writes nothing. A value that no page offers is `.invalidRequest`, and a change the store
    /// won't take throws, so that no switch looks as if it had been turned.
    public func changeReminderJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroReminderChange = try Self.decode(requestJSON)
        let change = try Self.change(request)
        let receipt = try once(request.action, moment) { _ throws(MacroCoreError) in
            let before = revision
            guard try putSettings(moment, change) else { return notSaved([], moment) }
            return revision == before ? nothing(moment) : tracked(.saved, moment)
        }
        guard receipt.kind != MacroReceiptKind.notSaved.rawValue else { throw .storage("The reminders weren't saved") }
        return BridgeJSON.string(MacroReminderSettings(try records(at: moment), revision: revision))
    }

    /// What `request` does to the settings. One that says anything beside what goes with its kind is refused with the rest, without what was
    /// asked for: when somebody takes something is their own business.
    private static func change(_ request: MacroReminderChange) throws(MacroCoreError) -> (inout MacroSettings) -> Void {
        switch (MacroReminderChangeKind(rawValue: request.kind), request.on, request.time.map(DoseTime.init(rawValue:)), request.minutes) {
        case (.reminders, let on?, nil, nil): return { $0.supplementReminders = on }
        case (.fastAlerts, let on?, nil, nil): return { $0.fastAlerts = on }
        case (.doseTime, nil, let time??, let minutes?) where (0..<1_440).contains(minutes): return { $0 = $0.with(time, at: minutes) }
        default: throw .invalidRequest("There's no such reminder, or not one to set to that")
        }
    }
}

extension MacroReminderSettings {
    init(_ records: MacroRecords, revision: Int) {
        let settings = records.settings
        self.init(
            revision: revision, on: settings.remindsOfDoses,
            times: SupplementStack(records.supplements).timesInUse.map {
                MacroReminderTime(time: $0.rawValue, label: $0.label, symbol: $0.symbol, minutes: settings.minutes($0))
            }, fastAlerts: settings.remindsOfFasts, tracksMealTiming: settings.mealTiming)
    }
}

// MARK: - Outside

extension MacroOutside {
    init(_ records: MacroRecords, _ analysis: MacroAnalysis?, status: MacroAppStatus, _ moment: MacroApp.Moment) {
        guard status.onboarded, let profile = records.profile, let analysis else {
            // Nobody to remind of anything, and the widgets read as iOS's do before the app has written what they show.
            self.init(
                revision: status.revision, reminders: .empty,
                widgets: MacroWidgetReadings(.empty, nil, moment))
            return
        }
        // One can run with meal timing off when both came with a backup. Nothing shows it then.
        let outlook = records.settings.mealTiming ? records.fastOutlook(at: moment.now) : nil
        self.init(
            revision: status.revision, reminders: MacroReminders(records, profile, outlook, moment), fast: outlook.map(MacroFastNotice.init),
            widgets: MacroWidgetReadings(MacroSnapshot(records, analysis, outlook, moment), outlook, moment))
    }
}

extension MacroRecords {
    /// The fast that runs, to its end. By the fast as it's stored: what moves its start is worked out again at each food still to come.
    fileprivate func fastOutlook(at now: Date) -> FastOutlook? {
        guard let running = runningFast(at: now), let stored = fasts.first(where: { $0.id == running.id }) else { return nil }
        return FastOutlook(stored, log: foodLog, now: now)
    }
}

extension MacroReminders {
    /// For somebody who isn't reminded of anything.
    static let empty = MacroReminders(doses: [], fast: [], open: [], saysDoses: false, saysFast: false)

    fileprivate init(_ records: MacroRecords, _ profile: SharedProfile, _ outlook: FastOutlook?, _ moment: MacroApp.Moment) {
        let (settings, tracks) = (records.settings, records.tracksSupplements)
        let doses = { (day: Day) in records.doses(on: day, profile, moment.calendar) }
        let wanted = DoseReminders.wanted(
            tracks: tracks, settings: settings, today: moment.today, now: moment.now, timeZone: moment.zone, doses: doses)
        // One that was given at half past eleven is still there past midnight. With the reminders turned off since, too, as on iOS.
        let open = [moment.today.adding(days: -1), moment.today].flatMap {
            DoseReminders.open(on: $0, settings: settings, timeZone: moment.zone, doses: doses($0))
        }
        let saysFast = settings.mealTiming && settings.remindsOfFasts
        self.init(
            doses: wanted.map { MacroDoseReminder($0, settings) },
            fast: saysFast ? (outlook?.reminders ?? []).map(MacroFastReminder.init) : [],
            open: tracks ? open.map { MacroDoseReminder($0, settings) } : [], saysDoses: tracks && settings.remindsOfDoses, saysFast: saysFast)
    }
}

extension MacroDoseReminder {
    fileprivate init(_ reminder: DoseReminder, _ settings: MacroSettings) {
        self.init(
            id: reminder.id, day: reminder.day.iso, minutes: settings.minutes(reminder.time),
            untilMinutes: DoseReminders.worthGivingUntil(reminder.time, settings: settings), title: reminder.title,
            doses: reminder.doses.map { due in
                MacroReminderDose(
                    supplement: due.supplement.id.uuidString, dose: due.dose.id.uuidString, name: due.supplement.name,
                    serving: MacroServing(due.dose.count, of: due.supplement.facts.unit))
            }, time: reminder.time.rawValue)
    }
}

extension MacroFastReminder {
    fileprivate init(_ ahead: FastOutlook.Reminder) {
        let milestone = ahead.reminder.milestone
        self.init(
            id: ahead.reminder.id, fast: ahead.fast.uuidString, hour: ahead.hour, atMillis: milestone.at.wholeMilliseconds,
            untilMillis: ahead.until.wholeMilliseconds, title: milestone.title, text: milestone.body)
    }
}

extension MacroFastNotice {
    fileprivate init(_ outlook: FastOutlook) {
        self.init(
            id: outlook.id.uuidString, overMillis: outlook.over.wholeMilliseconds,
            faces: outlook.faces.map { from, face in
                MacroFastFace(
                    fromMillis: from.wholeMilliseconds, startMillis: face.start.wholeMilliseconds, goalMillis: face.goalEnd.wholeMilliseconds,
                    phase: face.phase.title, next: face.next?.title, nextMillis: face.nextAt?.wholeMilliseconds)
            })
    }
}

// MARK: - The widgets

extension MacroSnapshot {
    /// The one iOS writes, from the records as they are: the analysis's own day, fast and last meal are those of before a tap until it has
    /// settled. And with all the food there is for later, since a meal days ahead ends a long fast too.
    fileprivate init(_ records: MacroRecords, _ analysis: MacroAnalysis, _ outlook: FastOutlook?, _ moment: MacroApp.Moment) {
        let today = moment.today
        var fresh = analysis
        fresh.intakeByDay = [
            today: DayIntake(records.entries(on: today), doses: records.supplementLogs.filter { $0.day == today }, now: moment.now).eaten
        ]
        fresh.fast = outlook?.parts.first.map { Fasting.status($0.fast, now: moment.now) }
        fresh.lastMeal = records.lastMeal(moment)
        self.init(
            fresh, today: today, weighIns: records.weighIns, log: records.foodLog, tracksMealTiming: records.settings.mealTiming,
            calendar: moment.calendar, updated: moment.now)
        if let last = records.foodLog.upcoming.map(\.day).max() { later = records.foodLog.later(through: last, since: fastStart) }
    }
}

extension MacroWidgetReadings {
    fileprivate init(_ snapshot: MacroSnapshot, _ outlook: FastOutlook?, _ moment: MacroApp.Moment) {
        let (tomorrow, calendar) = (moment.today.adding(days: 1), moment.calendar)
        // On a day that nothing is known of, food that's planned for it included: the widget has one reading for all of them.
        var unknown = snapshot
        unknown.later = nil
        self.init(
            today: MacroLeftDay(moment.today, snapshot, moment), tomorrow: MacroLeftDay(tomorrow, snapshot, moment),
            after: MacroLeftReading(LeftTodayReading(unknown, at: tomorrow.adding(days: 1).date(calendar: calendar), calendar: calendar), from: nil),
            fast: FastReading.ahead(from: moment.now, snapshot: snapshot, outlook: outlook).map(MacroFastReading.init),
            tracksMealTiming: snapshot.tracksMealTiming ?? false)
    }
}

extension MacroLeftDay {
    fileprivate init(_ day: Day, _ snapshot: MacroSnapshot, _ moment: MacroApp.Moment) {
        let readings = LeftTodayReading.through(day, now: moment.now, snapshot: snapshot, calendar: moment.calendar)
        self.init(
            day: day.iso, readings: readings.enumerated().map { MacroLeftReading($1.reading, from: $0 == 0 ? nil : $1.from.wholeMilliseconds) })
    }
}

extension MacroLeftReading {
    fileprivate init(_ reading: LeftTodayReading, from: Int64?) {
        self.init(
            fromMillis: from, kind: reading.kind.rawValue, kcal: reading.kcal, target: reading.target, eaten: reading.eaten,
            fraction: reading.fraction.map(onRuler), counted: reading.counted.rawValue,
            macros: reading.macros.map {
                MacroLeftMacro(key: $0.key.rawValue, kind: $0.kind.rawValue, grams: $0.grams, fraction: $0.fraction.map(onRuler))
            }, badge: reading.badge, weighed: reading.weighedToday)
    }
}

extension MacroFastReading {
    fileprivate init(_ ahead: (from: Date, until: Date?, reading: FastReading)) {
        let reading = ahead.reading
        self.init(
            fromMillis: ahead.from.wholeMilliseconds, untilMillis: ahead.until?.wholeMilliseconds, kind: reading.kind.rawValue,
            countsFromMillis: reading.from.wholeMilliseconds, towardMillis: reading.toward.wholeMilliseconds,
            goalHours: reading.goalHours.map { Int(whole: $0) }, phase: reading.phase?.title, symbol: reading.symbol)
    }
}
