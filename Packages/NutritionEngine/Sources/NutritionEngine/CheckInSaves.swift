import Foundation
import SystemCore

/// Check-ins to save and to delete, and the day whose check-in the person has now seen to.
public struct CheckInSaves: Hashable, Sendable {
    /// In the order to save them.
    public var saves: [CheckIn]
    /// The ids of the check-ins each of `saves` replaces: others made on its day.
    public var deletes: [UUID]
    /// For `MacroSettings.checkInPutAway`; nil when nothing was seen to.
    public var putAway: Day?

    /// Saves a check-in made with its day's id, so it replaces one made that day rather than sitting
    /// beside it (on another device too); earlier versions gave each a random id, and those go. The
    /// week's answers and tape are the week's, not the targets': they stay, on a copy saved later
    /// than the one it replaces so it wins on every device.
    public static func forItsDay(_ checkIn: CheckIn, stored: [CheckIn]) -> CheckInSaves {
        var checkIn = checkIn
        let sameDay = stored.filter { $0.day == checkIn.day }
        if let replaced = sameDay.max(by: { $0.updatedAt < $1.updatedAt }) {
            checkIn.answers = checkIn.answers ?? replaced.answers
            checkIn.waist = checkIn.waist ?? replaced.waist
            checkIn.updatedAt = max(checkIn.updatedAt, replaced.updatedAt.addingTimeInterval(0.001))
        }
        return CheckInSaves(saves: [checkIn], deletes: sameDay.map(\.id).filter { $0 != checkIn.id })
    }

    /// The person's own targets, or going back to the plan's: a check-in for today, in place of any
    /// made today (`forItsDay`), and next week's when it's made.
    public static func own(_ checkIn: CheckIn, stored: [CheckIn], today: Day) -> CheckInSaves {
        var all = forItsDay(checkIn, stored: stored)
        // On a Sunday next week's check-in is already made, dated Monday: it follows, keeping their
        // numbers as theirs or going back to the plan's (`OwnTargets.carried`).
        if let next = stored.filter({ $0.day == checkIn.day.adding(days: 1) }).max(by: { $0.updatedAt < $1.updatedAt }),
            let carried = OwnTargets.carried(next, after: checkIn)
        {
            let follows = forItsDay(carried, stored: stored)
            all.saves += follows.saves
            all.deletes += follows.deletes
        }
        // Setting their own targets, or going back, the person has seen to the week's check-in: on a
        // Monday this one takes its place, on a Sunday next week's follows, and Today has nothing
        // more to say about it.
        all.putAway = weekCheckInDay(all.over(stored), today: today)
        return all
    }

    /// The check-ins as the store has them once these are saved.
    func over(_ stored: [CheckIn]) -> [CheckIn] {
        let gone = Set(deletes + saves.map(\.id))
        return stored.filter { !gone.contains($0.id) } + saves
    }

    /// The day of the week's check-in among those in the store, to put away once the person has seen
    /// to it: the newest (`CheckIns.newest`), next week's from the Sunday it's made; today without one.
    static func weekCheckInDay(_ stored: [CheckIn], today: Day) -> Day {
        CheckIns.newest(MacroReading.checkIns(stored), today: today)?.day ?? today
    }
}
