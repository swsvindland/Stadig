package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale

/**
 * The sentences onboarding's screens assemble from facts Swift decides, in iOS's words (OnboardingView.swift): the
 * facts are labels Swift sent and how many were picked, so there is nothing to calculate here, only words to put in
 * order.
 */
object OnboardingText {
    /**
     * "Stronger and leaner." and " Your plan will balance both.", as iOS's goalsSummary: the first is the names (the
     * first as Swift labels it, the rest in lower case), the second what the plan will do with them, led by the space
     * that joins them. Null with none picked.
     */
    fun goalsSummary(
        labels: List<String>,
        strings: Strings,
        locale: Locale,
    ): Pair<String, String>? {
        val first = labels.firstOrNull() ?: return null
        val rest = labels.drop(1).map { it.lowercase(locale) }
        val names =
            if (rest.isEmpty()) {
                first
            } else {
                val lead =
                    (listOf(first) + rest.dropLast(1)).reduce {
                        all,
                        next,
                        ->
                        strings.get(R.string.onboarding_names_comma, all, next)
                    }
                strings.get(R.string.onboarding_names_and, lead, rest.last())
            }
        val plan =
            when (labels.size) {
                1 -> R.string.onboarding_plan_one
                2 -> R.string.onboarding_plan_two
                else -> R.string.onboarding_plan_many
            }
        return strings.get(R.string.onboarding_goals_lead, names) to " " + strings.get(plan)
    }

    /** iOS's `identifierSuffix`: a raw value with its first letter capitalised, for a test tag ("fullGym" is "FullGym"). */
    fun identifierSuffix(raw: String): String = raw.replaceFirstChar { it.uppercase() }
}
