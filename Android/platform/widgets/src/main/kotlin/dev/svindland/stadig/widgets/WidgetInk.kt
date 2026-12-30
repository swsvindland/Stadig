package dev.svindland.stadig.widgets

import androidx.glance.color.ColorProvider
import androidx.glance.unit.ColorProvider
import dev.svindland.stadig.design.InkColor

/**
 * This colour by day and by night, for the home screen to pick between: it draws the widget, and goes on doing so when the phone turns dark
 * with the app closed. Android's contrast setting doesn't reach it there.
 */
fun InkColor.forAWidget(): ColorProvider =
    ColorProvider(
        day = at(dark = false, increased = false),
        night = at(dark = true, increased = false),
    )
