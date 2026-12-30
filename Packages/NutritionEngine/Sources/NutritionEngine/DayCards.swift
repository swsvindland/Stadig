import Foundation
import SystemCore

/// One piece of a day on the Log tab: a meal, something held at a time, the hour it is, or the open
/// hours between them.
public enum DayItem: Hashable, Sendable, Identifiable {
    case meal(Moment)
    /// An hour with something to place in it: a usual time to catch up, or a planned meal.
    case held(HourGroup)
    /// The hour it is, on today.
    case now(HourGroup)
    /// Open hours in a row, each a tap from logging at it.
    case hours([HourGroup])

    public var id: String {
        switch self {
        case .meal(let moment): "meal-\(moment.id)"
        case .held(let group): "held-\(group.start.timeIntervalSince1970)"
        case .now(let group): "now-\(group.start.timeIntervalSince1970)"
        case .hours(let groups): "hours-\((groups.first?.start ?? .distantPast).timeIntervalSince1970)"
        }
    }
}

/// A day read as meals, the way the Log tab's cards show it. A meal is a ``Moment``, so it can run
/// across an hour; every hour with nothing in it stays a place to log at.
public enum DayCards {
    /// The day's meals in time order, with the open hours between them. `held` are times something
    /// is waiting at, and `now` is given on today only.
    public static func items(_ groups: [HourGroup], held: [Date] = [], now: Date? = nil) -> [DayItem] {
        let meals = Timeline.moments(groups.flatMap(\.entries))
        var items: [DayItem] = []
        var open: [HourGroup] = []
        for group in groups {
            let starting = meals.filter { meal in meal.entries.first.map(group.entries.contains) ?? false }
            let isHeld = held.contains { group.start <= $0 && $0 < group.end }
            let isNow = now.map { group.start <= $0 && $0 < group.end } ?? false
            // A meal that ran on from the hour before takes this one too: the hour isn't open.
            guard !group.entries.isEmpty || isHeld || isNow else {
                open.append(group)
                continue
            }
            if !open.isEmpty { items.append(.hours(open)) }
            open = []
            if isHeld { items.append(.held(group)) }
            // Food logged for later in this same hour goes after now.
            let later = starting.filter { meal in isNow && now.map { meal.start > $0 } ?? false }
            items += starting.filter { !later.contains($0) }.map(DayItem.meal)
            if isNow { items.append(.now(group)) }
            items += later.map(DayItem.meal)
        }
        if !open.isEmpty { items.append(.hours(open)) }
        return items
    }

    /// Where a day opens: at the hour it is, else its first meal, else what's waiting, else the top.
    public static func opening(_ items: [DayItem]) -> DayItem? {
        items.first { if case .now = $0 { true } else { false } }
            ?? items.first { if case .meal = $0 { true } else { false } }
            ?? items.first { if case .held = $0 { true } else { false } }
            ?? items.first
    }

    /// When a meal's + logs: now, if that's still the same meal, otherwise a minute after its last
    /// food, and always on its day.
    public static func addTime(to meal: Moment, now: Date, calendar: Calendar = .current) -> Date {
        let last = meal.end
        if now >= last, now.timeIntervalSince(last) < Timeline.gap, Day(now, calendar: calendar) == Day(last, calendar: calendar) { return now }
        let dayEnd = Day(last, calendar: calendar).adding(days: 1).date(calendar: calendar)
        return min(last.addingTimeInterval(60), dayEnd.addingTimeInterval(-1))
    }
}

/// Which hours the Log tab offers as slots. The rest stay a tap away, and food in them always shows.
public enum LogHours {
    public static let standard = 7...20

    /// The hours to show: the person's own first and last where set, else ``standard``, ending the
    /// hour before bed where that's known (minutes after midnight; a bedtime past midnight, 30 for
    /// half past twelve, runs to the end of the day). Set the wrong way round, they're read the right way round.
    public static func window(first: Int? = nil, last: Int? = nil, bed: Int? = nil) -> ClosedRange<Int> {
        let start = first ?? standard.lowerBound
        // The hour before bed, since a slot means eating in it: bed at 10 PM ends on 9 PM.
        let end = last ?? bed.map { DoseTime.isPastMidnight(bedtime: $0) ? 23 : min(23, ($0 - 1) / 60) } ?? standard.upperBound
        return min(start, end)...max(start, end)
    }

