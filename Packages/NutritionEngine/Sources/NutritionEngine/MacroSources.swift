import SystemCore

/// What Stadig Macro's numbers and advice rest on, by topic: each says what the app does, where
/// that's its own rule of thumb, and the studies or guidelines behind it. A rule that changes
/// changes its words here too.
public enum MacroSources {
    public static let calories = SourceTopic(
        id: "calories", title: "Calories and maintenance",
        summary:
            "Your resting burn comes from your height, weight, age and sex, with the Mifflin–St Jeor equation. What steps and training add is our own estimate. As you log, maintenance is worked out from what you eat against how your weight moves, at 7,700 kcal a kilogram, which is an average and differs between people.",
        citations: [
            Citation(
                "Mifflin et al.", "A new predictive equation for resting energy expenditure in healthy individuals", in: "Am J Clin Nutr", 1990,
                url: "https://doi.org/10.1093/ajcn/51.2.241"),
            Citation(
                "FAO, WHO and UNU", "Human energy requirements", in: "Report of a Joint Expert Consultation",
                url: "https://www.fao.org/4/y5686e/y5686e07.htm"),
            Citation(
                "Hall", "What is the required energy deficit per unit weight loss?", in: "Int J Obes", 2008,
                url: "https://doi.org/10.1038/sj.ijo.0803720"),
        ])

    public static let lossRate = SourceTopic(
        id: "lossRate", title: "How fast to lose weight",
        summary:
            "A cut aims at about 0.5–1% of your weight a week, as the research suggests for keeping muscle. A mini-cut aims at 1.5% for a few weeks: harder than these studies recommend, and not a way to eat for long. How low calories may go is our rule too. Guidelines usually set 1,200–1,500 kcal a day for women and 1,500–1,800 for men.",
        citations: [
            Citation(
                "Garthe et al.",
                "Effect of two different weight-loss rates on body composition and strength and power-related performance in elite athletes",
                in: "Int J Sport Nutr Exerc Metab", 2011, url: "https://doi.org/10.1123/ijsnem.21.2.97"),
            Citation(
                "Helms et al.", "Evidence-based recommendations for natural bodybuilding contest preparation: nutrition and supplementation",
                in: "J Int Soc Sports Nutr", 2014, url: "https://doi.org/10.1186/1550-2783-11-20"),
            Citation(
                "Jensen et al.", "2013 AHA/ACC/TOS guideline for the management of overweight and obesity in adults", in: "Circulation", 2014,
                url: "https://pmc.ncbi.nlm.nih.gov/articles/PMC5819889/"),
        ])

    public static let macros = SourceTopic(
        id: "macros", title: "Protein, fat and carbs",
        summary:
            "Protein is 2 g per kilogram of body weight in a cut, 1.8 g at maintenance and 1.7 g in a gain, worked out from a lower weight if your waist is large for your height. Fat is at least 0.6 g per kilogram or 27% of calories, and carbs are the rest. The exact numbers are ours, chosen from the ranges in these.",
        citations: [
            Citation(
                "Jäger et al.", "International Society of Sports Nutrition Position Stand: protein and exercise", in: "J Int Soc Sports Nutr", 2017,
                url: "https://doi.org/10.1186/s12970-017-0177-8"),
            Citation(
                "Morton et al.",
                "A systematic review, meta-analysis and meta-regression of the effect of protein supplementation on resistance training-induced gains in muscle mass and strength in healthy adults",
                in: "Br J Sports Med", 2018, url: "https://doi.org/10.1136/bjsports-2017-097608"),
        ])

    public static let gaining = SourceTopic(
        id: "gaining", title: "Gaining, and breaks from a diet",
        summary:
            "A lean gain aims at about 0.25% of your weight a week, so more of it is muscle. Maintenance weeks between cuts are there because they make dieting easier: in a trial they eased hunger, but didn't change how much fat or muscle people lost. How long each block runs is our own rule.",
        citations: [
            Citation(
                "Iraki et al.", "Nutrition recommendations for bodybuilders in the off-season: a narrative review", in: "Sports", 2019,
                url: "https://doi.org/10.3390/sports7070154"),
            Citation(
                "Peos et al.",
                "Continuous versus intermittent dieting for fat loss and fat-free mass retention in resistance-trained adults: the ICECAP trial",
                in: "Med Sci Sports Exerc", 2021, url: "https://doi.org/10.1249/MSS.0000000000002636"),
        ])

    public static let waist = SourceTopic(
        id: "waist", title: "Your waist and height",
        summary:
            "Health guidance is to keep your waist under half your height. The plan reads the same ratio to choose what comes first, a cut or a gain. The finer steps it uses, and the finish line of 0.46, are ours.",
        citations: [
            Citation(
                "NICE", "Overweight and obesity management: identifying and assessing overweight, obesity and central adiposity",
                in: "Guideline NG246",
                url:
                    "https://www.nice.org.uk/guidance/ng246/chapter/Identifying-and-assessing-overweight-obesity-and-central-adiposity")
        ])

