import SystemCore
import Testing

@testable import LiftEngine

/// What a settings screen's edits do to a record that changed meanwhile.
@Suite("Settings edits")
struct SettingsEditsTests {
    /// The profile as a page opened with it.
    private let opened = SharedProfile(
        goals: [.stronger], schedule: TrainingSchedule(daysPerWeek: 4, minutesPerSession: 60, preferredDays: [.monday]), experience: .intermediate,
        recurring: [RecurringActivity(activity: .bjj, weekdays: [.tuesday], minutes: 60)], sex: .male, birthYear: 1990, heightCm: 180,
        units: UnitPreference(weight: .kg, length: .cm), createdBy: .liftTrack)

    /// A field a settings screen has, changed: `here` as an edit makes it, `there` as it synced in.
    private struct Field {
        var name: String
        var here: (inout SharedProfile) -> Void
        var there: (inout SharedProfile) -> Void
    }

    /// A unit has two values, so when it's changed on both sides it's the same change.
    private let fields = [
        Field(name: "goals", here: { $0.goals = [.stronger, .fitter] }, there: { $0.goals = [.leaner] }),
        Field(name: "days a week", here: { $0.schedule.daysPerWeek = 3 }, there: { $0.schedule.daysPerWeek = 5 }),
        Field(name: "minutes", here: { $0.schedule.minutesPerSession = 45 }, there: { $0.schedule.minutesPerSession = 90 }),
        Field(name: "preferred days", here: { $0.schedule.preferredDays = [.friday] }, there: { $0.schedule.preferredDays = [.sunday] }),
        Field(name: "experience", here: { $0.experience = .novice }, there: { $0.experience = .experienced }),
        Field(name: "outside", here: { $0.recurring = [] }, there: { $0.recurring[0].minutes = 90 }),
        Field(name: "standards", here: { $0.sex = .unspecified }, there: { $0.sex = .female }),
        Field(name: "birth year", here: { $0.birthYear = 1991 }, there: { $0.birthYear = 1980 }),
        Field(name: "height", here: { $0.heightCm = 181 }, there: { $0.heightCm = 165 }),
        Field(name: "weight unit", here: { $0.units.weight = .lb }, there: { $0.units.weight = .lb }),
        Field(name: "length unit", here: { $0.units.length = .inch }, there: { $0.units.length = .inch }),
    ]

    /// Not covered, on purpose: a birth year half typed is no year to the page's field (`BirthYearField`), so it arrives here
    /// as one taken away and the stored year goes. That's a known fault of the field, not something this rule is there to do.
    @Test func onlyWhatChangedIsTaken() {
        for (index, field) in fields.enumerated() {
            var latest = opened
            for other in fields.indices where other != index { fields[other].there(&latest) }
            var edited = opened
            field.here(&edited)
            #expect(edited != opened, "\(field.name)")
            var expected = latest
            field.here(&expected)
            #expect(latest.applying(edited, from: opened) == expected, "\(field.name), over a profile that changed in all the others")
            // Changed in both places, the one here wins: it's the later.
            field.there(&latest)
            #expect(latest.applying(edited, from: opened) == expected, "\(field.name), over one that changed in it too")
        }
    }

    /// A field added to the profile lands in neither list, and this fails until someone says which it is: one a settings page
    /// edits is taken by `applying` and gets its place in `fields` above, or a change to it would be lost on the way out.
    @Test func everyFieldIsTakenOrNotAPages() {
        func labels(_ value: Any) -> Set<String> { Set(Mirror(reflecting: value).children.compactMap(\.label)) }
        let taken: Set = ["goals", "schedule", "experience", "recurring", "sex", "birthYear", "heightCm", "units"]
        let notAPages: Set = ["equipment", "createdBy", "createdAt", "updatedAt"]
        #expect(labels(opened) == taken.union(notAPages))
        #expect(labels(opened.schedule) == ["daysPerWeek", "minutesPerSession", "preferredDays"], "each taken by itself")
        #expect(labels(opened.units) == ["weight", "length"], "each taken by itself")
    }

