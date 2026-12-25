import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import SystemRecords

// Settings, and the pages of it that edit the profile. A setting is saved at the tap, over the settings as they are at that moment. A
// page of the profile is saved on the way out, field by field over the profile as it is then (`SharedProfile.applying`), as on iOS.

extension LiftApp {
    private enum Setting: String { case conditioning, mobility, supersets, setStyles, benchmark, phase, proportions, focus }

    /// Settings, as `BridgeJSON` of a `SettingsScreen`. Asking is as `planJSON` says.
    public func settingsJSON(nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        try restoreLive(moment)
        return BridgeJSON.string(SettingsScreen(try current(moment)))
    }

    /// One setting (a `SettingRequest`), as `BridgeJSON` of the `AppStatus` after it. One that's so already saves nothing, and answers the
    /// status as it is.
    public func settingJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: SettingRequest = try Self.decode(requestJSON)
        let setting: Setting = try Self.named(request.name, "setting")
        try restoreLive(moment)
        let state = try current(moment)
        var settings = state.settings
        switch setting {
        case .conditioning: settings.includeConditioning = try request.isOn()
        // Not when it reads so already: these are nil until they're first changed, and on by that.
        case .mobility: if try request.isOn() != settings.offersMobility { settings.offersMobility.toggle() }
        case .supersets: if try request.isOn() != settings.pairsSupersets { settings.pairsSupersets.toggle() }
        case .setStyles: if try request.isOn() != settings.plansSetStyles { settings.plansSetStyles.toggle() }
        case .benchmark: settings.benchmark = try Self.named(request.choice, "benchmark")
        case .phase:
            settings.selfReportedPhase = nil
            if let choice = request.choice { settings.selfReportedPhase = try Self.named(choice, "phase") }
        case .proportions:
            let targets: ProportionTargets = try Self.named(request.choice, "proportions")
            // The ones shown are those of the person's standards until others are picked, and go on following them.
            if targets != settings.shownProportions(for: state.standards) { settings.proportionTargets = targets }
        case .focus:
            let area: PhysiqueRegion = try Self.named(request.choice, "focus area")
            // One past the limit isn't put in, as quick taps can ask before the rows show as full.
            if try request.isOn() != settings.focus.contains(area) { settings.focus = OnboardingGuide.toggling(area, in: settings.focus) }
        }
        try save(settings, over: state, moment)
        return BridgeJSON.string(status(moment))
    }

    /// One of the profile's pages after a `ProfileEditRequest`, as `BridgeJSON` of a `ProfileEditScreen`. For as long as nothing on it is
    /// changed the page follows the profile, whatever changes that. Once something is, it keeps what it started from, and a save puts only
    /// what was changed onto the profile as it is by then (`EditedCopy`).
    public func profileEditJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: ProfileEditRequest = try Self.decode(requestJSON)
        try restoreLive(moment)
        let state = try current(moment)
        guard let latest = state.profile else { throw .invalidRequest("There's no profile to change") }
        var edit = EditedCopy(latest)
        if let original = request.original, let draft = request.draft {
            edit = EditedCopy(
                value: try draft.profile(over: latest, today: moment.today), original: try original.profile(over: latest, today: moment.today))
        } else if request.original != nil || request.draft != nil {
            throw .invalidRequest("Half a page's copy says nothing of what was changed")
        }
        var typing = request.typing
        let refused = try typing.read(into: &edit, today: moment.today)
        let read = edit.value
        edit.catchUp(to: latest)
        if request.save, edit.isPending {
            var profile = latest.applying(edit.value, from: edit.original)
            // Changed to the same elsewhere meanwhile, or a save that came twice: it's as asked.
            if profile != latest {
                profile.updatedAt = moment.now
                try save([ProfileRecord(profile)])
            }
            edit.saved(profile)
        }
        typing.follow(edit.value, read: read, refused: refused)
        // A save is done with a field refused too, which the answer says. And nothing is read of the store once it's written: a save that
        // was made and is said to have failed would stay made though the change is then taken back, with nothing left to save.
        return BridgeJSON.string(
            ProfileEditScreen(
                edit, typing: typing, refused: refused, settings: state.settings, today: moment.today,
                done: request.save ? status(moment) : nil))
    }
}

extension SettingRequest {
    fileprivate func isOn() throws(LiftCoreError) -> Bool {
        guard let on else { throw .invalidRequest("'\(name)' says on or off") }
        return on
    }
}
