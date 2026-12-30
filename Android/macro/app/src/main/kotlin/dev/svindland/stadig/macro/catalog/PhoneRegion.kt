package dev.svindland.stadig.macro.catalog

import android.os.LocaleList
import java.util.Locale

/**
 * Where the phone is used, "NO": packaged foods sold there come first. It's by the person's languages in the order they put them in, which is
 * only here. A configuration's list, and [Locale.getDefault], begin with the first of them that Android has words in: for Nynorsk with
 * American English behind it that would be the US.
 */
fun phoneRegion(): String = LocaleList.getDefault().let { all -> phoneRegion(List(all.size(), all::get)) }

/**
 * The first country there is in [languages]. A language picked for this app alone can come without a region, and then it's the next one's.
 * Empty when none has one.
 */
fun phoneRegion(languages: List<Locale>): String =
    languages
        .map { it.country }
        .firstOrNull { it.isNotEmpty() }
        .orEmpty()
