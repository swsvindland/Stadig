package dev.svindland.stadig.lift.body

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.BasicAlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.CoversThePage
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkSegmented
import dev.svindland.stadig.design.LocalUndoAction
import dev.svindland.stadig.design.MenuItem
import dev.svindland.stadig.design.RoundButton
import dev.svindland.stadig.design.RowsFocus
import dev.svindland.stadig.design.UndoPlace
import dev.svindland.stadig.design.followedBy
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.inTheRowsPlace
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.rememberRowsFocus
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.roomForTheMessage
import dev.svindland.stadig.design.tellsOfEnter
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.dayPatterns
import dev.svindland.stadig.lift.history.opensOnlyAMenu
import dev.svindland.stadig.lift.plan.Caption
import dev.svindland.stadig.lift.plan.PlanColumn
import dev.svindland.stadig.lift.plan.RowName
import dev.svindland.stadig.lift.session.SectionEyebrow
import dev.svindland.stadig.lift.shared.DayText
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.PageState
import dev.svindland.stadig.lift.shared.PhotoView
import dev.svindland.stadig.lift.shared.PhotosScreen
import dev.svindland.stadig.lift.shared.PhotosText
import dev.svindland.stadig.lift.shared.PhotosViewModel
import dev.svindland.stadig.lift.shared.of
import dev.svindland.stadig.lift.today.MAX_CONTENT_WIDTH
import dev.svindland.stadig.lift.today.PageHeading
import dev.svindland.stadig.lift.today.stacksForLargeText
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.lift.shared.R as SharedR

/** What a tap on the photos' page does. */
internal class OnPhotos(
    val back: () -> Unit = {},
    val retry: () -> Unit = {},
    val pose: (String) -> Unit = {},
    val add: () -> Unit = {},
    val delete: (id: String) -> Unit = {},
)

/**
 * The progress photos, for [model]. They're for the person's own comparison, and never leave the app. The phone's own picker shows the
 * pictures there are, so the app asks for no permission and sees the one that's picked and no other.
 */
@Composable
internal fun PhotosPage(
    model: PhotosViewModel,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val state by model.state.collectAsStateWithLifecycle()
    val away by model.away.collectAsStateWithLifecycle()
    val pose by model.pose.collectAsStateWithLifecycle()
    val reading by model.reading.collectAsStateWithLifecycle()
    // The app's, and not the activity's: a picture can still be on its way when the phone has been turned.
    val resolver = LocalContext.current.applicationContext.contentResolver
    val reader = remember(resolver, model) { PhotoReader(resolver, model::size) }
    val picker =
        rememberLauncherForActivityResult(PickVisualMedia()) { picked ->
            model.picked(picked?.let { suspend { reader.read(it) } })
        }
    PhotosContent(
        state,
        away,
        pose,
        isReading = reading > 0,
        remember(model) { Pictures(model::picture) },
        OnPhotos(
            onBack,
            model::retry,
            model::show,
            add = {
                model.picking()
                picker.launch(PickVisualMediaRequest(PickVisualMedia.ImageOnly))
            },
            model::delete,
        ),
        modifier,
    )
}

/** The first and the latest of a pose side by side, and every one of it under them. Adding one stands at the foot, as on Body. */
@Composable
internal fun PhotosContent(
    state: PageState<PhotosScreen>,
    away: Set<String>,
    pose: String,
    isReading: Boolean,
    pictures: Pictures,
    onPhotos: OnPhotos,
    modifier: Modifier = Modifier,
) {
    val shown = remember(state.screen, pose, away) { state.screen?.of(pose, away) }
    val focus = rememberRowsFocus()
    val none = shown?.isEmpty() == true
    Column(
        modifier.fillMaxSize().background(Ink.ground.resolve()).safeDrawingPadding(),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        UndoPlace(Modifier.weight(1f)) {
            // Another photo is under the finger once one goes, comes back or is added.
            val step = pose to shown?.map { it.id }
            PlanColumn("body.photosPage", state, Modifier.ignoringSecondTap(step, fromTheFirst = false)) {
                RoundButton(
                    icon = DesignR.drawable.ic_chevron_left,
                    description = stringResource(R.string.session_back),
                    tag = "body.back",
                    onClick = onPhotos.back,
                )
                PageHeading(stringResource(SharedR.string.body_title), stringResource(SharedR.string.photos_title))
                if (state.problem != null) BodyProblem(onPhotos.retry, words = SharedR.string.photos_problem)
                if (shown == null) return@PlanColumn
                Poses(pose, onPhotos.pose)
                if (none) NoPhotos(pose) else Photos(shown, pose, pictures, focus, onPhotos.delete)
                val room = roomForTheMessage()
                if (room > 0.dp) Spacer(Modifier.height(room))
            }
        }
        // As on Body, it's what there is to do with the last of them gone.
        val add = Modifier.inTheRowsPlace(focus, empty = none)
        if (shown != null) AddPhoto(pose, enabled = !isReading, add, onPhotos.add)
    }
}