    /// Where breakfast, lunch and dinner usually are: the hours an empty day offers first.
    public static let mealHours = [8, 12, 18]

    /// The few hours of a run of open ones that the Log tab offers in a single row, the rest a tap
    /// away: on today (`now`), the soonest hours after it, or, before it, the latest (what's most
    /// likely still to log); on another day, breakfast, lunch and dinner where the run has them,
    /// then its first hours. Only hours in the window: a run outside it offers none, and stays
    /// behind Earlier or Later. In time order.
    public static func offered(_ hours: [HourGroup], window: ClosedRange<Int>, now: Date? = nil, count: Int = 3) -> [HourGroup] {
        let candidates = hours.filter { window.contains($0.hour) }
        guard candidates.count > count else { return candidates }
        if let now {
            let ahead = candidates.filter { $0.end > now }
            return ahead.isEmpty ? Array(candidates.suffix(count)) : Array(ahead.prefix(count))
        }
        var picked = candidates.filter { mealHours.contains($0.hour) }.prefix(count).map(\.self)
        for hour in candidates where picked.count < count && !picked.contains(hour) { picked.append(hour) }
        return picked.sorted { $0.start < $1.start }
    }

    /// Whether a run has more hours than it `offered`, for More to show. Those outside the window count.
    public static func hasMore(_ hours: [HourGroup], offered: [HourGroup]) -> Bool { offered.count < hours.count }

    /// Open hours by where they fall against the window.
    public static func split(_ hours: [HourGroup], window: ClosedRange<Int>) -> (earlier: [HourGroup], shown: [HourGroup], later: [HourGroup]) {
        (
            hours.filter { $0.hour < window.lowerBound }, hours.filter { window.contains($0.hour) },
            hours.filter { $0.hour > window.upperBound }
        )
    }
}

/// The last meal as "since" is followed by it: "since lunch", but "since your snack", which isn't the day's only one.
public enum SinceMeal: Hashable, Sendable {
    /// A meal known by its name alone, in lower case.
    case named(String)
    /// One that takes a "your", in lower case.
    case your(String)
}

/// What a meal is called on its card, from when it was and how much it was.
public enum MealName {
    /// Under this, a meal at any hour is a snack.
    public static let snackKcal = 200.0

    public static func of(_ meal: Moment, calendar: Calendar = .current) -> String {
        if !meal.entries.isEmpty, meal.entries.allSatisfy({ $0.fluid != nil }) { return "Drink" }
        if meal.nutrients.kcal < snackKcal { return "Snack" }
        switch calendar.component(.hour, from: meal.start) {
        case 4..<11: return "Breakfast"
        case 11..<15: return "Lunch"
        case 16..<22: return "Dinner"
        default: return "Snack"
        }
    }

    /// The meal by its name on the Log tab's cards, after "since".
    public static func since(_ meal: Moment, calendar: Calendar = .current) -> SinceMeal {
        let name = of(meal, calendar: calendar)
        switch name {
        case "Breakfast", "Lunch", "Dinner": return .named(name.lowercased())
        default: return .your(name.lowercased())
        }
    }
}

