package dev.svindland.stadig.lift.today

import androidx.annotation.DrawableRes
import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.shared.LifeModeBannerView
import dev.svindland.stadig.lift.shared.TodayText
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.lift.shared.R as SharedR

/** A life mode's mark: what iOS has a symbol for. [kind] is "vacation", "crunch", "injury" or "illness". */
@DrawableRes
private fun markRes(kind: String): Int =
    when (kind) {
        "vacation" -> DesignR.drawable.ic_airplane
        "crunch" -> DesignR.drawable.ic_briefcase
        "injury" -> DesignR.drawable.ic_bandage
        else -> DesignR.drawable.ic_thermometer
    }

/** A mark beside its words, as large as they are: [size] grows with the text. The words say what it is, so a screen reader doesn't. */
@Composable
internal fun Mark(
    icon: Int,
    color: Color,
    size: TextUnit,
    modifier: Modifier = Modifier,
) = Image(
    painterResource(icon),
    contentDescription = null,
    colorFilter = ColorFilter.tint(color),
    modifier = modifier.size(with(LocalDensity.current) { size.toDp() }),
)

/** A life mode in force: what it is and until when, and what it does to the plan. A tap opens its editor ([onOpen]). */
@Composable
internal fun LifeModeBanner(
    banner: LifeModeBannerView,
    onOpen: () -> Unit,
) {
    val strings = strings()
    val locale = textLocale()
    Row(
        Modifier
            .fillMaxWidth()
            .testTag("today.lifeMode")
            .inkCard()
            .clip(RoundedCornerShape(22.dp))
            .clickable(role = Role.Button, onClick = onOpen)
            .padding(16.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Mark(markRes(banner.kind), LocalAccent.current.resolve(), 24.sp)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            BasicText(
                TodayText.bannerTitle(banner, strings, locale),
                style = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
            )
            BasicText(
                TodayText.bannerDetail(banner, strings, locale),
                style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text2.resolve()),
            )
        }
    }
}

/** The first week back after a vacation or an illness. */
@Composable
internal fun ReentryBanner() {
    val ink = Ink.text.resolve()
    Row(
        Modifier
            .fillMaxWidth()
            .testTag("today.reentry")
            .inkCard()
            .padding(16.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Mark(DesignR.drawable.ic_turn_forward, ink, 20.sp)
        BasicText(
            stringResource(SharedR.string.today_reentry),
            modifier = Modifier.weight(1f),
            style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = ink),
        )
    }
}
