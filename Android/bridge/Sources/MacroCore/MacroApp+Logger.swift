import BridgeSupport
import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore

// The logger's calls: what it lists, the times it offers, and logging from it. How words are read and what's listed for them is
// FoodLogging's (`LoggerWords`, `LoggerList`), the times and what's usual at them NutritionEngine's (`LogTime`, `UsualMeals`,
// `TimedSuggestions`), and finding food `FoodSearch`'s; here are the day and the time it's all for, and what's written.

extension MacroApp {
    // MARK: - Calls

    /// The logger (a `MacroLoggerRequest`), as `BridgeJSON` of a `MacroLoggerScreen`. Kotlin asks twice for each key, as it does of a
    /// composer.
    public func loggerJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroLoggerRequest = try Self.decode(requestJSON)
        let day = try Self.day(request.day, moment)
        let picked = request.pickedMillis.map { Date(wholeMilliseconds: $0) }
        let (records, analysed) = try analysed(at: moment)
        search.follow(records.foodLog.eaten, own: records.own, now: moment.now)

        let usual = suggestions(on: day, picked: picked, records, moment)
        let time = LogTime.date(picked: picked, day: day, today: moment.today, now: moment.now, calendar: moment.calendar)
        let words = Self.words(request.text)
        let found = words.map { search.list(for: $0.query, searching: request.search) } ?? []
        let foods = found ?? search.own(for: words?.query ?? "")

        let groups: [LoggerList.Group]
        if let words, words.text.isEmpty {
            groups = LoggerList.suggested(
                usual: usual.moment, meals: usual.meals.map(\.meal), again: usual.logAgain, at: usual.isTimed ? time : nil,
                favorites: search.personal.filter(\.favorite), own: records.own.foods, saved: records.savedMeals, calendar: moment.calendar)
        } else {
            groups = words.map { LoggerList.typed($0, results: foods, meals: usual.meals.map(\.meal), bestNearField: true) } ?? []
        }
        let offers = groups.flatMap(\.items).map { offer($0, words, records.own, usual) }
        let answer = loggerOffers.offer(offers, as: UUID().uuidString)
        var rows = zip(offers.indices, offers).map { MacroLoggerRow(id: "\(answer)/\($0)", $1, records) }[...]

