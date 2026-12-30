import Foundation

extension Mesocycle {
    /// The block with a slot as it was before `swapping`, its reason too: swapping the other way would say "You swapped this in for …".
    /// `slot` is the one from before, and `exerciseID` what took its place. Nil once it holds anything else, which is somebody's later
    /// choice, or when the day or the slot isn't there: so a second time does nothing.
    public func puttingBack(_ slot: SlotPlan, day dayID: UUID, takingOut exerciseID: String) -> Mesocycle? {
        guard let d = days.firstIndex(where: { $0.id == dayID }) else { return nil }
        var m = self
        for b in m.days[d].blocks.indices {
            guard let s = m.days[d].blocks[b].slots.firstIndex(where: { $0.id == slot.id }) else { continue }
            guard m.days[d].blocks[b].slots[s].exerciseID == exerciseID, slot.exerciseID != exerciseID else { return nil }
            m.days[d].blocks[b].slots[s].exerciseID = slot.exerciseID
            m.days[d].blocks[b].slots[s].reason = slot.reason
            return m
        }
        return nil
    }
}
