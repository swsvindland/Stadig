import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore

// Today for Kotlin: NutritionEngine's facts (`TodayPlace`, `TodayHeroFacts`, `WeekCardFacts`), which iOS's Today is drawn from too, as
// the contract's values.

extension MacroApp {
    /// Today for the moment and zone given, as `BridgeJSON` of a `MacroTodayScreen`: the day and where it is in the plan, what's
    /// left of its calories and macros, and its week. Before setup there's the day and nothing else. Asking reads the store as
    /// `statusJSON` does, so it may save what the analysis has due.
    public func todayJSON(nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        try refresh(moment)
        // A refresh throws or leaves something read.
        guard let read else { throw .storage("Nothing was read") }
        return BridgeJSON.string(MacroTodayScreen(records: read, analysis: read.analysis, moment: moment))
    }
}

extension MacroTodayScreen {
    /// Today at the moment, from two things handed over apart: the `records` in memory say what's eaten and what's still planned,
    /// and an `analysis` of them the targets, the place in the plan and the note. The analysis must be for the moment's own day and
    /// zone: yesterday's would put yesterday's place beside today's date, and give yesterday's targets as today's. Only the food may
    /// be newer than it, so what a tap has just logged can show before the analysis that follows. Nothing is read or analysed here,
    /// and the analysis `records` holds of its own isn't looked at.
    init(records: MacroApp.ReadState, analysis: MacroAnalysis?, moment: MacroApp.Moment) {
        let today = moment.today
        let intake = DayIntake(
            records.foodLog.all.filter { $0.day == today }, doses: records.supplementLogs.filter { $0.day == today }, now: moment.now)
        self.init(
            day: today.iso, place: MacroTodayPlace(TodayPlace(analysis, today: today)),
            hero: MacroTodayHero(TodayHeroFacts(targets: analysis?.targets, intake: intake, showAllMacros: records.settings.showAllMacros)),
            week: MacroTodayWeek(WeekCardFacts(Self.week(records: records, analysis: analysis, moment: moment))))
    }

    /// The week `moment` is in, as iOS's `weekLog` gathers it for the week desk. The meal plan's dishes aren't in it: Android has no
    /// meal plan yet. Nor are the saved meals, which only name a day's meals, and this card has none.
    private static func week(records: MacroApp.ReadState, analysis: MacroAnalysis?, moment: MacroApp.Moment) -> WeekBoard {
        let days = WeekDesk.days(of: moment.today)
        var targets: [Day: DailyTargets] = [:]
        if let analysis, let state = records.macroState(moment) {
            for day in days { targets[day] = MacroAnalyst.standing(on: day, state, analysis) }
        }
        let log = WeekLog(
            entries: records.foodLog.all.filter { days.contains($0.day) }, doses: records.supplementLogs.filter { days.contains($0.day) },
            targets: targets, maintenance: analysis?.maintenance.kcal)
        return WeekDesk.board(log, week: moment.today, now: moment.now, calendar: moment.calendar)
    }
}

extension MacroTodayPlace {
    init(_ place: TodayPlace) {
        switch place {
        case .none: self.init(kind: "none")
        case .ownTargets: self.init(kind: "ownTargets")
        case .assessment(let day, let total): self.init(kind: "assessment", number: day, of: total)
        case .assessing: self.init(kind: "assessing")
        case .phase(let label, let week, let weeks): self.init(kind: "phase", label: label, number: week, of: weeks)
        case .miniCutMaintenance: self.init(kind: "miniCutMaintenance")
        case .dietBreak: self.init(kind: "dietBreak")
        case .deloadWeek: self.init(kind: "deloadWeek")
        case .crunch: self.init(kind: "crunch")
        case .ill: self.init(kind: "ill")
        case .vacation: self.init(kind: "vacation")
        }
    }
}

extension MacroTodayHero {
    init(_ facts: TodayHeroFacts) {
        self.init(
            calories: facts.calories, reading: facts.reading.rawValue, eaten: facts.eaten, planned: facts.planned, target: facts.target,
            fraction: facts.fraction, note: facts.note, macros: facts.macros.map(MacroTodayGrams.init))
    }
}

extension MacroTodayGrams {
    init(_ macro: TodayHeroFacts.MacroGrams) {
        self.init(
            kind: macro.kind.rawValue, grams: macro.grams, reading: macro.reading.rawValue, leftToSay: macro.leftToSay, target: macro.target,
            fraction: macro.fraction)
    }
}

extension MacroTodayWeek {
    init(_ facts: WeekCardFacts) {
        self.init(line: MacroWeekLine(facts.line), days: facts.days.map(MacroWeekDay.init), average: facts.average.map(MacroWeekAverage.init))
    }
}

extension MacroWeekLine {
    init(_ line: WeekCardFacts.Line) {
        switch line {
        case .none: self.init(kind: "none")
        case .one(let kcal): self.init(kind: "one", kcal: kcal)
        case .eachDay: self.init(kind: "eachDay")
        }
    }
}

extension MacroWeekDay {
    init(_ day: WeekCardFacts.DayRuler) {
        self.init(
            day: day.day.iso, timing: day.timing.rawValue, eaten: day.eaten, planned: day.planned, logged: day.logged, target: day.target,
            eatenShare: day.eatenShare, totalShare: day.totalShare, targetShare: day.targetShare)
    }
}

extension MacroWeekAverage {
    init(_ average: WeekCardFacts.Average) {
        self.init(
            kcal: average.kcal, logged: average.logged, planned: average.planned, protein: average.protein,
            proteinTarget: average.proteinTarget)
    }
}