        let times = UsualMeals.times(usual.times, on: day, today: moment.today, now: moment.now)
        let label = MacroLoggerTime(picked: picked, day: day, moment)
        let meal = Timeline.moment(joining: time, in: records.entries(on: Day(time, calendar: moment.calendar)))
        return BridgeJSON.string(
            MacroLoggerScreen(
                text: request.text, searching: found == nil, day: MacroRelativeDay(day, moment), time: label,
                clockShows: Self.clockShows(label, picked: picked, among: day == moment.today ? [] : times),
                recent: day == moment.today ? LogTime.recent : [], usualTimes: times.map(\.wholeMilliseconds),
                header: MacroTypingHeader(
                    TypingSummary(
                        targets: records.targets(on: day, analysed.analysis, moment), counted: records.intake(on: day, moment).counted,
                        adding: words?.adding(foods.first?.food, personal: search.personal))),
                groups: groups.map { group in
                    defer { rows = rows.dropFirst(group.items.count) }
                    return MacroLoggerGroup(group, rows: Array(rows.prefix(group.items.count)), moment)
                },
                noMatches: groups.isEmpty && found != nil && words?.text.isEmpty != true, packagedFoods: catalog.hasPackagedFoods,
                completions: words.map { $0.quickAdd == nil ? Self.completions(for: $0.text, among: foods) : [] } ?? [],
                quickAdd: words?.quickAdd.map(MacroQuickAddDraft.init), tray: meal.map { MacroMealTray($0, records) }))
    }

    /// Logs from the logger (a `MacroLoggerAdd`), and says what as `BridgeJSON` of a `MacroReceipt`. It's "nothing" for words that nothing
    /// is found for, and "tooLate" for a row that isn't known any more, or a saved meal that has been deleted since. Sent again after it
    /// failed, a tap logs what it worked out the first time (`FoodTap`).
    public func loggerAddJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroLoggerAdd = try Self.decode(requestJSON)
        guard (request.text == nil) != (request.row == nil) else { throw .invalidRequest("A tap in the logger is Return's or a row's") }
        let day = try Self.day(request.day, moment)
        let picked = request.pickedMillis.map { Date(wholeMilliseconds: $0) }
        let receipt = try once(request.action, moment) { records throws(MacroCoreError) in
            try log(request.action, asked: .logger(request), moment) { () throws(MacroCoreError) in
                let time = LogTime.date(picked: picked, day: day, today: moment.today, now: moment.now, calendar: moment.calendar)
                guard let row = request.row else {
                    search.follow(records.foodLog.eaten, own: records.own, now: moment.now)
                    guard let best = best(for: request.text ?? "", records.own) else { return FoodTap(asked: .logger(request), foods: []) }
                    return try tap(on: best, at: time, request, moment)
                }
                guard let offer = loggerOffer(row) else { return nil }
                if case .meal(let meal) = offer.item, !records.savedMeals.contains(where: { $0.id == meal.id }) { return nil }
                return try tap(on: offer, at: time, request, moment)
            }?.receipt ?? tooLate(moment)
        }
        return BridgeJSON.string(receipt)
    }

    /// The time picked (a `MacroPickedTime`), as `BridgeJSON` of a `MacroLoggerTime`.
    public func loggerTimeJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroPickedTime = try Self.decode(requestJSON)
        let day = try Self.day(request.day, moment)
        let picked: Date
        switch (request.hour, request.minute, request.ago) {
        case (let hour?, let minute?, nil):
            guard (0...23).contains(hour), (0...59).contains(minute) else { throw .invalidRequest("Not a time of day") }
            let time = day.at(hour: hour, minute: minute, calendar: moment.calendar)
            picked = day == moment.today ? LogTime.nearest(time, now: moment.now, calendar: moment.calendar) : time
        case (nil, nil, let minutes?):
            guard day == moment.today, LogTime.recent.contains(minutes) else {
                throw .invalidRequest("That long ago isn't offered for that day")
            }
            picked = moment.now.addingTimeInterval(-Double(minutes) * 60)
        default: throw .invalidRequest("A time picked is one on the clock or a while ago")
        }
        return BridgeJSON.string(MacroLoggerTime(picked: picked, day: day, moment))
    }

    // MARK: - What's listed

    /// What's typed, or nil for a page of it pasted in: no food's name is that long, and the store has one thread to look for it on.
    private static func words(_ text: String) -> LoggerWords? { text.count <= TypedText.most ? LoggerWords(text) : nil }

    /// What the logger offers at the time it logs at, made again once anything has been written or analysed, or the time is another. The
    /// call has been `analysed`, so another day or zone is another analysis.
    private func suggestions(on day: Day, picked: Date?, _ records: MacroRecords, _ moment: Moment) -> LoggerSuggestions {
        if let made = loggerSuggestions, made.isFor(day, picked, revision, analyses, moment) { return made }
        let made = LoggerSuggestions(
            on: day, picked: picked, revision: revision, analyses: analyses, records, suggested: suggested(records),
            now: day == moment.today && picked == nil ? ranking(records, moment) : nil, moment)
        loggerSuggestions = made
        return made
    }

    /// As many as iOS has in its row of them (`SearchCompletionChips`).
    private static func completions(for text: String, among foods: [FoodMatch]) -> [String] {
        Array(LoggerWords.completions(for: text, in: foods).prefix(FoodCompletions.shown))
    }

    private static func clockShows(_ time: MacroLoggerTime, picked: Date?, among usual: [Date]) -> Bool {
        if let picked, usual.contains(picked) { return false }
        switch MacroLoggerTimeKind(rawValue: time.kind) {
        case .now, .ago: return false
        case .at, .onDay, nil: return true
        }
    }

    // MARK: - What a tap logs

    /// A row as it's offered: what's typed gives a food that's found its amount, and any other is at its usual one. A saved meal's foods are
    /// at the person's numbers, as a tap logs them.
    private func offer(_ item: LoggerList.Item, _ words: LoggerWords?, _ own: OwnFoods, _ usual: LoggerSuggestions? = nil) -> LoggerOffer {
        switch item {
        case .food(let food, _): LoggerOffer(item: item, amount: (words ?? LoggerWords("")).portion(of: food, personal: search.personal))
        case .favorite(let starred): LoggerOffer(item: item, amount: PersonalFoods.portion(of: starred.food, in: search.personal))
        case .mine(let food): LoggerOffer(item: item, amount: PersonalFoods.portion(of: food, in: search.personal))
        case .quickAdd: LoggerOffer(item: item, part: words?.quickAdd?.part)
        case .again(let again): LoggerOffer(item: item, opens: again.template.foodID.flatMap { search.food($0, own: own) }?.id)
        case .meal(let meal): LoggerOffer(item: .meal(usual?.asLogged(meal) ?? own.asLogged(meal)))
        case .usual: LoggerOffer(item: item)
        }
    }

    private func loggerOffer(_ row: String) -> LoggerOffer? {
        let parts = row.split(separator: "/")
        guard parts.count == 2, let place = Int(parts[1]), let rows = loggerOffers[String(parts[0])], rows.indices.contains(place) else { return nil }
        return rows[place]
    }

    /// What Return logs: the calories typed, or the best food for the words.
    private func best(for text: String, _ own: OwnFoods) -> LoggerOffer? {
        guard let words = Self.words(text), !words.query.isEmpty else { return nil }
        if let quickAdd = words.quickAdd { return offer(.quickAdd(quickAdd.kcal), words, own) }
        return search.list(for: words.query, searching: true)?.first.map { offer(.food($0.food, best: true), words, own) }
    }

    private func tap(on offer: LoggerOffer, at time: Date, _ request: MacroLoggerAdd, _ moment: Moment) throws(MacroCoreError) -> FoodTap {
        FoodTap(
            asked: .logger(request), foods: try newEntries(offer.entries(at: time, calendar: moment.calendar), moment), said: offer.said)
    }
}