@Composable
private fun Poses(
    pose: String,
    onPose: (String) -> Unit,
) = InkSegmented(
    options = PhotosViewModel.POSES.map { it to stringResource(PhotosText.name(it)) },
    selected = pose,
    testTagPrefix = "photos.pose",
    onSelect = onPose,
    groupLabel = stringResource(SharedR.string.photos_pose),
    fitWords = true,
)

@Composable
private fun NoPhotos(pose: String) =
    Column(
        Modifier
            .fillMaxWidth()
            .inkCard()
            .padding(16.dp)
            .testTag("photos.empty")
            .semantics(mergeDescendants = true) {},
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        RowName(stringResource(PhotosText.none(pose)))
        BasicText(
            stringResource(SharedR.string.photos_none_detail),
            style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text2.resolve()),
        )
    }

/** [shown] is oldest first, with at least one in it. */
@Composable
private fun Photos(
    shown: List<PhotoView>,
    pose: String,
    pictures: Pictures,
    focus: RowsFocus,
    onDelete: (id: String) -> Unit,
) {
    if (shown.size > 1) FirstAndLatest(shown.first(), shown.last(), pictures)
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Box(Modifier.padding(horizontal = 4.dp)) {
            SectionEyebrow(stringResource(PhotosText.every(pose)), detail = shown.size.toString())
        }
        val newestFirst = shown.asReversed()
        // Each pose's are looked through from the newest.
        key(pose) {
            val strip = rememberLazyListState()
            // The row keeps the photo that was first where it is, and one that's added would be out of sight before it.
            val newest = newestFirst.first().id
            var seen by rememberSaveable { mutableStateOf(newest) }
            LaunchedEffect(newest) {
                if (newest != seen) strip.scrollToItem(0)
                seen = newest
            }
            LazyRow(
                Modifier.overTheMargins().testTag("photos.strip"),
                state = strip,
                contentPadding = PaddingValues(horizontal = MARGIN),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                items(newestFirst, key = { it.id }) { photo ->
                    InTheStrip(photo, pictures, focus) {
                        focus.leave(photo.id, newestFirst.map { it.id }, across = true)
                        onDelete(photo.id)
                    }
                }
            }
        }
    }
    Caption(stringResource(SharedR.string.photos_note), Modifier.padding(horizontal = 4.dp))
}

@Composable
private fun FirstAndLatest(
    first: PhotoView,
    latest: PhotoView,
    pictures: Pictures,
) {
    val card = Modifier.fillMaxWidth().inkCard().padding(12.dp)
    if (stacksForLargeText()) {
        Column(card, verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Photo(first, pictures, Modifier.testTag("photos.first"), title = SharedR.string.photos_first)
            Photo(latest, pictures, Modifier.testTag("photos.latest"), title = SharedR.string.photos_latest)
        }
    } else {
        Row(card, Arrangement.spacedBy(8.dp)) {
            Photo(first, pictures, Modifier.weight(1f).testTag("photos.first"), title = SharedR.string.photos_first)
            Photo(latest, pictures, Modifier.weight(1f).testTag("photos.latest"), title = SharedR.string.photos_latest)
        }
    }
}

/** One of every photo, which a long press has a menu for, with Delete. A reader has that as the photo's action. */
@Composable
private fun InTheStrip(
    photo: PhotoView,
    pictures: Pictures,
    focus: RowsFocus,
    onDelete: () -> Unit,
) {
    var menu by remember { mutableStateOf(false) }
    val delete = stringResource(SharedR.string.body_delete)
    val undo = LocalUndoAction.current
    Box {
        Photo(
            photo,
            pictures,
            Modifier
                .followedBy(focus, photo.id)
                .width(if (stacksForLargeText()) LARGE_TEXTS_WIDTH else STRIP_WIDTH)
                .testTag("photos.photo")
                .opensOnlyAMenu { menu = true }
                .semantics {
                    customActions =
                        listOfNotNull(CustomAccessibilityAction(delete) { true.also { onDelete() } }, undo())
                },
        )
        if (menu) CoversThePage()
        DropdownMenu(expanded = menu, onDismissRequest = { menu = false }, Modifier.tellsOfEnter()) {
            MenuItem(SharedR.string.body_delete, "photos.menu.delete", destructive = true) {
                menu = false
                onDelete()
            }
        }
    }
}

