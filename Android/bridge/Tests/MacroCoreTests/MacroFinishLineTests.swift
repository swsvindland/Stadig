import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

/// The finish line's calls as Kotlin makes them.
enum HandFinishLine {
    static func sheet(_ app: MacroApp, _ text: String? = nil, at millis: Int64 = HandLog.now) throws -> MacroFinishLineScreen {
        let request = BridgeJSON.string(MacroFinishLineRequest(text: text))
        return try HandLog.decode(app.finishLineJSON(requestJSON: request, nowMillis: millis, zoneID: HandLog.newYork))
    }

    static func save(
        _ app: MacroApp, _ text: String?, unit: String = "cm", action: String = UUID().uuidString, at millis: Int64 = HandLog.now
    ) throws -> String {
        let request = BridgeJSON.string(MacroFinishLineSave(action: action, text: text, unit: unit))
        let result: MacroPlanResult = try HandLog.decode(app.saveFinishLineJSON(requestJSON: request, nowMillis: millis, zoneID: HandLog.newYork))
        return result.result
    }
}

extension MacroCoreSuites {
    /// The finish line set on Plan. Where it is by default, what it can be set to and what it does to a cut are NutritionEngine's
    /// (`FinishLineTests`).
    @Suite("The finish line on Android")
    struct MacroFinishLineTests {
        private static let standard = MacroFinishLine(waist: "83", unit: "cm", isDefault: true, standard: "83")

        private func own(_ app: MacroApp) throws -> Double? { try PlanStored(app).settings?.finishWaistCm }

        private func use(_ unit: LengthUnit, _ app: MacroApp) throws {
            var record = try #require(try app.database.all(ProfileRecord.self).first)
            record.profile.units.length = unit
            record.updatedAt = MacroAppTests.date(HandLog.now)
            try app.database.save([record])
            app.records = nil
        }

        @Test func withoutATapeTheresNoRow() throws {
            let app = try HandPlan.cutting()
            #expect(try HandPlan.plan(app).finishLine == nil)
            #expect(throws: MacroCoreError.invalidRequest("There's no finish line to set")) { try HandFinishLine.sheet(app) }
        }

        @Test func aTapeOnACheckInBringsIt() throws {
            let app = try HandPlan.deciding()
            #expect(try HandPlan.plan(app).finishLine == Self.standard)
            #expect(try HandFinishLine.sheet(app) == MacroFinishLineScreen(line: Self.standard, canSave: true))
            // Only a cut for a leaner look has a line to run to.
            #expect(try HandPlan.plan(try HandPlan.deciding(goals: [.stronger])).finishLine != nil, "the goals now are the profile's")
            var profile = try #require(try app.database.all(ProfileRecord.self).first)
            profile.profile.goals = [.stronger]
            profile.updatedAt = MacroAppTests.date(HandLog.now)
            try app.database.save([profile])
            app.records = nil
            #expect(try HandPlan.plan(app).finishLine == nil)
        }

        @Test func setAndGoingBackToTheDefault() throws {
            let app = try HandPlan.deciding()
            _ = try HandPlan.plan(app)
            #expect(try HandFinishLine.save(app, "86,2") == "saved")
            #expect(try own(app) == 86 && HandPlan.plan(app).finishLine == MacroFinishLine(waist: "86", unit: "cm", isDefault: false, standard: "83"))
            #expect(try HandFinishLine.save(app, "86") == "nothing")
            #expect(try HandFinishLine.save(app, nil) == "saved")
            #expect(try own(app) == nil && HandPlan.plan(app).finishLine == Self.standard)
            #expect(try HandFinishLine.save(app, nil) == "nothing")
        }

        @Test func theDefaultTypedBackStaysTheDefault() throws {
            let app = try HandPlan.deciding()
            #expect(try HandFinishLine.save(app, "83") == "nothing" && own(app) == nil)
            #expect(try HandFinishLine.save(app, "84") == "saved" && own(app) == 84)
            #expect(try HandFinishLine.save(app, "83.0") == "saved" && own(app) == nil)
        }

        /// 0.46 of 180 cm is shown as 32.75 in, a rounding of a rounding, which typed back is still the default.
        @Test func inchesComeBackAsTyped() throws {
            let app = try HandPlan.deciding()
            try use(.inch, app)
            let line = try #require(try HandPlan.plan(app).finishLine)
            #expect(line == MacroFinishLine(waist: "32.75", unit: "in", isDefault: true, standard: "32.75"))
            #expect(try HandFinishLine.save(app, "32.75", unit: "in") == "nothing" && own(app) == nil)
            #expect(try HandFinishLine.save(app, "33¼", unit: "in") == "saved")
            #expect(try HandPlan.plan(app).finishLine == MacroFinishLine(waist: "33.25", unit: "in", isDefault: false, standard: "32.75"))
        }

        /// Typed in centimetres before the person went over to inches in another app.
        @Test func aWaistIsInTheUnitItWasTypedIn() throws {
            let app = try HandPlan.deciding()
            _ = try HandFinishLine.sheet(app)
            try use(.inch, app)
            #expect(try HandFinishLine.save(app, "86", unit: "cm") == "saved" && own(app) == 86)
            #expect(try HandFinishLine.save(app, "83", unit: "cm") == "saved" && own(app) == nil, "the default as it was shown")
        }

        @Test func aWaistNobodyHasIsRefused() throws {
            let app = try HandPlan.deciding()
            _ = try HandPlan.plan(app)
            let before = try PlanStored(app)
            for text in ["8", "860", "", "wide", "-86"] {
                #expect(!(try HandFinishLine.sheet(app, text).canSave), "\(text)")
                #expect(throws: MacroCoreError.invalidRequest("That waist can't be a finish line")) { try HandFinishLine.save(app, text) }
            }
            // In inches 86 is over two metres.
            #expect(throws: MacroCoreError.self) { try HandFinishLine.save(app, "86", unit: "in") }
            #expect(throws: MacroCoreError.self) { try HandFinishLine.save(app, "86", unit: "feet") }
            #expect(try PlanStored(app) == before)
        }

        /// The rest of the settings are the store's by then, and a try that failed leaves the line there was.
        @Test func oneThatFailedIsTriedAgain() throws {
            let app = try HandPlan.deciding()
            _ = try HandPlan.plan(app)
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandFinishLine.save(app, "86", action: action) }
            #expect(try own(app) == nil && HandPlan.plan(app).finishLine == Self.standard)
            var settings = MacroReading.settings(try app.database.all(MacroSettings.self))
            settings.showAllMacros.toggle()
            // From a clock an hour ahead of this one.
            settings.updatedAt = MacroAppTests.date(HandLog.now + HandLog.hour)
            try app.database.save([settings])
            app.records = nil
            #expect(try HandFinishLine.save(app, "86", action: action) == "saved")
            #expect(try own(app) == 86 && PlanStored(app).settings?.showAllMacros == settings.showAllMacros)
            #expect(try HandFinishLine.save(app, "86", action: action) == "saved", "its own answer")
        }
    }
}