/// What the logger offers with nothing typed, and the saved meals in their order, for the time it logs at.
struct LoggerSuggestions {
    /// The day's usual times, with what was last eaten at each.
    var times: [UsualMeal]
    var logAgain: [LogAgainItem]
    var meals: [MealSuggestion]
    /// What was eaten around then on another day, while nothing's logged near it on this one.
    var moment: NutritionEngine.Moment?
    /// Whether that's another time than now, which "Log again" then says.
    var isTimed: Bool

    /// These meals as a tap logs them, by id, once the person has corrected a food. A row says that, and there can be hundreds of them to list
    /// at each key.
    private var asLogged: [UUID: SavedMeal] = [:]

    private var day: Day
    private var picked: Date?
    private var revision: Int
    private var analyses: Int
    /// What's oldest in it: the ranking, which can have been there before the logger was.
    private var made: Date

    /// `eaten` is the log as suggestions read it (`MacroApp.suggested`). `now` is what's worth logging again about now, where that's the
    /// time. It's the last analysis's, which can be from before the last write.
    init(
        on day: Day, picked: Date?, revision: Int, analyses: Int, _ records: MacroRecords, suggested eaten: [FoodEntry],
        now ranking: MacroApp.Ranking?, _ moment: MacroApp.Moment
    ) {
        (self.day, self.picked, self.revision, self.analyses) = (day, picked, revision, analyses)
        made = ranking?.at ?? moment.now
        let calendar = moment.calendar
        times = UsualMeals.on(day, entries: eaten, today: moment.today, calendar: calendar)
        isTimed = ranking == nil
        if let ranking {
            (logAgain, meals) = (ranking.logAgain, ranking.meals)
            self.moment = LogAgain.usual(
                at: moment.now, entries: eaten, logged: records.entries(on: day), today: moment.today, calendar: calendar)
        } else {
            let time = LogTime.date(picked: picked, day: day, today: moment.today, now: moment.now, calendar: calendar)
            let on = Day(time, calendar: calendar)
            let timed = TimedSuggestions(
                at: time, now: moment.now, today: moment.today, entries: eaten,
                asLogged: records.entries(on: on.adding(days: -1)...on.adding(days: 1)), meals: records.savedMeals, calendar: calendar)
            (logAgain, meals, self.moment) = (timed.logAgain, timed.meals, timed.usual)
        }
        guard !records.own.corrections.isEmpty else { return }
        for meal in records.own.asLogged(meals.map(\.meal)) { asLogged[meal.id] = meal }
    }