/// A catalog's long name as someone would say it: "Chicken, broilers or fryers, breast, meat only"
/// is "Chicken breast", with the rest kept as its detail. The full name stays on the entry.
public enum FoodLabel {
    /// Heads that only file a food: "Nuts, almonds" is almonds.
    private static let filing: Set<String> = [
        "fish", "nuts", "cereals", "beverage", "beverages", "alcoholic beverage", "alcoholic beverages", "spices", "crustaceans", "mollusks",
        "snacks", "candies", "seeds",
    ]
    /// Words that go in front of the head: "Rice, white" is white rice.
    private static let describing: Set<String> = [
        "white", "brown", "wild", "greek", "sweet", "whole", "whole-wheat", "whole-grain", "olive", "coconut", "canola", "peanut", "black", "red",
        "green", "kidney", "pinto", "wheat", "rye", "iced", "bubble", "sparkling", "light", "fried", "mashed", "scalloped",
    ]
    private static let meats: Set<String> = ["chicken", "turkey", "beef", "pork", "lamb"]
    /// The part of a meat a person names.
    private static let cuts = ["breast", "thigh", "wing", "drumstick", "leg", "tenderloin", "sirloin", "ribeye", "loin", "chop", "ground"]
    /// Parts that name the food better than the head they're filed under, with the parts they say
    /// already: "Beverages, coffee, brewed, espresso" is espresso, and "Coffee, Latte, nonfat" a latte.
    private static let naming: [String: Set<String>] = [
        "espresso": ["coffee", "brewed"], "latte": ["coffee"], "iced latte": ["coffee"], "cappuccino": ["coffee"], "macchiato": ["coffee"],
        "cafe mocha": ["coffee"], "iced cafe mocha": ["coffee"], "cafe con leche": ["coffee"],
        // Fries and hash browns are potatoes, and a brownie is filed with the cookies.
        "french fries": ["potato"], "home fries": ["potato"], "hash brown": ["potato"], "brownie": ["cookie"], "brownies": ["cookies"],
        // Sweets the survey files under "Candy" that have names of their own.
        "lollipop": ["candy"], "licorice": ["candy"], "marshmallow": ["candy"], "taffy": ["candy"], "fruit snacks": ["candy"],
        "fruit leather": ["candy"], "peanut brittle": ["candy"], "sprinkles": ["candy"],
    ]
    /// A part that is the food's own name under the head it's filed by: "Milk, buttermilk" is
    /// buttermilk, "Cream, fluid, half and half" half and half, "Salad dressing, mayonnaise"
    /// mayonnaise. By the head, so buttermilk pancakes stay pancakes.
    private static let ownNames: [String: Set<String>] = [
        "milk": ["buttermilk"], "cream": ["half and half"], "salad dressing": ["mayonnaise"], "bread": ["cornbread", "pan dulce"],
        "sauce": ["salsa"],
        "cheese": ["paneer", "queso fresco", "queso blanco", "queso anejo", "queso asadero", "queso chihuahua", "queso cotija"],
    ]
    /// Dishes a catalog files with their kind after them, which is said before them: "Soup,
    /// tomato" is tomato soup, "Pie, apple" apple pie, "Taco, fish" a fish taco. The value is
    /// how the dish is said after its kind, where that isn't the head itself.
    private static let dishes: [String: String] = [
        "soup": "soup", "stew": "stew", "pie": "pie", "pot pie": "pot pie", "pizza": "pizza", "cake": "cake", "cookie": "cookie",
        "cookies": "cookies", "doughnut": "doughnut", "muffin": "muffin", "muffins": "muffins", "pudding": "pudding", "puddings": "pudding",
        "cobbler": "cobbler", "crisp": "crisp", "taco": "taco", "burrito": "burrito", "quesadilla": "quesadilla", "enchilada": "enchilada",
        "tamale": "tamale", "fajita": "fajita", "nachos": "nachos", "lasagna": "lasagna", "gravy": "gravy", "frozen yogurt": "frozen yogurt",
        "ice cream": "ice cream", "ice creams": "ice cream", "sushi roll": "roll", "candy": "candy", "cereal": "cereal",
        // And the staples filed the same way: "Cheese, cheddar" is cheddar cheese, "Bread,
        // zucchini" zucchini bread, "Sauce, barbecue" barbecue sauce, "Sugars, brown" brown sugar.
        "cheese": "cheese", "bread": "bread", "sauce": "sauce", "syrup": "syrup", "syrups": "syrup", "sugars": "sugar", "milk": "milk",
        "yogurt": "yogurt", "butter": "butter", "oil": "oil", "cream": "cream", "dip": "dip", "bagels": "bagels", "rolls": "rolls",
        "gnocchi": "gnocchi", "biscuit": "biscuit", "topping": "topping", "toppings": "topping",
    ]
    /// Words that say how a dish comes, is made or is sold, not which kind it is: "Pizza, no
    /// cheese" and "Soup, canned" stay as they're filed.
    private static let notKinds: Set<String> = [
        "with", "without", "from", "no", "on", "in", "made", "for", "not", "topped", "filled", "plain", "regular", "light", "lite", "diet",
        "reduced", "low", "nonfat", "lowfat", "fat", "free", "sugar", "frozen", "canned", "cooked", "raw", "dry", "instant", "commercially",
        "home", "homemade", "prepared", "ready", "restaurant", "fast", "food", "school", "bakery", "type", "style", "topping", "crust",
        "tortilla", "only", "other", "flavors", "mix", "recipe", "nfs", "thin", "thick", "medium", "small", "large", "unsweetened", "sweetened",
        "condensed", "dehydrated", "fluid", "crumbs", "sticks", "stuffing", "liquid", "powder", "imitation", "filled", "producer", "table",
        "industrial", "salad", "spread", "product", "substitute", "beverage", "roll",
    ]
    /// Soups that are named without the word: "Soup, New England clam chowder" is the chowder.
    private static let soups: Set<String> = ["chowder", "bisque", "pho", "minestrone", "gazpacho", "borscht", "pozole", "menudo", "broth"]