    public static let scale = SourceTopic(
        id: "scale", title: "Why the scale jumps",
        summary:
            "Stored carbohydrate holds three to four times its weight in water, so the scale moves from day to day without any change in fat. The app follows a smoothed trend and leaves out the first week of a new phase. The smoothing is our own.",
        citations: [
            Citation(
                "Kreitzman et al.",
                "Glycogen storage: illusions of easy weight loss, excessive weight regain, and distortions in estimates of body composition",
                in: "Am J Clin Nutr", 1992, url: "https://doi.org/10.1093/ajcn/56.1.292S")
        ])

    public static let nutrients = SourceTopic(
        id: "nutrients", title: "Vitamins and minerals",
        summary:
            "Daily targets and upper limits are the Dietary Reference Intakes for adults, set by the National Academies for the US and Canada. They differ under 19 and in pregnancy, which the app doesn't adjust for. What each nutrient does comes from the health claims approved in the EU. Calling one low under 70% of its target is our own line.",
        citations: [
            Citation(
                "Health Canada", "Dietary reference intakes tables", in: "canada.ca",
                url: "https://www.canada.ca/en/health-canada/services/food-nutrition/healthy-eating/dietary-reference-intakes/tables.html"),
            Citation(
                "US Departments of Agriculture and Health", "Dietary Guidelines for Americans, 2025–2030", in: "realfood.gov",
                url: "https://www.realfood.gov/documents/DGA.pdf"),
            Citation(
                "European Commission", "Permitted health claims made on foods", in: "Regulation (EU) No 432/2012", 2012,
                url: "https://www.legislation.gov.uk/eur/2012/432/annex"),
            Citation(
                "Reynolds et al.", "Carbohydrate quality and human health: a series of systematic reviews and meta-analyses", in: "Lancet", 2019,
                url: "https://doi.org/10.1016/S0140-6736(18)31809-9"),
        ])

    public static let water = SourceTopic(
        id: "water", title: "Water",
        summary:
            "The starting goal, about 3 litres for men and 2.2 for women, is the recommended total less the fifth that usually comes from food. Heat and exercise raise what you need, so the goal is yours to change.",
        citations: [
            Citation(
                "National Academies", "Dietary Reference Intakes for Water, Potassium, Sodium, Chloride, and Sulfate", in: "National Academies Press",
                2005, url: "https://doi.org/10.17226/10925")
        ])

    public static let caffeine = SourceTopic(
        id: "caffeine", title: "Caffeine",
        summary:
            "The limit starts at 400 mg a day, the amount regulators call safe for most healthy adults; in pregnancy it's 200 mg. The app suggests stopping 8 hours before bed, as a simple rule. Sleep studies found a coffee can need about 9 hours and a large dose 13. The weekly cut-back is our own pace.",
        citations: [
            Citation(
                "US Food and Drug Administration", "Spilling the beans: how much caffeine is too much?", in: "fda.gov",
                url: "https://www.fda.gov/consumers/consumer-updates/spilling-beans-how-much-caffeine-too-much"),
            Citation("European Food Safety Authority", "Caffeine", in: "efsa.europa.eu", url: "https://www.efsa.europa.eu/en/topics/topic/caffeine"),
            Citation(
                "Gardiner et al.", "The effect of caffeine on subsequent sleep: a systematic review and meta-analysis", in: "Sleep Med Rev", 2023,
                url: "https://doi.org/10.1016/j.smrv.2023.101764"),
        ])

    public static let quality = SourceTopic(
        id: "quality", title: "Food quality",
        summary:
            "Foods are grouped by how processed they are. Both trials here were small. The aims, under 20% of calories from ultra-processed food and something fermented most days, are our own.",
        citations: [
            Citation(
                "Hall et al.",
                "Ultra-processed diets cause excess calorie intake and weight gain: an inpatient randomized controlled trial of ad libitum food intake",
                in: "Cell Metab", 2019, url: "https://doi.org/10.1016/j.cmet.2019.05.008"),
            Citation(
                "Wastyk et al.", "Gut-microbiota-targeted diets modulate human immune status", in: "Cell", 2021,
                url: "https://doi.org/10.1016/j.cell.2021.06.019"),
        ])

