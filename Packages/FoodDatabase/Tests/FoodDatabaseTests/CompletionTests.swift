import Foundation
import SystemCore
import Testing

@testable import FoodDatabase

@Suite("Search completions")
struct CompletionTests {
    func food(_ name: String, brand: String? = nil) -> FoodMatch {
        FoodMatch(
            food: Food(
                id: name, name: name, brand: brand, basis: .serving, nutrients: Nutrients(kcal: 1, protein: 0, carbs: 0, fat: 0), source: .custom),
            score: 1, personal: false)
    }

    func mine(_ name: String) -> FoodMatch {
        var match = food(name)
        match.personal = true
        return match
    }

    /// A packaged food, scanned as much as `popularity` says.
    func label(_ name: String, brand: String, popularity: Double = 0, away: Bool = false) -> FoodMatch {
        FoodMatch(
            food: Food(
                id: "\(name)|\(brand)", name: name, brand: brand, basis: .g, nutrients: Nutrients(kcal: 1, protein: 0, carbs: 0, fat: 0),
                source: .off, popularity: popularity),
            score: 1, personal: false, away: away)
    }

    @Test func aWordIsFinishedAndTakenOneWordOn() {
        let found = ["Chicken breast", "Chicken breast strips", "Chicken soup"].map { food($0) }
        let phrases = FoodCompletions.suggest("chick", from: found)
        #expect(phrases.first == "chicken")
        #expect(phrases.contains("chicken breast"))
        #expect(phrases.contains("chicken soup"))
    }

    @Test func whatsAlreadyTypedIsNotOffered() {
        #expect(!FoodCompletions.suggest("chicken", from: [food("Chicken"), food("Chicken soup")]).contains("chicken"))
        let phrases = FoodCompletions.suggest("banana", from: [food("Bananas")])
        #expect(!phrases.contains("banana") && !phrases.contains("bananas"))
        // Nor the same name written as one word: "hotdog" is a hot dog already.
        #expect(!FoodCompletions.suggest("hotdog", from: []).contains("hot dog"))
    }

    @Test func aWordCanMatchPartWayThroughAName() {
        #expect(FoodCompletions.suggest("yog", from: [food("Greek yogurt")]).contains("greek yogurt"))
    }

    @Test func aBrandTypedStaysInThePhrase() {
        #expect(FoodCompletions.suggest("fage yog", from: [food("Greek yogurt", brand: "Fage")]).contains("fage greek yogurt"))
    }

    @Test func theSameFoodSaidTwoWaysIsOnePhrase() {
        let phrases = FoodCompletions.suggest("ban", from: [food("Banana"), food("Bananas")])
        #expect(phrases.filter { $0 == "banana" || $0 == "bananas" }.count == 1)
        // Nor a brand with and without its apostrophe.
        let chains = FoodCompletions.suggest("mcd", from: [food("McDonald's"), food("McDonalds"), food("Mcdonald’s")])
        #expect(chains.filter { $0.hasPrefix("mcdonald") }.count == 1)
    }

    @Test func thePersonsOwnFoodsComeBeforeWhatsCommon() {
        let found = [mine("Chicken thigh")] + ["Chicken soup", "Chicken soup broth", "Chicken soup cream"].map { food($0) }
        let phrases = FoodCompletions.suggest("chicken", from: found)
        #expect(phrases.first == "chicken thigh")
    }

    @Test func phrasesDontStopOnAConnector() {
        // A food with few everyday phrases of its own, so the row's is among those offered.
        let phrases = FoodCompletions.suggest("quinoa", from: [food("Quinoa with beans and peppers")])
        #expect(phrases.contains("quinoa with beans"))
        #expect(!phrases.contains("quinoa with"))
    }

    @Test func bracketsAndCommasStayOut() {
        #expect(FoodCompletions.phraseWords("Oats, rolled (dry)") == ["oats", "rolled"])
    }

    @Test func aLabelNamesThePhrase() {
        let found = [food("Chicken, broilers or fryers, breast")]
        let phrases = FoodCompletions.suggest("chick", from: found) { _ in "Chicken breast" }
        #expect(phrases.contains("chicken breast"))
    }

