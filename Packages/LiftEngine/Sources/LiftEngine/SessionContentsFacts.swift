import ExerciseLibrary
import Foundation
import SystemCore

/// What's in today's session, which a wide window's Today lists under its card: each lift, then what's
/// offered after the hour, then the rest by its blocks. Which rows there are, before any words.
public struct SessionContentsFacts: Equatable, Sendable {
    /// A main lift or an accessory. Its line is `ItemLine.planned`.
    public struct Lift: Equatable, Sendable, Identifiable {
        public var item: PlannedItem
        public var exercise: Exercise

        public var id: UUID { item.id }
        public var block: SessionBlockKind { item.block }
        public var firstSet: SetPrescription? { item.workSets.first }
        /// One of its sets is rest-pause or a drop set, which its line says. Fast sets don't count here, though `ItemLine`'s `styled`
        /// has the words of either.
        public var styled: Bool { item.workSets.contains { $0.style != nil } }
    }

    /// The sauna or steam room the session ends with.
    public struct Heat: Equatable, Sendable, Identifiable {
        public var id: UUID
        public var exercise: Exercise
        public var minutes: Int?
    }

    /// The hour's: without the mobility and the heat, which say their own.
    public var minutes: Int
    /// In the session's order.
    public var lifts: [Lift]
    /// The whole block's, for one row, and nil when it's off: mobility is offered after the hour, not part of
    /// it, and comes before the heat as the session runs them.
    public var mobilityMinutes: Int?
    public var heat: [Heat]
    /// The blocks of everything else, each once, in the order a session has them.
    public var others: [SessionBlockKind]

    public static func of(_ plan: SessionPlan, catalog: ExerciseCatalog) -> SessionContentsFacts {
        let lifts = plan.items.filter { $0.block == .main || $0.block == .accessory }
        let heat = plan.items.filter { $0.block == .recovery }
        let rest = plan.items.filter { $0.block != .main && $0.block != .accessory && !$0.block.isOptionalExtra }
        return SessionContentsFacts(
            minutes: plan.estimatedMinutes, lifts: lifts.map { Lift(item: $0, exercise: catalog.resolve($0.exerciseID)) },
            mobilityMinutes: HeroFacts.mobilityMinutes(plan: plan),
            heat: heat.map { item in Heat(id: item.id, exercise: catalog.resolve(item.exerciseID), minutes: item.seconds.map { $0 / 60 }) },
            others: Set(rest.map(\.block)).sorted())
    }
}