    /// One of `meals` at the person's numbers for its foods. Nil while they've corrected nothing.
    func asLogged(_ meal: SavedMeal) -> SavedMeal? { asLogged[meal.id] }

    func isFor(_ day: Day, _ picked: Date?, _ revision: Int, _ analyses: Int, _ moment: MacroApp.Moment) -> Bool {
        self.day == day && self.picked == picked && self.revision == revision && self.analyses == analyses
            && abs(moment.now.timeIntervalSince(made)) < MacroApp.Ranking.lasts
    }
}

/// A row of the logger as it was offered.
struct LoggerOffer {
    var item: LoggerList.Item
    /// A food's.
    var amount: (unit: PortionUnit, count: Double)?
    /// The words the calories of a quick add were typed with.
    var part: AddFoodPart?
    /// The catalog's food that something eaten before was of, while the catalog has it.
    var opens: String?

    /// What its + logs, eaten at `time`. `MacroApp.newEntries` makes it ready to save.
    func entries(at time: Date, calendar: Calendar) -> [FoodEntry] {
        switch item {
        case .quickAdd(let kcal): part.map { [ComposerReading.quickAdd($0, kcal: kcal, date: time)] } ?? []
        case .usual(let moment): LogAgain.copy(moment, to: time, calendar: calendar)
        case .meal(let meal): meal.entries(at: time, calendar: calendar)
        case .again(let again): [LogAgain.copy(again.template, to: time, calendar: calendar)]
        case .food(let food, _), .mine(let food): entries(of: food, at: time)
        case .favorite(let own): entries(of: own.food, at: time)
        }
    }

    private func entries(of food: Food, at time: Date) -> [FoodEntry] {
        amount.map { [FoodEntries.entry(for: food, count: $0.count, unit: $0.unit, source: .search, date: time)] } ?? []
    }

    var said: MacroApp.Logged {
        switch item {
        case .usual: .again
        case .meal(let meal): .meal(meal.name)
        case .quickAdd, .again, .food, .favorite, .mine: .foods
        }
    }
}

// MARK: - As Kotlin receives them

extension MacroLoggerTime {
    /// The time foods are logged at with `picked`, for the logger on `day`.
    init(picked: Date?, day: Day, _ moment: MacroApp.Moment) {
        let time = LogTime.date(picked: picked, day: day, today: moment.today, now: moment.now, calendar: moment.calendar)
        let kind: MacroLoggerTimeKind
        var minutes: Int?
        switch LogTime.label(picked: picked, day: day, today: moment.today, now: moment.now, calendar: moment.calendar) {
        case .now: kind = .now
        case .ago(let ago): (kind, minutes) = (.ago, ago)
        case .at: kind = .at
        case .onDay: kind = .onDay
        }
        self.init(
            kind: kind.rawValue, minutes: minutes, millis: time.wholeMilliseconds, day: MacroRelativeDay(of: time, moment),
            away: Day(time, calendar: moment.calendar) != day)
    }
}

extension MacroLoggerGroup {
    init(_ group: LoggerList.Group, rows: [MacroLoggerRow], _ moment: MacroApp.Moment) {
        var day: MacroRelativeDay?
        let kind: MacroLoggerGroupKind? =
            switch group.title {
            case .sameAs: .sameAs
            case .myMeals: .myMeals
            case .logAgain: .logAgain
            case .logAgainFor: .logAgainFor
            case .favorites: .favorites
            case .myFoods: .myFoods
            case .foods: .foods
            case nil: nil
            }
        if case .sameAs(let eaten) = group.title { day = MacroRelativeDay(eaten, moment) }
        self.init(kind: kind?.rawValue, day: day, rows: rows)
    }
}