    @Test func accentsAndCapitalsDontMatter() {
        #expect(FoodCompletions.suggest("CREME", from: [food("Crème fraîche")]).contains("crème fraîche"))
    }

    @Test func oneLetterIsTooSoon() {
        #expect(FoodCompletions.suggest("c", from: [food("Chicken")]).isEmpty)
    }

    @Test func theLimitHolds() {
        let found = (0..<30).map { food("Chicken \(["soup", "pie", "salad", "wrap", "curry", "stew", "tikka"][$0 % 7]) \($0)") }
        #expect(FoodCompletions.suggest("chick", from: found, limit: 5).count == 5)
    }

    @Test func everydayFoodsComeBeforeWhatTheRowsHappenToHold() {
        // Sixty rows for "co" are mostly cookies and corn; coffee is what's logged most.
        let rows = ["Cookies, chocolate chip", "Cookies, sugar", "Corn, sweet", "Cocoa mix"].map { food($0) }
        #expect(FoodCompletions.suggest("co", from: rows).first == "coffee")
        let green = FoodCompletions.suggest("gre", from: ["Green plantains", "Dandelion greens"].map { food($0) })
        #expect(Array(green.prefix(2)) == ["greek yogurt", "green beans"])
        // A later word finds one too, after the foods that start as typed.
        let yogurts = FoodCompletions.suggest("yog", from: [])
        #expect(yogurts.first == "yogurt" && yogurts.contains("greek yogurt"))
        // And the next word narrows them: side by side, in the order typed.
        #expect(FoodCompletions.suggest("protein b", from: [label("Protein+ Penne", brand: "Barilla", popularity: 3)]).first == "protein bar")
        #expect(FoodCompletions.suggest("chicken b", from: []).first == "chicken breast")
    }

    @Test func theWaysFoodsAreSaidAreOffered() {
        // What a way of cooking or keeping a food most often goes on to, the likeliest first.
        #expect(Array(FoodCompletions.suggest("grilled s", from: []).prefix(3)) == ["grilled salmon", "grilled shrimp", "grilled steak"])
        #expect(FoodCompletions.suggest("raw", from: []).first == "raw almonds")
        #expect(FoodCompletions.suggest("fat f", from: []).first == "fat free milk")
        #expect(FoodCompletions.suggest("uns", from: []).first == "unsalted butter")
        // After the foods themselves: "gr" is still Greek yogurt, "ste" steak.
        #expect(FoodCompletions.suggest("gr", from: []).first == "greek yogurt")
        #expect(FoodCompletions.suggest("ste", from: []).first == "steak")
        // A food typed out goes on to the ways it comes, each said once: "fried eggs" is the list's "fried egg".
        let salmon = FoodCompletions.suggest("salmon", from: [])
        #expect(salmon.contains("grilled salmon") && salmon.contains("smoked salmon"))
        let eggs = FoodCompletions.suggest("fried e", from: [])
        #expect(eggs.first == "fried egg" && !eggs.contains("fried eggs"))
        // Only by words typed in its order: "chicken b" isn't baked chicken.
        #expect(!FoodCompletions.suggest("chicken b", from: []).contains("baked chicken"))
        // And a few of one kind leave room for whatever else is being typed.
        let whole = FoodCompletions.suggest("who", from: [], limit: 5)
        #expect(whole.first == "whole milk" && whole.filter { $0.hasPrefix("whole wheat") } == ["whole wheat bread", "whole wheat pasta"])
    }

    @Test func theBrandsPeopleScanAreOffered() {
        #expect(FoodCompletions.suggest("starb", from: []).contains("starbucks"))
        #expect(FoodCompletions.suggest("chob", from: []).first == "chobani")
        #expect(FoodCompletions.suggest("trader j", from: []).contains("trader joe's"))
        // After the foods: "ch" is cheese and chicken before Chobani.
        #expect(!FoodCompletions.suggest("ch", from: [], limit: 5).contains("chobani"))
    }

    @Test func aNameTypedAsOneWordIsOnItsWayToTheTwo() {
        #expect(FoodCompletions.suggest("hotd", from: []).contains("hot dog"))
        #expect(FoodCompletions.suggest("redb", from: []).contains("red bull"))
        #expect(FoodCompletions.suggest("peanutb", from: []).first == "peanut butter")
    }