    /// A dish's kind as it's said before it, when the part is one: a few plain words.
    private static func kind(_ part: String) -> [String]? {
        // A maker's name in capitals isn't a kind: "Oil, PAM cooking spray".
        guard !part.split(separator: " ").contains(where: { $0.count > 1 && $0 == $0.uppercased() && $0 != $0.lowercased() }) else { return nil }
        let words = part.lowercased().split(separator: " ").map(String.init)
        guard (1...4).contains(words.count), words.allSatisfy({ word in word.allSatisfy(\.isLetter) && !notKinds.contains(word) }) else {
            return nil
        }
        return words
    }

    /// The restaurant chains USDA writes first and in capitals, as they write themselves. Both
    /// spellings of TGI Fridays and Wendy's: an entry logged before the catalog respelt them
    /// keeps its name.
    private static let chains: [(written: String, said: String)] = [
        ("McDONALD'S", "McDonald's"), ("BURGER KING", "Burger King"), ("WENDY'S", "Wendy's"), ("WEND'YS", "Wendy's"), ("TACO BELL", "Taco Bell"),
        ("KFC", "KFC"), ("POPEYES", "Popeyes"), ("SUBWAY", "Subway"), ("CHICK-FIL-A", "Chick-fil-A"), ("ARBY'S", "Arby's"),
        ("PIZZA HUT", "Pizza Hut"), ("DOMINO'S", "Domino's"), ("PAPA JOHN'S", "Papa John's"), ("LITTLE CAESARS", "Little Caesars"),
        ("DENNY'S", "Denny's"), ("APPLEBEE'S", "Applebee's"), ("OLIVE GARDEN", "Olive Garden"), ("CRACKER BARREL", "Cracker Barrel"),
        ("TGI FRIDAY'S", "TGI Fridays"), ("T.G.I. FRIDAY'S", "TGI Fridays"), ("ON THE BORDER", "On The Border"),
        ("CARRABBA'S ITALIAN GRILL", "Carrabba's Italian Grill"),
    ]
    /// The survey's few chain burgers, which say the chain last: "Big Mac (McDonalds)".
    private static let chainsLast = [(" (McDonalds)", "McDonald's"), (" (Burger King)", "Burger King")]

