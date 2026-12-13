import SystemCore

/// How long sessions run, and what one of a given length holds besides its lifts. The length a
/// person sets is the longest a session can run, not a time to fill. Thirty minutes is the lifts
/// alone: no cardio, in the session or as a quest for later, and nothing offered after. Forty-five adds
/// cardio's slice (`ProgramGenerator.cardioWindow`). From an hour, mobility and the sauna or steam
/// room are offered after the session's time. Someone More mobile at 45 minutes has the mobility
/// block kept inside the time instead (`Builder.fitTime`), so it's offered to them there too.
/// The lengths on offer are 30, 45, 60, 75 and 90; "Short on time?" and a life mode's cap can make
/// any other, which falls in the band below it.
public enum SessionLength {
    /// What a session aims for when `ceiling` is the longest the person can train: an hour, or less
    /// when that's all they have. Sessions don't stretch to fill a long ceiling; only the weeks a
    /// block builds to run past the hour (`Builder.fitTime`), and sets earned by the weekly questions
    /// may use the time too (`SessionPlanner.plan`).
    public static let hour = 60

    public static func aim(ceiling: Int) -> Int { min(ceiling, hour) }

    /// Cardio has a slice of the session's time; under this it has none, and no quest stands in for it.
    public static func hasCardio(minutes: Int) -> Bool { minutes > 35 }

    /// "Short on time?" and the shorter sessions on offer: [30, 45, 60, 75] under the block's own
    /// length, and the one picked, so a 45-minute block isn't offered 60.
    public static func shortOnTime(budget: Int, picked: Int?) -> [Int] {
        [30, 45, 60, 75].filter { $0 < budget || $0 == picked }
    }

    /// The sauna or steam room after the session, where the gym has one.
    public static func offersHeat(minutes: Int) -> Bool { minutes >= 60 }

    /// The mobility block: after the session from an hour, or inside it for someone More mobile with
    /// time for cardio. Whether mobility after training is on at all is the setting's
    /// (`LiftSettings.offersMobility(minutes:goals:)`).
    public static func offersMobility(minutes: Int, goals: [OutcomeGoal]) -> Bool {
        minutes >= 60 || (goals.contains(.moreMobile) && hasCardio(minutes: minutes))
    }
}

extension SessionLength {
    /// What a session of `minutes` holds, in the order it runs, under setup's and Settings' length:
    /// the most a session can run, the hour it aims for past that, cardio's slice (the top of its
    /// window: a short session tops the lifts up first, so cardio can get less) and what's offered after.
    /// `settings` leaves out cardio and mobility when they're turned off; setup has the defaults.
    public static func summary(minutes: Int, goals: [OutcomeGoal], settings: LiftSettings = LiftSettings()) -> String {
        guard hasCardio(minutes: minutes) else {
            return "The lifts alone: two big lifts, with a mobility drill in their rests."
        }
        let cardio = settings.includeConditioning ? ProgramGenerator.cardioWindow(minutes: minutes, raised: goals.contains(.fitter))?.upperBound : nil
        let aim = aim(ceiling: minutes)
        let inside = aim == hour ? "the hour" : "the \(aim) minutes"
        // Someone more mobile has the mobility block inside the time (`Builder.fitTime`), not after it.
        let mobilityInside = goals.contains(.moreMobile) && settings.offersMobility
        let session =
            switch (cardio, mobilityInside) {
            case (let cardio?, true): "Lifts, up to \(cardio) minutes of cardio, then mobility, all inside \(inside)."
            case (let cardio?, false): "Lifts, then up to \(cardio) minutes of cardio."
            case (nil, true): "Lifts, then mobility, all inside \(inside)."
            case (nil, false): "The lifts alone."
            }
        let after =
            !offersHeat(minutes: minutes)
            ? ""
            : settings.offersMobility && !mobilityInside
                ? " Mobility, and a sauna if your gym has one, are offered after."
                : " A sauna, if your gym has one, is offered after."
        let longer = minutes > aim ? "Sessions aim for about an hour, running up to \(minutes) minutes as a block builds. " : ""
        return longer + session + after
    }
}

extension PlannedDay {
    /// This day as a session of `minutes` runs it, and as everything showing it shows it: in session
    /// order, with the mobility block only where the setting and the length offer it, and no quest
    /// for cardio a session that short has no time for (a day stored before that rule kept one).
    public func inSessionOrder(minutes: Int, settings: LiftSettings, goals: [OutcomeGoal]) -> PlannedDay {
        var day = inSessionOrder(offeringMobility: settings.offersMobility(minutes: minutes, goals: goals))
        if !SessionLength.hasCardio(minutes: minutes) { day.overflow.removeAll { $0.kind == .conditioning } }
        return day
    }
}

extension LiftSettings {
    /// Whether a session of `minutes` offers the mobility block: mobility after training on, and a
    /// session long enough to hold it (`SessionLength`). `PlannedDay.inSessionOrder(minutes:settings:goals:)`
    /// asks it for the session plan and everything showing a stored day.
    public func offersMobility(minutes: Int, goals: [OutcomeGoal]) -> Bool {
        offersMobility && SessionLength.offersMobility(minutes: minutes, goals: goals)
    }
}