    public static let mealTiming = SourceTopic(
        id: "mealTiming", title: "Meal timing",
        summary:
            "About 0.4 g of protein per kilogram at a meal, meals 3–5 hours apart, 12 hours overnight and finishing 2 hours before bed are guides, not rules. How much you eat in a day matters more. The hours are ours, informed by these.",
        citations: [
            Citation(
                "Schoenfeld and Aragon",
                "How much protein can the body use in a single meal for muscle-building? Implications for daily protein distribution",
                in: "J Int Soc Sports Nutr", 2018, url: "https://doi.org/10.1186/s12970-018-0215-1"),
            Citation(
                "Koopman et al.",
                "Hypercaloric diets with increased meal frequency, but not meal size, increase intrahepatic triglycerides: a randomized controlled trial",
                in: "Hepatology", 2014, url: "https://doi.org/10.1002/hep.27149"),
            Citation(
                "Vujović et al.",
                "Late isocaloric eating increases hunger, decreases energy expenditure, and modifies metabolic pathways in adults with overweight and obesity",
                in: "Cell Metab", 2022, url: "https://doi.org/10.1016/j.cmet.2022.09.007"),
        ])

    public static let fasting = SourceTopic(
        id: "fasting", title: "Fasting",
        summary:
            "The stages show what typically happens as a fast goes on, and the hours are approximate. Fasting isn't safe for everyone, above all with medicines for diabetes. The lines at one and three days are our own; the one at five follows guidance for people who haven't eaten.",
        citations: [
            Citation(
                "Anton et al.", "Flipping the metabolic switch: understanding and applying the health benefits of fasting", in: "Obesity", 2018,
                url: "https://doi.org/10.1002/oby.22065"),
            Citation(
                "Grajower and Horne", "Clinical management of intermittent fasting in patients with diabetes mellitus", in: "Nutrients", 2019,
                url: "https://doi.org/10.3390/nu11040873"),
            Citation(
                "NICE", "Nutrition support for adults: recommendations", in: "Guideline CG32",
                url: "https://www.nice.org.uk/guidance/cg32/chapter/Recommendations"),
        ])

    public static let cooking = SourceTopic(
        id: "cooking", title: "Cooking ahead",
        summary:
            "Cooked food goes in the fridge within 2 hours and keeps 3–4 days there. Leftovers and poultry are safe at 74 °C (165 °F) all the way through.",
        citations: [
            Citation(
                "US Food and Drug Administration", "Refrigerator and freezer storage chart", in: "fda.gov",
                url: "https://www.fda.gov/media/74435/download"),
            Citation(
                "Centers for Disease Control and Prevention", "Preventing food poisoning", in: "cdc.gov",
                url: "https://www.cdc.gov/food-safety/prevention/index.html"),
        ])

    /// Everything, in the order a person meets it.
    public static let all =
        [
            calories, lossRate, macros, gaining, waist, scale, nutrients, water, caffeine, quality, mealTiming, fasting, cooking,
        ] + SystemSources.shape
}

extension MacroSources {
    /// A page with a Sources link, by the name in the link's identifier ("progress.weight.sources").
    public enum Page: String, CaseIterable, Sendable {
        case onboarding, today, plan, phaseChooser, targets, finishLine, supplements, caffeine, fast, mealPlan
        case progressWeight = "progress.weight"
        case progressQuality = "progress.quality"
        case progressNutrients = "progress.nutrients"
        case progressAllNutrients = "progress.allNutrients"
        case progressMealTiming = "progress.mealTiming"
        case progressShape = "progress.shape"
        case progressShapeScreen = "progress.shapeScreen"

        /// What the page's numbers and advice rest on. Today has what else is tracked among them: `drinks`, `mealTiming`.
        public func topics(drinks: Bool = false, mealTiming: Bool = false) -> [SourceTopic] {
            switch self {
            case .onboarding: [MacroSources.calories, MacroSources.macros]
            case .today:
                [MacroSources.calories, MacroSources.macros, MacroSources.quality, MacroSources.nutrients]
                    + (drinks ? [MacroSources.water, MacroSources.caffeine] : [])
                    + (mealTiming ? [MacroSources.mealTiming, MacroSources.fasting] : [])
            case .plan:
                [MacroSources.calories, MacroSources.lossRate, MacroSources.macros, MacroSources.gaining, MacroSources.waist, MacroSources.scale]
            case .phaseChooser: [MacroSources.lossRate, MacroSources.gaining, MacroSources.waist]
            case .targets: [MacroSources.calories, MacroSources.macros, MacroSources.lossRate]
            case .finishLine: [MacroSources.waist, MacroSources.lossRate]
            case .supplements: [MacroSources.nutrients, MacroSources.caffeine]
            case .caffeine: [MacroSources.caffeine]
            case .fast: [MacroSources.fasting]
            case .mealPlan: [MacroSources.cooking]
            case .progressWeight: [MacroSources.scale, MacroSources.calories, MacroSources.lossRate]
            case .progressQuality: [MacroSources.quality]
            case .progressNutrients, .progressAllNutrients: [MacroSources.nutrients]
            case .progressMealTiming: [MacroSources.mealTiming, MacroSources.fasting]
            case .progressShape, .progressShapeScreen: SystemSources.shape
            }
        }
    }
}
