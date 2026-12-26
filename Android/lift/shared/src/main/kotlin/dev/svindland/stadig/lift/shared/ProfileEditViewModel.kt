package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.SheetCalls
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.launch

/** The two of Settings' pages that edit the profile. Each has its own copy of it. */
enum class ProfilePage { ABOUT_YOU, OUTSIDE }

/** What goes back and forth of one: both halves of its copy, and what's typed, as it is. */
data class ProfileEdit(
    val original: ProfileDraft,
    val draft: ProfileDraft,
    val typing: ProfileTyping,
)

/** Nothing's in a field but what the profile has. */
internal val NOTHING_TYPED = ProfileTyping(birthYear = null, height = null, heightUnit = null)

internal typealias EditedProfile = EditedPage<ProfileEditRequest, ProfileEdit, ProfileEditScreen, Nothing>

internal fun LiftAppModel.profileCalls(page: ProfilePage) =
    SheetCalls(
        ask = ::profileEdit,
        draft = { screen: ProfileEditScreen -> ProfileEdit(screen.original, screen.draft, screen.typing) },
        with = { screen, edit -> screen.copy(original = edit.original, draft = edit.draft, typing = edit.typing) },
        done = { it.done != null },
        show = { edit: ProfileEdit -> edit.request(save = false) },
        about = { page },
        // What's typed and refused is nothing to save.
        pending = { it.draft != it.original },
    )

/** The unit the height is shown in: the one it was typed in, or that Swift said it in, until Swift has made it the one that's picked. */
val ProfileEditScreen.heightUnit: String get() = typing.heightUnit?.takeIf { typing.height != null } ?: shownUnit

internal fun ProfileEdit.request(save: Boolean) = ProfileEditRequest(save, original, draft, typing)

/** About you, or Outside the gym: what's changed there is saved as the page is left ([leave]), over whatever the profile is by then. */
class ProfileEditViewModel(
    model: LiftAppModel,
    page: ProfilePage,
    private val handle: SavedStateHandle,
) : ViewModel() {
    private val page = model.profilePage(page)
    val state: StateFlow<EditedState<ProfileEditScreen, Nothing>> = this.page.state

    init {
        this.page.open(handle[KEPT_KEY])
        // Changed elsewhere, or another day: a page with nothing of its own on it catches up.
        viewModelScope.launch { model.marks.drop(1).collect { this@ProfileEditViewModel.page.editor?.ask() } }
        viewModelScope.launch { state.collect { handle[KEPT_KEY] = this@ProfileEditViewModel.page.keepsake() } }
    }

    fun change(edit: (ProfileDraft) -> ProfileDraft) {
        page.editor?.change({ it.copy(draft = edit(it.draft)) }) { it.request(save = false) }
    }

    /** What's in the birth year's field, as typed. */
    fun typeBirthYear(text: String) = type("birthYear") { it.typing.copy(birthYear = text) }

    /** The same of the height's, in the unit that's shown as it's typed: another can have come by the time it's sent. */
    fun typeHeight(text: String) {
        val unit =
            state.value.sheet.screen
                ?.heightUnit
        type("height") { it.typing.copy(height = text, heightUnit = unit) }
    }

    private fun type(
        field: String,
        typed: (ProfileEdit) -> ProfileTyping,
    ) {
        page.editor?.change({ it.copy(typing = typed(it)) }, replaces = field) { it.request(save = false) }
    }

    /** The app is left with the page open: it may be ended there. */
    fun leave() = page.keep()

    override fun onCleared() = page.close()

    private companion object {
        const val KEPT_KEY = "profileEdit"
    }
}