    /// A word USDA shouts, as a menu writes it: "BIG MAC" is Big Mac, "McNUGGETS" McNuggets and
    /// "FILET-O-FISH" Filet-O-Fish. Initials and a single letter stay ("B.L.T.", "'N").
    private static func cased(_ text: some StringProtocol) -> String {
        text.split(separator: " ").map { word -> String in
            if word.contains(".") || word.contains("&") { return word.hasSuffix("'S") ? word.dropLast() + "s" : String(word) }
            if word.hasPrefix("Mc"), word.count > 3, word.dropFirst(2).filter(\.isLetter).allSatisfy(\.isUppercase) {
                return "Mc" + word.dropFirst(2).prefix(1) + word.dropFirst(3).lowercased()
            }
            let letters = word.filter(\.isLetter)
            guard letters.count > 1, letters.allSatisfy(\.isUppercase) else { return String(word) }
            if word == "LB" { return "lb" }
            return word.split(separator: "-", omittingEmptySubsequences: false).map { $0.prefix(1) + $0.dropFirst().lowercased() }
                .joined(separator: "-")
        }.joined(separator: " ")
    }

    /// A chain's item as it's ordered, with the chain and the rest as its detail: "McDONALD'S,
    /// Chicken McNUGGETS" is Chicken McNuggets from McDonald's, where the row was titled
    /// "McDONALD'S" and a logged one read so all day.
    private static func chainItem(_ name: String) -> (title: String, detail: String?)? {
        for (last, chain) in chainsLast where name.hasSuffix(last) { return (String(name.dropLast(last.count)), chain) }
        guard let chain = chains.first(where: { name.hasPrefix($0.written + ",") || name.hasPrefix($0.written + " ") }) else { return nil }
        var rest = name.dropFirst(chain.written.count).drop(while: { $0 == "," || $0 == " " })
        var detail = [chain.said]
        // A pizza's size comes before it: 14".
        if let quote = rest.firstIndex(of: "\""), quote != rest.startIndex, rest[..<quote].allSatisfy(\.isNumber) {
            detail.append(String(rest[...quote]))
            rest = rest[rest.index(after: quote)...].drop(while: { $0 == " " })
        }
        // The item is the first part. A word alone before a part with "&" or "and" starts a
        // list that is the item's name: "Sausage, Egg & Cheese McGRIDDLES".
        var end = rest.firstIndex(of: ",") ?? rest.endIndex
        if end != rest.endIndex, !rest[..<end].contains(" ") {
            let after = rest[rest.index(after: end)...]
            let next = after[..<(after.firstIndex(of: ",") ?? after.endIndex)]
            if next.contains(" & ") || next.contains(" and ") { end = next.endIndex }
        }
        // As far as a note in brackets, what a sub is on, or what it comes with where that
        // goes on as a list: "Original Taco with beef, cheese and lettuce".
        let item = rest[..<end]
        let cuts = [item.range(of: " ("), item.range(of: " on "), end != rest.endIndex ? item.range(of: " with ") : nil]
        if let cut = cuts.compactMap({ $0?.lowerBound }).min() { end = cut }
        var title = cased(rest[..<end])
        guard !title.isEmpty else { return nil }
        // The rest as written, a note without its brackets, and not when USDA analysed it.
        var more = rest[end...].split(separator: ",").map { part -> String in
            let part = part.trimmingCharacters(in: .whitespaces)
            return cased(part.hasPrefix("(") && part.hasSuffix(")") ? String(part.dropFirst().dropLast()) : part)
        }.filter { !$0.isEmpty && !$0.hasPrefix("analyzed") }
        // A piece of fried chicken is filed recipe first: "Fried Chicken, ORIGINAL RECIPE, Drumstick".
        if title.lowercased() == "fried chicken", more.count > 1 { title = "Fried chicken \(more.remove(at: 1).lowercased())" }
        return (title.prefix(1).uppercased() + title.dropFirst(), (detail + more).joined(separator: ", "))
    }

    /// USDA's notes in brackets, which say where a food came from or how it was measured rather
    /// than what it is: "(Includes foods for USDA's Food Distribution Program)".
    private static let notes = #"\s*\((?i:includes|for reference)[^)]*\)"#