    @Test func theOutsideActivitiesGoAsOneList() {
        let yoga = RecurringActivity(activity: .yoga, weekdays: [.saturday], minutes: 30)
        let run = RecurringActivity(activity: .running, weekdays: [.sunday], minutes: 40)
        var latest = opened
        latest.recurring.append(run)
        var edited = opened
        edited.recurring.append(yoga)
        #expect(latest.applying(edited, from: opened).recurring == edited.recurring, "the list as it was left here, without the run added elsewhere")
    }

    @Test func whatNobodyTouchedStays() {
        var latest = opened
        for field in fields { field.there(&latest) }
        latest.equipment = .homeGym
        latest.updatedAt = opened.updatedAt.addingTimeInterval(60)
        #expect(latest.applying(opened, from: opened) == latest)
        // What no settings screen has isn't taken, whatever the copy says of it.
        var edited = opened
        edited.equipment = .hotelGym
        edited.updatedAt = opened.updatedAt.addingTimeInterval(120)
        #expect(latest.applying(edited, from: opened) == latest)
    }

    @Test func aCopyCatchesUpUntilSomethingWaits() {
        var copy = EditedCopy(1)
        #expect(!copy.isPending)
        copy.catchUp(to: 2)
        #expect(copy.value == 2 && copy.original == 2)
        copy.catchUp(to: nil)
        #expect(copy.value == 2 && copy.original == 2, "a record that isn't there yet takes nothing away")
        copy.value = 5
        #expect(copy.isPending)
        copy.catchUp(to: 3)
        #expect(copy.value == 5 && copy.original == 2, "the copy it was changed from stays, for the merge")
        copy.value = 2
        copy.catchUp(to: 3)
        #expect(copy.value == 3 && copy.original == 3, "changed back, nothing waits")
    }

    @Test func aCopyMadeOfTwoHalvesIsPending() {
        var copy = EditedCopy(value: 5, original: 2)
        #expect(copy.isPending && copy.value == 5 && copy.original == 2)
        copy.catchUp(to: 3)
        #expect(copy.value == 5 && copy.original == 2)
        #expect(EditedCopy(value: 2, original: 2) == EditedCopy(2), "with nothing changed it's a fresh copy")
        // It crosses to another actor when its record can: this line compiles only then.
        let crossing: any Sendable = copy
        #expect(crossing as? EditedCopy<Int> == copy)
    }

    /// Android's page is made again after the system ended the app, from what it held before its save was in.
    @Test func aCopyStartsAgainFromTheRecordThatHasItsChanges() {
        for field in fields {
            var held = EditedCopy(opened)
            field.here(&held.value)
            var saved = held.value
            saved.updatedAt = opened.updatedAt.addingTimeInterval(60)
            var again = held
            again.catchUp(to: saved, applying: saved.applying(_:from:))
            #expect(again == EditedCopy(saved), "\(field.name)")
            // Taken back, it's a change.
            again.value = opened
            #expect(again.isPending && saved.applying(again.value, from: again.original) != saved, "\(field.name)")
            // One that isn't in there keeps the copy as it was.
            again = held
            again.catchUp(to: opened, applying: opened.applying(_:from:))
            #expect(again == held, "\(field.name)")
        }
    }

    @Test func aSavedCopyStartsAgain() {
        var copy = EditedCopy(value: 5, original: 2)
        // What was saved, which can have more in it than what was changed here.
        copy.saved(7)
        #expect(copy.value == 7 && copy.original == 7 && !copy.isPending)
        copy.catchUp(to: 8)
        #expect(copy.value == 8)
    }

    @Test func proportionsFollowTheStandardsUntilChosen() {
        var settings = LiftSettings()
        for sex in BiologicalSex.allCases { #expect(settings.shownProportions(for: sex) == .standard(for: sex), "\(sex)") }
        #expect(settings.shownProportions(for: .male) != settings.shownProportions(for: .female))
        for chosen in ProportionTargets.allCases {
            settings.proportionTargets = chosen
            for sex in BiologicalSex.allCases { #expect(settings.shownProportions(for: sex) == chosen, "\(chosen), \(sex)") }
        }
    }
}