    @Test func oneLabelsWordingIsNotASearch() {
        // A product nobody looks for by name, a typo on a label, a food sold abroad.
        #expect(FoodCompletions.suggest("hot d", from: [label("Hot Dogs Nature", brand: "Auchan")]) == ["hot dog"])
        #expect(!FoodCompletions.suggest("greek y", from: [label("Greek Yougert", brand: "Dairy")]).contains("greek yougert"))
        #expect(!FoodCompletions.suggest("ban", from: [label("Bananes", brand: "Bio", popularity: 4, away: true)]).contains("bananes"))
        // One people scan is.
        #expect(FoodCompletions.suggest("oreo", from: [label("Oreo Thins", brand: "Nabisco", popularity: 3)]).contains("oreo thins"))
        // Nor part of a name that ends on no food: "greek style" only ever goes on to yogurt.
        let styled = ["Greek Style Yogurt", "Greek Style Yoghurt", "Greek Style Plain Yogurt"].map { label($0, brand: "Dairy", popularity: 3) }
        #expect(!FoodCompletions.suggest("greek", from: styled).contains("greek style"))
        #expect(!FoodCompletions.suggest("app", from: [label("Apple Apple", brand: "Juicy", popularity: 3)]).contains("apple apple"))
    }

    @Test func aBrandGoesOnToTheFoodsItMakes() {
        let yogurts = ["Non-Fat Greek Yogurt, Vanilla", "Whole Milk Greek Yogurt Plain", "Less Sugar Greek Yogurt Peach"].map {
            label($0, brand: "Chobani")
        }
        #expect(FoodCompletions.suggest("chobani", from: yogurts).contains("chobani greek yogurt"))
        #expect(FoodCompletions.suggest("chobani g", from: yogurts) == ["chobani greek yogurt"])
        // Only once the brand is what's typed first.
        #expect(!FoodCompletions.suggest("greek", from: yogurts).contains("chobani greek yogurt"))
    }

    @Test func aChainsItemIsReadFromTheCatalogsName() {
        let muffin = FoodMatch(
            food: Food(
                id: "usda:1", name: "McDONALD'S, Egg McMUFFIN", brand: nil, basis: .g, nutrients: Nutrients(kcal: 1, protein: 0, carbs: 0, fat: 0),
                source: .usda),
            score: 1, personal: false)
        // The app says the food by its chain; the item is in the catalog's name.
        #expect(FoodCompletions.suggest("egg mc", from: [muffin]) { _ in "McDONALD'S" } == ["egg mcmuffin"])
        let mac = FoodMatch(
            food: Food(
                id: "usda:2", name: "McDONALD'S, BIG MAC", brand: nil, basis: .g, nutrients: Nutrients(kcal: 1, protein: 0, carbs: 0, fat: 0),
                source: .usda),
            score: 1, personal: false)
        #expect(FoodCompletions.suggest("big m", from: [mac]) == ["big mac"])
    }