    public static func parts(of name: String) -> (title: String, detail: String?) {
        // Most names have no brackets, and a marker reads every row's name: skip the pattern for them.
        let name = name.contains("(") ? name.replacingOccurrences(of: notes, with: "", options: .regularExpression) : name
        if let ordered = chainItem(name) { return ordered }
        var parts = name.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        // Another maker's name written first and in capitals stays whole.
        guard parts.count > 1, parts[1] != parts[1].uppercased() else { return (name, nil) }
        var title = parts.removeFirst()
        let head = title.lowercased()
        if let index = parts.firstIndex(where: { naming[$0.lowercased()] != nil }) {
            title = parts.remove(at: index)
            let said = naming[title.lowercased()] ?? []
            parts.removeAll { said.contains($0.lowercased()) }
        } else if let deli = parts.firstIndex(where: { $0.lowercased() == "prepackaged or deli" }) {
            // The survey's sliced meats: "Turkey, prepackaged or deli, luncheon meat" is deli turkey.
            parts.remove(at: deli)
            parts.removeAll { $0.lowercased() == "luncheon meat" }
            title = "Deli \(head)"
        } else if filing.contains(head), let first = parts.first, !saysHow(first) {
            // Not where what follows only says how it comes: "Fish, cooked" is fish.
            title = parts.removeFirst()
        } else if head == "egg", parts.first?.lowercased() == "whole" {
            // An egg is whole unless it's said to be the white or the yolk.
            parts.removeFirst()
        } else if let own = ownNames[head], let index = parts.firstIndex(where: { own.contains($0.lowercased()) }) {
            title = parts.remove(at: index)
        } else if head == "salad dressing", let first = parts.first, let words = kind(first) {
            // A dressing by its kind, which the catalog may say with the word again: "Salad
            // dressing, ranch dressing" is ranch dressing, and "…, honey mustard" the same way.
            title = words.last == "dressing" ? first : "\(first) dressing"
            parts.removeFirst()
        } else if head == "cheese", parts.count > 1, parts[0].lowercased() == "pasteurized process", kind(parts[1]) != nil {
            // American cheese is filed by how it's made first.
            title = "\(parts.remove(at: 1)) cheese"
        } else if let said = dishes[head], let first = parts.first, let words = kind(first),
            // An oil's butter or lecithin is that, not a kind of oil.
            !(head == "oil" && ["butter", "lecithin"].contains(words[words.count - 1]))
        {
            // The part may say the dish itself: "Sauce, tomato chili sauce".
            let whole = words[words.count - 1] == said || (head == "soup" && soups.contains(words[words.count - 1]))
            title = whole ? first : "\(first) \(said)"
            parts.removeFirst()
        } else if let first = parts.first, describing.contains(first.lowercased()) {
            title = "\(first) \(head)"
            parts.removeFirst()
        } else if meats.contains(head), let steak = parts.firstIndex(where: { $0.lowercased() == "steak" }) {
            // A steak by its cut, where the survey names one: "Beef, steak, sirloin, cooked" is
            // a sirloin steak.
            parts.remove(at: steak)
            let cut = steak < parts.count && !saysHow(parts[steak]) && !parts[steak].contains(" ") ? parts.remove(at: steak) : head
            title = "\(cut) steak"
        } else if meats.contains(head), let index = parts.firstIndex(where: { part in cuts.contains { part.lowercased().contains($0) } }) {
            let cut = parts.remove(at: index).lowercased()
            title = cut.contains("ground") ? "Ground \(head)" : "\(head) \(cut)"
        }
        // How a chicken was raised isn't what anyone calls it.
        if meats.contains(head) { parts.removeAll { $0.lowercased().hasPrefix("broilers") } }
        let detail = parts.joined(separator: ", ")
        return (title.prefix(1).uppercased() + title.dropFirst(), detail.isEmpty ? nil : detail)
    }

    /// Whether a part only says how the food was cooked or comes: "cooked", "baked or broiled".
    private static func saysHow(_ part: String) -> Bool {
        let words = part.lowercased().split(whereSeparator: { $0 == " " || $0 == "," }).map(String.init)
        return !words.isEmpty && words.allSatisfy { cooking.contains($0) || states.contains($0) || coatings.contains($0) || $0 == "or" }
    }

