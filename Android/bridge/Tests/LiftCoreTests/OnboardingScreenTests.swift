import BridgeSupport
import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// Onboarding's screen as Swift answers it: where a first request starts, how the answers are normalized, how
    /// what the person types is read in their locale and units, and which step a move reaches. The same calls run
    /// on Android in LiftAppDeviceTest.
    @Suite("Onboarding screen")
    struct OnboardingScreenTests {
        private static let answers = LiftAppTests.answers

        /// The screen for a request, as Kotlin decodes it. `answers` nil is a first request.
        private func screen(
            _ step: String = "welcome", move: Int = 0, answers: OnboardingAnswers? = nil, typed: TypedText? = nil,
            healthAvailable: Bool = false, locale: String = "en-GB", now: Int64 = LiftAppTests.noon
        ) throws -> OnboardingScreen {
            let app = try LiftApp(path: "", inMemory: true)
            let request = OnboardingRequest(
                step: step, move: move, answers: answers, typed: typed, healthAvailable: healthAvailable, localeID: locale)
            let json = try app.onboardingJSON(requestJSON: BridgeJSON.string(request), nowMillis: now, zoneID: "Europe/Oslo")
            return try JSONDecoder().decode(OnboardingScreen.self, from: Data(json.utf8))
        }

        private func typing(_ field: String, _ text: String, locale: String, answers: OnboardingAnswers = answers) throws -> OnboardingScreen {
            try screen("body", answers: answers, typed: TypedText(field: field, text: text), locale: locale)
        }

        @Test func aFirstRequestStartsAtTheWelcome() throws {
            let first = try screen()
            #expect(first.step == "welcome")
            #expect(first.position == 0)
            #expect(first.count == 9)
            #expect(first.canContinue)
            #expect(!first.isLast)
            #expect(!first.reusedProfile)
            #expect(first.answers.goals.isEmpty)
            #expect(try screen(healthAvailable: true).count == 10)
        }

        @Test func aUSLocaleStartsInPounds() throws {
            let us = try screen(locale: "en-US").answers
            #expect(us.weightUnit == "lb")
            #expect(us.lengthUnit == "inch")
            for tag in ["en-GB", "nb-NO"] {
                let other = try screen(locale: tag).answers
                #expect(other.weightUnit == "kg")
                #expect(other.lengthUnit == "cm")
            }
        }

        @Test func goalsHoldTheWayOnUntilOneIsPicked() throws {
            var none = Self.answers
            none.goals = []
            let held = try screen("goals", move: 1, answers: none)
            #expect(held.step == "goals")
            #expect(!held.canContinue)
            var one = Self.answers
            one.goals = ["leaner"]
            let onward = try screen("goals", move: 1, answers: one)
            #expect(onward.step == "focus")
            #expect(onward.canContinue)
        }

        @Test func aMovePastEitherEndStaysPut() throws {
            #expect(try screen("welcome", move: -1, answers: Self.answers).step == "welcome")
            #expect(try screen("ready", move: 1, answers: Self.answers).step == "ready")
            #expect(try screen("ready", move: 1, answers: Self.answers).isLast)
            #expect(try screen("body", move: -1, answers: Self.answers).step == "outside")
            // Health's step is there only where Health is.
            #expect(try screen("phase", move: 1, answers: Self.answers).step == "ready")
            #expect(try screen("phase", move: 1, answers: Self.answers, healthAvailable: true).step == "health")
        }

        @Test func aThirdFocusIsDropped() throws {
            var three = Self.answers
            three.focus = ["glutes", "arms", "calves"]
            let screen = try screen("focus", answers: three)
            #expect(screen.answers.focus == ["glutes", "arms"])
            #expect(screen.focusFull)
            three.focus = ["arms"]
            #expect(try self.screen("focus", answers: three).focusFull == false)
        }

        @Test func eitherDecimalMarkReads() throws {
            let typed = try typing("bodyweight", "80,5", locale: "nb-NO")
            #expect(typed.answers.bodyweightKg == 80.5)
            #expect(typed.shown.bodyweight == 80.5)
            #expect(!typed.typedInvalid)
        }

        @Test func aNumberIsReadWholeInEitherDecimalMark() throws {
            for (locale, text) in [("nb-NO", "80.5"), ("en-US", "80,5"), ("de-DE", "80.5"), ("de-DE", "80,5"), ("en-GB", " 80.5 ")] {
                let typed = try typing("bodyweight", text, locale: locale, answers: Self.answers)
                #expect(typed.answers.bodyweightKg == 80.5, "\(text) in \(locale)")
                #expect(!typed.typedInvalid)
            }
            for text in ["80kg", "80.5kg", "80.5.1", "8,0.5", "1e2", "80 5"] {
                let typed = try typing("bodyweight", text, locale: "en-US")
                #expect(typed.typedInvalid, "\(text)")
                #expect(typed.answers.bodyweightKg == nil)
            }
        }

        @Test func theArabicDecimalMarkAndDigitsRead() throws {
            for text in ["٨٠٫٥", "80٫5"] {
                let typed = try typing("bodyweight", text, locale: "en-US")
                #expect(typed.answers.bodyweightKg == 80.5, "\(text)")
                #expect(!typed.typedInvalid)
            }
        }

        @Test func aTrailingDecimalMarkReadsAsTheWholeNumber() throws {
            // Part-way through typing "80,5": no refusal flashes at "80,".
            for text in ["80,", "80.", "80٫", "٨٠٫"] {
                let typed = try typing("bodyweight", text, locale: "en-US")
                #expect(typed.answers.bodyweightKg == 80, "\(text)")
                #expect(!typed.typedInvalid, "\(text)")
            }
            // A mark alone is no number, and a second mark still refuses.
            for text in [",", ".", "٫", "80,,", "80.,"] {
                let typed = try typing("bodyweight", text, locale: "en-US")
                #expect(typed.typedInvalid, "\(text)")
                #expect(typed.answers.bodyweightKg == nil, "\(text)")
            }
            // A leading mark with digits after it is still a number.
            #expect(TypedNumber.decimal(".5") == 0.5)
        }

        @Test func aYearIsDigitsOnly() throws {
            for text in ["1992abc", "1,80", "1,992", "1992.0", "19 92"] {
                let typed = try typing("birthYear", text, locale: "en-US")
                #expect(typed.typedInvalid, "\(text)")
                #expect(typed.answers.birthYear == nil)
            }
        }

        @Test func aMoveOfMoreThanOneIsRefused() throws {
            for move in [2, -2, Int.min, Int.max] {
                #expect(throws: LiftCoreError.invalidRequest("A move is -1, 0 or 1, not \(move)")) { try screen("goals", move: move) }
            }
        }

        @Test func poundsAreStoredInKilograms() throws {
            var pounds = Self.answers
            pounds.weightUnit = "lb"
            pounds.lengthUnit = "inch"
            let typed = try typing("bodyweight", "176.4", locale: "en-US", answers: pounds)
            let kilograms = try #require(typed.answers.bodyweightKg)
            #expect(abs(kilograms - 80.0) < 0.05)
            #expect(typed.shown.bodyweight == 176.4)
        }

        @Test func inchesAreStoredInCentimetres() throws {
            var inches = Self.answers
            inches.weightUnit = "lb"
            inches.lengthUnit = "inch"
            for (field, text) in [("height", "70.5"), ("waist", "32"), ("shoulders", "46.5")] {
                let typed = try typing(field, text, locale: "en-US", answers: inches)
                let centimetres = try #require([typed.answers.heightCm, typed.answers.waistCm, typed.answers.shouldersCm].compactMap { $0 }.last)
                let shown = try #require([typed.shown.height, typed.shown.waist, typed.shown.shoulders].compactMap { $0 }.last)
                #expect(abs(centimetres - (Double(text) ?? 0) * 2.54) < 0.01)
                #expect(shown == Double(text))
            }
            let height = try typing("height", "70.5", locale: "en-US", answers: inches)
            #expect(height.answers.heightCm.map { abs($0 - 179.07) < 0.01 } == true)
            // The others are left as they were.
            #expect(height.answers.waistCm == nil)
        }

        @Test func unitsChangedAfterTypingKeepTheWeight() throws {
            var pounds = Self.answers
            pounds.bodyweightKg = 80
            pounds.weightUnit = "lb"
            let changed = try screen("body", answers: pounds)
            #expect(changed.answers.bodyweightKg == 80)
            #expect(changed.shown.bodyweight == 176.4)
        }

        @Test func unitsChangedAfterTypingKeepTheHeight() throws {
            var inches = Self.answers
            inches.heightCm = 180
            inches.lengthUnit = "inch"
            let changed = try screen("body", answers: inches)
            #expect(changed.answers.heightCm == 180)
            #expect(changed.shown.height == 70.9)
            #expect(changed.answers.lengthUnit == "inch")
        }

        @Test func aTwoDigitYearIsRefused() throws {
            var born = Self.answers
            born.birthYear = 1990
            let typed = try typing("birthYear", "92", locale: "en-GB", answers: born)
            #expect(typed.answers.birthYear == nil)
            #expect(typed.typedInvalid)
            #expect(typed.birthYears == Bounds(lower: 1926, upper: 2016, step: 1))
            let fine = try typing("birthYear", "1992", locale: "en-GB", answers: born)
            #expect(fine.answers.birthYear == 1992)
            #expect(!fine.typedInvalid)
            // No grouping separator makes a year, and an empty field is a cleared one rather than a refused one.
            #expect(try typing("birthYear", "1,992", locale: "en-US", answers: born).typedInvalid)
            let cleared = try typing("birthYear", "", locale: "en-GB", answers: born)
            #expect(cleared.answers.birthYear == nil)
            #expect(!cleared.typedInvalid)
        }

        @Test func textThatIsNotANumberIsRefusedAndClearsTheField() throws {
            let refused = try typing("bodyweight", "heavy", locale: "en-GB")
            #expect(refused.typedInvalid)
            #expect(refused.answers.bodyweightKg == nil)
            #expect(refused.shown.bodyweight == nil)
            #expect(try typing("bodyweight", "-5", locale: "en-GB").typedInvalid)
            #expect(try typing("bodyweight", "0", locale: "en-GB").typedInvalid)
            // A waist in metres would be left out where the check-in is next read.
            #expect(try typing("waist", "0.9", locale: "en-GB").typedInvalid)
            let cleared = try typing("bodyweight", "  ", locale: "en-GB")
            #expect(!cleared.typedInvalid)
            #expect(cleared.answers.bodyweightKg == nil)
            #expect(throws: LiftCoreError.invalidRequest("Unknown field 'shoeSize'")) { try typing("shoeSize", "44", locale: "en-GB") }
        }

        /// One typed in metres, or that no adult has been, would be left out where the profile is next read.
        @Test func aHeightNobodyHasIsRefused() throws {
            var tall = Self.answers
            tall.heightCm = 180
            for text in ["0", "1.8", "18", "49.9", "300.1", "1800"] {
                let refused = try typing("height", text, locale: "en-GB", answers: tall)
                #expect(refused.typedInvalid && refused.answers.heightCm == nil && refused.shown.height == nil, "\(text)")
            }
            for (text, cm) in [("50", 50.0), ("171.5", 171.5), ("300", 300)] {
                let kept = try typing("height", text, locale: "en-GB", answers: tall)
                #expect(!kept.typedInvalid && kept.answers.heightCm == cm, "\(text)")
            }
            #expect(try screen("body", answers: tall).heights == Bounds(lower: 50, upper: 300, step: 1))
            // In inches, and in answers kept from before.
            (tall.weightUnit, tall.lengthUnit) = ("lb", "inch")
            #expect(try screen("body", answers: tall).heights == Bounds(lower: 20, upper: 118, step: 1))
            #expect(try typing("height", "180", locale: "en-US", answers: tall).typedInvalid)
            #expect(try typing("height", "71", locale: "en-US", answers: tall).answers.heightCm == 180.34)
            tall.heightCm = 1.8
            #expect(try screen("body", answers: tall).answers.heightCm == nil)
        }

        @Test func theSessionLengthIsTheEnginesWords() throws {
            var sixty = Self.answers
            sixty.minutesPerSession = 60
            sixty.goals = ["stronger"]
            let screen = try screen("schedule", answers: sixty)
            #expect(screen.sessionLength == SessionLength.summary(minutes: 60, goals: [.stronger], settings: LiftSettings()))
            #expect(screen.dayOptions == [1, 2, 3, 4, 5, 6])
            #expect(screen.minuteOptions == [30, 45, 60, 75, 90])
        }

        @Test func goalLabelsComeInCardOrder() throws {
            var picked = Self.answers
            picked.goals = ["leaner", "stronger"]
            let screen = try screen("goals", answers: picked)
            #expect(screen.pickedGoalLabels == ["Stronger", "Leaner"])
            #expect(screen.goals.map(\.id) == OutcomeGoal.cardOrder.map(\.rawValue))
            #expect(screen.goals.first?.detail == OutcomeGoal.stronger.detail)
            // Said twice, a goal is held once, in the order it was picked.
            picked.goals = ["leaner", "stronger", "leaner"]
            #expect(try self.screen("goals", answers: picked).answers.goals == ["leaner", "stronger"])
        }

        @Test func theListsAreTheEnginesChoices() throws {
            let screen = try screen("equipment", answers: Self.answers)
            #expect(screen.equipment.map(\.id) == ["fullGym", "homeGym", "hotelGym", "bodyweightOnly"])
            #expect(screen.equipment.first?.detail == EquipmentAccess.fullGym.detail)
            #expect(screen.rooms.map(\.id) == ["sauna", "steamRoom"])
            #expect(screen.focus.count == 8)
            #expect(screen.assessmentWeeks == 4)
            #expect(screen.activityMinutes == Bounds(lower: 15, upper: 240, step: 15))
            #expect(screen.intensity == Bounds(lower: 1, upper: 10, step: 1))
            #expect(screen.newActivity.activity == "bjj")
            #expect(screen.newActivity.weekdays == [2, 4])
        }

        @Test func roomsKeepOnlyTheRecoveryOnes() throws {
            var rooms = Self.answers
            rooms.rooms = ["steamRoom", "bench", "sauna", "sauna"]
            #expect(try screen("equipment", answers: rooms).answers.rooms == ["sauna", "steamRoom"])
        }

        // MARK: Normalizing

        @Test func preferredDaysAreSortedAndHeldOnce() throws {
            var days = Self.answers
            days.preferredDays = [5, 1, 5, 3]
            #expect(try screen("schedule", answers: days).answers.preferredDays == [1, 3, 5])
            days.preferredDays = [8]
            #expect(throws: LiftCoreError.invalidRequest("Unknown weekday 8")) { try screen("schedule", answers: days) }
        }

        @Test func recurringMinutesKeepToTheEditorsRangeAndStep() throws {
            func minutes(_ asked: [Int]) throws -> [Int] {
                var answers = Self.answers
                answers.recurring = asked.map {
                    RecurringAnswer(
                        id: UUID().uuidString, activity: "bjj", weekdays: [2], minutes: $0, intensity: 6, timeOfDay: "evening")
                }
                return try screen("outside", answers: answers).answers.recurring.map(\.minutes)
            }
            #expect(try minutes([62, 7, 300, 60, 240, 15, -20]) == [60, 15, 240, 60, 240, 15, 15])
        }

        @Test func aRecurringAnswerWithNoDaysIsDropped() throws {
            var answers = Self.answers
            let kept = RecurringAnswer(
                id: UUID().uuidString, activity: "yoga", weekdays: [6, 2, 6], minutes: 45, intensity: 99, timeOfDay: "morning")
            let dropped = RecurringAnswer(id: UUID().uuidString, activity: "bjj", weekdays: [], minutes: 60, intensity: 6, timeOfDay: "evening")
            answers.recurring = [dropped, kept]
            let normalized = try screen("outside", answers: answers).answers.recurring
            #expect(normalized.count == 1)
            let one = try #require(normalized.first)
            #expect(one.id == kept.id)
            #expect(one.weekdays == [2, 6])
            #expect(one.intensity == 10)
            #expect(one.minutes == 45)
        }

        @Test func answersAlreadyNormalGoBackAsTheyWere() throws {
            var answers = Self.answers
            answers.goals = ["stronger", "leaner"]
            answers.focus = ["arms", "glutes"]
            answers.preferredDays = [1, 3, 5]
            answers.rooms = ["sauna"]
            answers.waistCm = 84
            answers.shouldersCm = 120
            answers.phase = "cutting"
            answers.recurring = [
                RecurringAnswer(id: UUID().uuidString, activity: "bjj", weekdays: [2, 4], minutes: 60, intensity: 6, timeOfDay: "evening")
            ]
            #expect(try screen("body", answers: answers).answers == answers)
        }

        @Test func aBirthYearOutsideTheRangeIsNotKept() throws {
            var answers = Self.answers
            answers.birthYear = 2024
            #expect(try screen("body", answers: answers).answers.birthYear == nil)
            answers.birthYear = 1930
            #expect(try screen("body", answers: answers).answers.birthYear == 1930)
        }

        @Test func thePlausibleYearsFollowTheDayInTheZone() throws {
            // 2026-12-31 23:30 UTC is already 2027 in Oslo.
            let newYear: Int64 = 1_798_759_800_000
            #expect(try screen(now: newYear).birthYears == Bounds(lower: 1927, upper: 2017, step: 1))
            #expect(try screen(now: LiftAppTests.noon).birthYears == Bounds(lower: 1926, upper: 2016, step: 1))
        }
    }
}
