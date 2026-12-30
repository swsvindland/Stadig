package dev.svindland.stadig.macro.catalog

import java.util.Locale

/**
 * Where the phone is used, "NO", by its languages in their order: packaged foods sold there come first. A language picked for this app alone
 * can come without a region, and then it's the next one's. Empty when none has one.
 */
fun phoneRegion(locales: List<Locale>): String = locales.map { it.country }.firstOrNull { it.isNotEmpty() }.orEmpty()