    /// What a food was cooked in, which isn't a cut or a kind of it: "Pork, steak, coated".
    private static let coatings: Set<String> = ["coated", "breaded", "battered"]

    /// How a food was cooked, the most particular way first: "cooked, roasted" was roasted.
    private static let cooking: Set<String> = [
        "roasted", "grilled", "baked", "boiled", "hard-boiled", "soft-boiled", "steamed", "fried", "pan-fried", "deep-fried", "stir-fried",
        "broiled", "braised", "stewed", "poached", "scrambled", "toasted", "microwaved", "smoked", "sauteed", "sautéed", "mashed", "omelet",
    ]
    /// The state it's in, when it wasn't cooked any particular way.
    private static let states: Set<String> = ["cooked", "raw", "uncooked", "dry", "dried", "canned", "frozen", "brewed", "instant"]
    /// How much fat a dairy food has, said as the whole part: "Yogurt, Greek, plain, lowfat".
    private static let fats: Set<String> = [
        "nonfat", "non-fat", "lowfat", "low fat", "low-fat", "reduced fat", "fat free", "fat-free", "skim", "skim milk", "whole milk", "part skim",
    ]
    /// The markers of fruit and vegetables, which are eaten raw: "Bananas, raw" is bananas.
    private static let produce: Set<String> = [
        "🍠", "🍆", "🍍", "🥔", "🥦", "🥕", "🍅", "🌽", "🥑", "🫑", "🧅", "🧄", "🍄", "🥒", "🥗", "🍌", "🍎", "🍊", "🍋", "🍓", "🫐", "🍇", "🥭",
        "🍑", "🍐", "🍒", "🍉",
    ]
    /// Names this short are already how someone would write them: "Coffee, black".
    private static let alreadyShort = 24

    /// A food's name on a line of its own, as Today's thread says it: what it is, and how it was
    /// cooked or how much fat it has when the catalog says ("Chicken breast, roasted", "White rice,
    /// cooked", "Greek yogurt, lowfat"). `rest` is the rest of the catalog's detail, for where foods
    /// must be told apart (the composer's matches); nil when nothing's left.
    public static func spoken(_ name: String) -> (short: String, rest: String?) {
        let (title, detail) = parts(of: name)
        guard let detail else { return (title, nil) }
        var rest = detail.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let fresh = produce.contains(FoodMarker.of(title))
        let written = name.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) }
        // Nothing to cut from a short name read as written, except the raw of a fruit.
        if written?.lowercased() == title.lowercased(), rest.count == 1, name.count <= alreadyShort, !(fresh && rest[0].lowercased() == "raw") {
            return (name, nil)
        }
        func leading(_ part: String) -> String { part.lowercased().split(separator: " ").first.map(String.init) ?? "" }
        var said: String?
        if let index = rest.firstIndex(where: { cooking.contains(leading($0)) }) {
            said = leading(rest.remove(at: index))
            // "Cooked" says less than "roasted" beside it.
            rest.removeAll { leading($0) == "cooked" }
        } else if let index = rest.firstIndex(where: { $0.lowercased() == "decaffeinated" }) {
            rest.remove(at: index)
            said = "decaf"
        } else if let index = rest.firstIndex(where: { states.contains(leading($0)) }), !(fresh && leading(rest[index]) == "raw") {
            said = leading(rest.remove(at: index))
        } else if let index = rest.firstIndex(where: { fats.contains($0.lowercased()) }) {
            said = rest.remove(at: index).lowercased()
        }
        let short = said.map { "\(title), \($0)" } ?? title
        return (short, rest.isEmpty ? nil : rest.joined(separator: ", "))
    }

    /// ``spoken(_:)``'s short name alone.
    public static func short(_ name: String) -> String { spoken(name).short }

    /// What a food is, for a tile or a list of several: "Chicken breast", "Greek yogurt".
    public static func title(_ name: String) -> String { parts(of: name).title }
}