/** A photo with its day under it, and what it is ([title]) before the day when it says. */
@Composable
private fun Photo(
    photo: PhotoView,
    pictures: Pictures,
    modifier: Modifier = Modifier,
    title: Int? = null,
) {
    val patterns = dayPatterns()
    val locale = textLocale()
    Column(modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Picture(
            photo.id,
            stringResource(SharedR.string.photos_spoken, DayText.day(photo.day, patterns, locale)),
            pictures,
            // All of one shape, a phone's portrait: a page of them stays as it is while they're drawn.
            Modifier.widthIn(max = PICTURE_WIDTH).fillMaxWidth().aspectRatio(PORTRAIT),
        )
        FlowRow(
            horizontalArrangement = Arrangement.spacedBy(4.dp),
            itemVerticalAlignment = Alignment.CenterVertically,
        ) {
            if (title != null) Eyebrow(stringResource(title))
            Caption(DayText.date(photo.day, patterns, locale))
        }
    }
}

/** The photo's picture, over the whole of its place, or a plain grey until it's drawn. */
@Composable
private fun Picture(
    id: String,
    spoken: String,
    pictures: Pictures,
    modifier: Modifier = Modifier,
) {
    var size by remember { mutableStateOf(IntSize.Zero) }
    var picture by remember(id, size) { mutableStateOf(pictures.drawn(id, size)) }
    LaunchedEffect(id, size) {
        if (picture == null && size != IntSize.Zero) picture = pictures.draw(id, size)
    }
    Box(
        modifier
            .clip(RoundedCornerShape(12.dp))
            .background(Ink.raised.resolve())
            .onSizeChanged { size = it }
            .semantics { contentDescription = spoken },
    ) {
        picture?.let {
            Image(it, contentDescription = null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
        }
    }
}

/** The page's one action: a photo of the pose that's shown. It waits while one that was picked is read. */
@Composable
private fun AddPhoto(
    pose: String,
    enabled: Boolean,
    modifier: Modifier = Modifier,
    onAdd: () -> Unit,
) {
    var opened by remember { mutableIntStateOf(0) }
    Box(Modifier.widthIn(max = MAX_CONTENT_WIDTH).padding(horizontal = 16.dp, vertical = 8.dp)) {
        InkButton(
            stringResource(PhotosText.add(pose)),
            enabled = enabled,
            testTag = "body.addPhoto",
            onClick = {
                opened += 1
                onAdd()
            },
            // The picker takes a moment to come up, and the second tap of two would open another over it.
            modifier = modifier.ignoringSecondTap(opened, fromTheFirst = false),
            description = stringResource(SharedR.string.photos_add_spoken),
            icon = DesignR.drawable.ic_plus,
        )
    }
}

/** iOS's alert for a picture that couldn't be read, over whatever page is up by then: one from the cloud can take a while. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun PhotoNotAdded(model: LiftAppModel) {
    val unread by model.photoUnread.collectAsStateWithLifecycle()
    if (!unread) return
    CoversThePage()
    BasicAlertDialog(onDismissRequest = model::photoUnreadSeen) {
        Column(
            Modifier
                .clip(RoundedCornerShape(28.dp))
                .background(Ink.surface.resolve())
                .testTag("photos.unread")
                .padding(start = 24.dp, top = 20.dp, end = 12.dp, bottom = 8.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            BasicText(
                stringResource(SharedR.string.photos_unread_title),
                Modifier.padding(end = 12.dp).semantics { heading() },
                style = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
            )
            BasicText(
                stringResource(SharedR.string.photos_unread),
                Modifier.padding(end = 12.dp),
                style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text2.resolve()),
            )
            TextButton(model::photoUnreadSeen, Modifier.align(Alignment.End).testTag("photos.unread.ok")) {
                Text(stringResource(R.string.picker_ok))
            }
        }
    }
}

private val MARGIN = 16.dp

/** As wide as the page and its margins, for a row that's looked through to the edges of the screen. */
private fun Modifier.overTheMargins(): Modifier =
    layout { measurable, constraints ->
        val margin = MARGIN.roundToPx()
        val wide = constraints.maxWidth + 2 * margin
        val placeable = measurable.measure(constraints.copy(minWidth = wide, maxWidth = wide))
        layout(constraints.maxWidth, placeable.height) { placeable.place(-margin, 0) }
    }

private val STRIP_WIDTH = 90.dp

/** Where the text is large a day has no room under the narrow one. */
private val LARGE_TEXTS_WIDTH = 140.dp

/** iOS's tallest, 240, in this shape. */
private val PICTURE_WIDTH = 180.dp
private const val PORTRAIT = 3f / 4f
