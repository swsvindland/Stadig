// Apart from the assistant, which is built only where Apple's models are: any other model's reading is held to the same rule.
extension PlanRequests {
    /// The word rules' reading, with the model's for the foods and flavours the request names
    /// (`named`): where the two disagree, leaving it out wins, so "anything but chicken" is no
    /// chicken. Nothing the request doesn't name, since the model lists the whole menu or an
    /// allergy from nothing ("high protein" read as no rice, no pasta, no gluten), and no diet,
    /// cost or time, which the word rules read. Nothing stays wanted that the merged avoid list or
    /// diet rules out, so "no fish" can't also read as "more cod".
    static func merge(_ model: PlanChange, words: PlanChange, named: Set<String>) -> PlanChange {
        var change = words
        change.avoid.formUnion(model.avoid.intersection(named))
        change.want = PlanRequests.remaining(
            words.want.union(model.want.intersection(named)), avoiding: change.avoid, diet: change.diet)
        return change
    }
}