/// The small picture beside a food. The catalogs say what a food is only in its name, so this reads
/// the name, the most particular words first; anything it doesn't know gets a plate.
public enum FoodMarker {
    public static let unknown = "🍽️"

    /// In order: "sweet potato" before "potato", "eggplant" before "egg".
    private static let table: [(words: [String], marker: String)] = [
        (["coffee", "espresso", "latte"], "☕️"), (["tea"], "🍵"), (["water"], "💧"), (["juice"], "🧃"), (["beer"], "🍺"), (["wine"], "🍷"),
        (["soda", "cola", "shake", "smoothie", "whey"], "🥤"),
        // A chain's burgers by their own names.
        (["burger", "hamburger", "cheeseburger", "big mac", "whopper", "quarter pounder", "mcdouble"], "🍔"), (["pizza"], "🍕"), (["taco"], "🌮"),
        (["burrito"], "🌯"), (["sandwich"], "🥪"),
        (["hot dog", "sausage", "frankfurter"], "🌭"), (["fries"], "🍟"), (["popcorn"], "🍿"), (["ice cream", "mcflurry", "frosty", "sundae"], "🍨"),
        (["sweet potato"], "🍠"), (["eggplant"], "🍆"), (["peanut"], "🥜"), (["pineapple"], "🍍"),
        (["chicken", "turkey"], "🍗"), (["bacon"], "🥓"), (["beef", "steak", "pork", "lamb"], "🥩"), (["ham"], "🍖"),
        (["salmon", "tuna", "cod", "tilapia", "trout", "fish"], "🐟"), (["shrimp", "prawn"], "🍤"), (["egg"], "🥚"),
        (["yogurt", "milk"], "🥛"), (["cheese"], "🧀"), (["butter"], "🧈"),
        (["oat", "oatmeal", "cereal", "granola", "muesli"], "🥣"), (["rice"], "🍚"), (["pasta", "spaghetti", "noodle", "macaroni"], "🍝"),
        (["bread", "toast", "bagel", "bun"], "🍞"), (["soup", "stew", "chili"], "🍲"),
        (["potato"], "🥔"), (["broccoli"], "🥦"), (["carrot"], "🥕"), (["tomato"], "🍅"), (["corn"], "🌽"), (["avocado"], "🥑"),
        (["pepper"], "🫑"), (["onion"], "🧅"), (["garlic"], "🧄"), (["mushroom"], "🍄"), (["cucumber"], "🥒"),
        (["salad", "lettuce", "spinach", "kale", "greens"], "🥗"), (["bean", "lentil", "chickpea", "tofu"], "🫘"),
        (["banana"], "🍌"), (["apple"], "🍎"), (["orange", "clementine"], "🍊"), (["lemon", "lime"], "🍋"), (["strawberr"], "🍓"),
        (["blueberr"], "🫐"), (["grape"], "🍇"), (["mango"], "🥭"), (["peach", "nectarine"], "🍑"), (["pear"], "🍐"), (["cherr"], "🍒"),
        (["melon"], "🍉"), (["almond", "walnut", "cashew", "pecan", "pistachio", "nuts"], "🌰"), (["oil"], "🫒"), (["honey"], "🍯"),
        (["chocolate"], "🍫"), (["cookie"], "🍪"), (["cake", "muffin"], "🍰"), (["donut", "doughnut"], "🍩"), (["candy", "candies"], "🍬"),
    ]

    public static func of(_ name: String) -> String {
        // What it's called first: "Chicken, broilers, with rice" is chicken.
        match(FoodLabel.parts(of: name).title) ?? match(name) ?? unknown
    }

    private static func match(_ text: String) -> String? {
        let lowered = text.lowercased()
        let tokens = lowered.split { !$0.isLetter }.map(String.init)
        let found = table.first { entry in
            entry.words.contains { word in word.contains(" ") ? lowered.contains(word) : tokens.contains { $0.hasPrefix(word) } }
        }
        return found?.marker
    }
}
