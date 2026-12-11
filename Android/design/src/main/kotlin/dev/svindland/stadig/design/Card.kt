package dev.svindland.stadig.design

import androidx.compose.foundation.background
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.unit.dp

/** A card on the ink ground: the card fill with 22.dp corners (iOS's `inkCard`, minus its padding). */
fun Modifier.inkCard(): Modifier =
    composed {
        background(Ink.surface.resolve(), RoundedCornerShape(22.dp))
    }