    @Test func aChainsItemSaidByTheItemIsOfferedAfterTheChain() {
        let item = { (name: String) in
            FoodMatch(
                food: Food(
                    id: name, name: name, brand: nil, basis: .g, nutrients: Nutrients(kcal: 1, protein: 0, carbs: 0, fat: 0), source: .usda),
                score: 1, personal: false)
        }
        // As the app says them: the item, without the chain.
        let said = [
            "McDONALD'S, Chicken McNUGGETS": "Chicken McNuggets", "McDONALD'S, Hotcakes (plain)": "Hotcakes",
            "McDONALD'S, FILET-O-FISH": "Filet-O-Fish",
            "TACO BELL, Soft Taco with steak": "Soft Taco with steak", "KFC, Fried Chicken, ORIGINAL RECIPE, Drumstick": "Fried chicken drumstick",
        ]
        let label = { (food: Food) in said[food.name] ?? food.name }
        let nuggets = [item("McDONALD'S, Chicken McNUGGETS"), item("Nuts, mixed nuts"), item("Nutella")]
        // With the chain as typed, so what's offered still finds the chain's; and nothing
        // else the letters begin.
        #expect(FoodCompletions.suggest("mcdonalds nu", from: nuggets, label: label) == ["mcdonalds chicken mcnuggets"])
        #expect(FoodCompletions.suggest("mcdonalds chicken nu", from: nuggets, label: label) == ["mcdonalds chicken mcnuggets"])
        // An item the search found by another word for it, which no phrase says.
        #expect(FoodCompletions.suggest("mcdonalds pan", from: [item("McDONALD'S, Hotcakes (plain)")], label: label) == ["mcdonalds hotcakes"])
        #expect(FoodCompletions.suggest("mcdonalds fish", from: [item("McDONALD'S, FILET-O-FISH")], label: label) == ["mcdonalds filet-o-fish"])
        #expect(
            FoodCompletions.suggest("kfc leg", from: [item("KFC, Fried Chicken, ORIGINAL RECIPE, Drumstick")], label: label) == [
                "kfc fried chicken drumstick"
            ])
        // The chain's own word again in the item is no word said twice.
        #expect(FoodCompletions.suggest("taco bell so", from: [item("TACO BELL, Soft Taco with steak")], label: label).first == "taco bell soft taco")
        // The item typed alone is still offered alone, and another chain's item isn't this one's.
        #expect(FoodCompletions.suggest("mcnug", from: nuggets, label: label) == ["chicken mcnuggets"])
        #expect(FoodCompletions.suggest("wendys nu", from: nuggets, label: label).allSatisfy { !$0.contains("mcnuggets") || !$0.hasPrefix("wendys") })
    }

    @Test func aChainGoesOnToItsItems() {
        let chain = { (name: String) in
            FoodMatch(
                food: Food(
                    id: name, name: name, brand: nil, basis: .g, nutrients: Nutrients(kcal: 1, protein: 0, carbs: 0, fat: 0), source: .usda),
                score: 1, personal: false)
        }
        // The app says each by its chain alone; what the chain sells is in the catalog's name.
        let said = { (food: Food) in String(food.name.prefix { $0 != "," }) }
        let items = ["KFC, biscuit", "KFC, Coleslaw", "KFC, Popcorn Chicken"].map(chain)
        let typed = FoodCompletions.suggest("kfc", from: items, label: said)
        #expect(typed.contains("kfc biscuit") && typed.contains("kfc coleslaw") && !typed.contains("kfc"))
        // The chain alone while it's still being typed, then its items.
        #expect(FoodCompletions.suggest("kf", from: items, label: said).first == "kfc")
        // A chain's own word for an item is one to search by, though the name starts otherwise.
        let nuggets = [chain("McDONALD'S, Chicken McNUGGETS")]
        #expect(FoodCompletions.suggest("mcnug", from: nuggets) { _ in "McDONALD'S" } == ["chicken mcnuggets"])
        // Not a few letters of an everyday word found later in an item's name.
        #expect(FoodCompletions.suggest("chi", from: nuggets) { _ in "McDONALD'S" }.contains("chicken mcnuggets") == false)
    }

    @Test func aNameTypedApartOrInsideAProductsIsOffered() {
        // Typed apart, a name written as one word.
        let sauce = [label("Chick-fil-A Sauce", brand: "Chick-fil-A", popularity: 3), label("Chick-fil-A Polynesian Sauce", brand: "Chick-fil-A")]
        #expect(FoodCompletions.suggest("chick fi", from: sauce).first == "chick-fil-a")
        let cereal = [label("Cap'n Crunch", brand: "Quaker", popularity: 3), label("Cap'n Crunch Berries", brand: "Quaker")]
        #expect(FoodCompletions.suggest("cap n", from: cereal).first == "cap'n crunch")
        // The brand a product's name starts with is a whole thing to search for.
        let crackers = [label("Wheat Thins Original", brand: "Wheat Thins"), label("Wheat Thins Sundried Tomato", brand: "Wheat Thins")]
        #expect(FoodCompletions.suggest("wheat t", from: crackers).contains("wheat thins"))
        // The word the search took a typo for is offered with what reads as typed among the rest.
        let begun = [food("Chou, raw"), label("Hot Sauce", brand: "Cholula"), label("Salsa Verde", brand: "Cholula")]
        #expect(Array(FoodCompletions.suggest("cholu", from: begun).prefix(2)) == ["chou", "cholula"])
    }

    @Test func whatIsTypedBeforeTheFoodStays() {
        // An amount: the food after it is completed, and few are offered.
        #expect(FoodCompletions.suggest("2 eg", from: []).first == "2 eggs" && FoodCompletions.suggest("2 eg", from: []).count <= 3)
        #expect(FoodCompletions.suggest("cup of ri", from: []).first == "cup of rice")
        #expect(FoodCompletions.suggest("slice of pi", from: []).first == "slice of pizza")
        #expect(FoodCompletions.suggest("jar of pea", from: []).first == "jar of peanut butter")
        #expect(FoodCompletions.suggest("200g chi", from: []).first == "200g chicken")
        // A number as a word, where nothing typed so far is a name; a brand that starts so is still offered.
        #expect(FoodCompletions.suggest("two eg", from: []).first == "two eggs")
        let yogurt = [label("Two Good Vanilla Yogurt", brand: "Two Good", popularity: 3), label("Two Good Strawberry Yogurt", brand: "Two Good")]
        #expect(FoodCompletions.suggest("two g", from: yogurt).first?.hasPrefix("two good") == true)
        // A food and what joins the next to it.
        #expect(FoodCompletions.suggest("eggs on to", from: []).first == "eggs on toast")
        #expect(FoodCompletions.suggest("burger and fr", from: []).first == "burger and french fries")
        // After "with", what most often comes with a food leads.
        #expect(FoodCompletions.suggest("toast with bu", from: []).first == "toast with butter")
        #expect(FoodCompletions.suggest("coffee with cr", from: []).first == "coffee with cream")
        #expect(FoodCompletions.suggest("coffee with m", from: []) == ["coffee with milk"])
        // A name with "and" in it goes on as the name.
        #expect(FoodCompletions.suggest("chicken and r", from: []).first == "chicken and rice")
        #expect(FoodCompletions.suggest("mac and ch", from: []).first == "mac and cheese")
        #expect(FoodCompletions.suggest("peanut butter and j", from: []).first == "peanut butter and jelly")
        // One letter after the amount is too few, as it is alone.
        #expect(FoodCompletions.suggest("2 e", from: []).isEmpty && FoodCompletions.suggest("cup of r", from: []).isEmpty)
    }

    @Test func whatAFoodIsLeftWithoutAndAChainsPlateGoOn() {
        let first = { (typed: String) in FoodCompletions.suggest(typed, from: []).first }
        // After "no" and "without", what that kind of food usually has, kept after what's typed.
        #expect(first("burger no b") == "burger no bun" && first("salad no d") == "salad no dressing")
        #expect(first("coffee no s") == "coffee no sugar" && first("toast no b") == "toast no butter")
        #expect(first("chicken breast no s") == "chicken breast no skin" && first("latte no f") == "latte no foam")
        // Before a letter of it is typed, the likeliest three.
        #expect(FoodCompletions.suggest("coffee without", from: []) == ["coffee without sugar", "coffee without milk", "coffee without cream"])
        #expect(Array(FoodCompletions.suggest("burger no", from: []).prefix(2)) == ["burger no bun", "burger no cheese"])
        // And nothing that only starts so: no steak for "peanut butter no st".
        #expect(!FoodCompletions.suggest("peanut butter no st", from: []).contains { $0.hasPrefix("peanut butter no") })
        // With, by the kind of food too: a steak comes with rice and goes without sauce.
        #expect(first("burger with b") == "burger with bacon" && first("pancakes with s") == "pancakes with syrup")
        #expect(FoodCompletions.suggest("coffee with cr", from: []) == ["coffee with cream", "coffee with creamer"])
        #expect(first("steak with") == "steak with rice" && first("steak no") == "steak no skin")
        // A chain's plate goes on to what else the chain is known for, and the "five" of
        // Five Guys counts nothing.
        #expect(first("five guys burger and") == "five guys burger and french fries")
        #expect(first("five guys burger and f") == "five guys burger and french fries")
        #expect(first("mcdonalds big mac and fr") == "mcdonalds big mac and french fries")
        #expect(!FoodCompletions.suggest("five guys burger and", from: []).contains { $0.hasPrefix("five hamburger") })
        // A way of two words goes on by a letter: "sugar free j", "gluten free b".
        #expect(FoodCompletions.suggest("sugar free j", from: []).first == "sugar free jello")
        #expect(FoodCompletions.suggest("gluten free b", from: []).first == "gluten free bread")
        #expect(first("decaf t") == "decaf tea" && first("low sodium s") == "low sodium soy sauce")
        // One that starts with a food's own name waits for its second word.
        #expect(FoodCompletions.suggest("sugar", from: []).allSatisfy { !$0.hasPrefix("sugar free") })
        #expect(first("sugar f") == "sugar free jello")
        // A phrase doesn't end on a title: Diet Dr Pepper isn't cut at "diet dr".
        let pepper = [label("Diet Dr Pepper", brand: "Dr Pepper", popularity: 3), label("Diet Dr Pepper Cherry", brand: "Dr Pepper")]
        let diet = FoodCompletions.suggest("diet d", from: pepper)
        #expect(diet.contains("diet dr pepper") && !diet.contains("diet dr"))
    }

    @Test func aPlateBeingTypedGoesOnByItsLastFood() {
        let first = { (typed: String) in FoodCompletions.suggest(typed, from: []).first }
        // After foods with nothing between them, and after a list's commas.
        #expect(first("eggs bacon and to") == "eggs bacon and toast")
        #expect(first("eggs, bacon, to") == "eggs, bacon, toast")
        // Past "a" or "the": the food begun is what follows it.
        #expect(first("coffee and a ba") == "coffee and a banana")
        #expect(FoodCompletions.suggest("burger and a s", from: []).isEmpty)
        // What goes on starts as the food typed after the lead does, and nothing else is offered.
        #expect(FoodCompletions.suggest("chicken and rice and", from: []).allSatisfy { $0.hasPrefix("chicken and rice and") })
    }

    @Test func aPercentStaysOnItsNumber() {
        // A label's "Cottage Cheese 2%" was offered as "cottage cheese 2".
        #expect(FoodCompletions.phraseWords("Cottage Cheese 2%") == ["cottage", "cheese", "2%"])
        #expect(FoodCompletions.phraseWords("Dark Chocolate, 70% Cacao") == ["dark", "chocolate", "70%", "cacao"])
        // A sign on its own, or after a word, is dropped as other marks are.
        #expect(FoodCompletions.phraseWords("50 % less sugar!") == ["50", "less", "sugar"] && FoodCompletions.phraseWords("juice%") == ["juice"])
        #expect(FoodCompletions.suggest("cottage cheese 2", from: [food("Cottage Cheese 2%")]).first == "cottage cheese 2%")
        #expect(FoodCompletions.suggest("1% m", from: []).first == "1% milk" && FoodCompletions.suggest("2% m", from: []).first == "2% milk")
    }

    @Test func theSurveysFoodsAreOfferedByTheirNames() {
        let first = { (typed: String) in FoodCompletions.suggest(typed, from: []).first }
        #expect(first("coffee cr") == "coffee creamer" && first("raisin b") == "raisin bran" && first("beet j") == "beet juice")
        #expect(first("chocolate chip m") == "chocolate chip muffin" && first("pumpkin br") == "pumpkin bread")
        #expect(first("buffalo s") == "buffalo sauce" && first("dried m") == "dried mango" && first("corn fl") == "corn flakes")
        // After the ones logged more: a muffin and a blueberry one come first.
        let muffins = FoodCompletions.suggest("muff", from: [])
        let place = { (phrase: String) in muffins.firstIndex(of: phrase) ?? Int.max }
        #expect(muffins.first == "muffin" && place("blueberry muffin") < place("chocolate chip muffin"), "\(muffins)")
        #expect(muffins.contains("chocolate chip muffin"), "\(muffins)")
        // And they're kinds of their word, which an English muffin isn't: a muffin goes on to them.
        #expect(Variety.kinds(of: "muffin").first == "blueberry muffin" && Variety.kinds(of: "muffin").contains("chocolate chip muffin"))
        #expect(!Variety.kinds(of: "muffin").contains("english muffin"))
        // Read whole, "raisin bran" is the cereal where the catalogs' labels aren't there.
        #expect(shortNames["raisin bran"] == "raisin bran cereal")
        #expect(Catalogs.usda.top("raisin bran", 1).first?.contains("Raisin Bran") == true)
    }

    @Test func wordsThatSayNothingOfTheFoodStayAndTheFoodGoesOn() {
        let first = { (typed: String) in FoodCompletions.suggest(typed, from: []).first }
        // The pairs said most are everyday ways: what was cut, prepared or in what state.
        #expect(first("chopped on") == "chopped onion" && first("grated pa") == "grated parmesan" && first("mashed ba") == "mashed banana")
        #expect(first("ripe ma") == "ripe mango" && first("leftover pi") == "leftover pizza" && first("warm mi") == "warm milk")
        #expect(first("store bought co") == "store bought cookies" && first("medium rare st") == "medium rare steak")
        // The ones said seldom wait for the word to be typed whole: three letters are a brand
        // or another food first.
        let offered = { (typed: String) in FoodCompletions.suggest(typed, from: []) }
        #expect(!offered("sto").contains("store bought cookies") && offered("store bought").first == "store bought cookies")
        #expect(!offered("me").contains("medium rare steak") && !offered("mel").contains("melted butter"))
        #expect(offered("melted").first == "melted butter" && offered("leftover").first == "leftover pizza")
        #expect(!offered("she").contains("shelled pistachios") && offered("shelled pi") == ["shelled pistachios"])
        // The cuts said often are offered from their first letters, after the foods.
        #expect(offered("di").contains("diced tomatoes") && offered("di").first == "diet coke")
        // Where no way is listed, the food the search found first goes on after the words.
        let cold = Catalogs.usda.search("cold pi", limit: 60)
        #expect(FoodCompletions.suggest("cold pi", from: cold).first == "cold pizza")
        let whole = Catalogs.usda.search("whole av", limit: 60)
        #expect(FoodCompletions.suggest("whole av", from: whole).first == "whole avocado")
        // Cold, hot and whole by the word after them: cold brew and a hot dog are foods.
        #expect(first("hot do") == "hot dog" && first("whole mi") == "whole milk")
        let brew = FoodCompletions.suggest("cold br", from: Catalogs.usda.search("cold br", limit: 60))
        #expect(!brew.contains("cold bread") && !brew.contains("cold broccoli"))
        let hot = Catalogs.usda.search("hot cof", limit: 60)
        #expect(FoodCompletions.suggest("hot cof", from: hot).first == "hot coffee")
    }

    @Test func whatOnlySaysAFoodWasEatenIsNotOfferedBack() {
        let found = ["Rice, white, cooked", "Ribs", "Egg, whole, cooked, fried", "Potato, french fries"].map { food($0) }
        // The food goes on as it would typed alone, without the words around it.
        #expect(FoodCompletions.suggest("a lot of ri", from: found) == FoodCompletions.suggest("ri", from: found))
        #expect(FoodCompletions.suggest("i had 2 eg", from: found) == FoodCompletions.suggest("2 eg", from: found))
        #expect(FoodCompletions.suggest("i had 2 eg", from: found).first == "2 eggs")
        #expect(FoodCompletions.suggest("for breakfast eg", from: found) == FoodCompletions.suggest("eg", from: found))
        // And what's said after it, whole or on its way.
        #expect(FoodCompletions.suggest("fries for lu", from: found) == FoodCompletions.suggest("fries", from: found))
        #expect(FoodCompletions.suggest("fries from mc", from: found) == FoodCompletions.suggest("fries", from: found))
    }

    @Test func theCatalogsResultsComplete() {
        let found = Catalogs.usda.search("chick", limit: 60)
        #expect(FoodCompletions.suggest("chick", from: found).contains("chicken"))
    }

    @Test func aTypoTheSearchCorrectedStillOffersFoods() {
        let found = Catalogs.usda.search("chiken", limit: 60)
        #expect(!found.isEmpty)
        // The word it was taken for, then on from there.
        let phrases = FoodCompletions.suggest("chiken", from: found)
        #expect(phrases.first == "chicken" && phrases.contains("chicken breast"))
    }
}