extension MacroLoggerRow {
    init(id: String, _ offer: LoggerOffer, _ records: MacroRecords) {
        switch offer.item {
        case .quickAdd(let kcal):
            self.init(
                id: id, key: "quickAdd", .quickAdd, name: "Quick add", fullName: offer.part.map(ComposerReading.quickAddName) ?? "Quick add",
                kcal: kcal, best: true)
        case .usual(let moment):
            let name = SavedMeals.name(of: moment, in: records.savedMeals)
            self.init(
                id: id, key: "usual.\(moment.id)", .usual, name: name, fullName: name, kcal: moment.nutrients.kcal, foods: moment.entries.count,
                timeMillis: moment.start.wholeMilliseconds)
        case .meal(let meal):
            self.init(
                id: id, key: "meal.\(meal.id)", .meal, name: meal.name, fullName: meal.name, kcal: meal.nutrients.kcal,
                protein: meal.nutrients.protein, foods: meal.foods.count, meal: meal.id.uuidString)
        case .again(let item):
            let food = item.template
            self.init(
                id: id, key: "again.\(item.id)", .again, name: FoodLabel.short(food.name), fullName: food.name, brand: food.brand,
                amount: food.amountLabel, kcal: food.nutrients.kcal, protein: food.nutrients.protein, marker: FoodMarker.of(food.name),
                food: offer.opens)
        case .food(let food, let best): self.init(id: id, .food, food, offer.amount, best: best, records.own)
        case .favorite(let starred): self.init(id: id, .favorite, starred.food, offer.amount, records.own)
        case .mine(let food): self.init(id: id, .mine, food, offer.amount, records.own)
        }
    }

    private init(
        id: String, _ kind: MacroLoggerRowKind, _ food: Food, _ amount: (unit: PortionUnit, count: Double)?, best: Bool = false, _ own: OwnFoods
    ) {
        let name = FoodLabel.spoken(food.name)
        let nutrients = amount.map { FoodUnits.nutrients(food, count: $0.count, unit: $0.unit) } ?? .zero
        self.init(
            id: id, key: "\(kind.rawValue).\(food.id)", kind, name: name.short, rest: name.rest, fullName: food.name, brand: food.brandToShow,
            amount: amount.map { FoodUnits.label(count: $0.count, unit: $0.unit) }, kcal: nutrients.kcal, protein: nutrients.protein,
            marker: FoodMarker.of(food.name), food: food.id, best: best, starred: own.favorites.contains(food.id))
    }

    private init(
        id: String, key: String, _ kind: MacroLoggerRowKind, name: String, rest: String? = nil, fullName: String, brand: String? = nil,
        amount: String? = nil, kcal: Double, protein: Double? = nil, foods: Int? = nil, timeMillis: Int64? = nil, marker: String? = nil,
        food: String? = nil, meal: String? = nil, best: Bool = false, starred: Bool = false
    ) {
        self.init(
            id: id, key: key, kind: kind.rawValue, name: name, rest: rest, fullName: fullName, brand: brand, amount: amount,
            kcal: Int(whole: kcal), protein: protein.map { Int(whole: $0) }, foods: foods, timeMillis: timeMillis, marker: marker, food: food,
            meal: meal, best: best, starred: starred)
    }
}

extension MacroQuickAddDraft {
    init(_ typed: (part: AddFoodPart, kcal: Double)) {
        self.init(
            name: typed.part.words.joined(separator: " ").capitalized,
            // Ungrouped, as it would be typed: the field reads it back.
            kcal: typed.kcal.formatted(.number.grouping(.never).precision(.fractionLength(0...1)).locale(MacroApp.plain)))
    }
}

extension MacroMealTray {
    init(_ meal: NutritionEngine.Moment, _ records: MacroRecords) {
        self.init(
            name: SavedMeals.meal(for: meal.entries, in: records.savedMeals)?.name, startMillis: meal.start.wholeMilliseconds,
            names: meal.entries.map { SavedMeals.shortName($0.name) }, fullNames: meal.entries.map(\.name), kcal: Int(whole: meal.nutrients.kcal))
    }
}
