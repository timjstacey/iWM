import Testing
import IWMCore

private let admission = Admission(floatingApps: ["com.example.exception"])

@Suite struct AdmissionTests {
    @Test func standardWindowIsManaged() {
        #expect(admission.decide(WindowFacts(), bundleID: "com.apple.TextEdit") == .manage)
    }

    @Test func standardWindowWithoutBundleIDIsManaged() {
        #expect(admission.decide(WindowFacts(), bundleID: nil) == .manage)
    }

    @Test func defaultAdmissionUsesKnownFloatingApps() {
        #expect(Admission().floatingApps == Admission.knownFloatingApps)
    }

    @Test func statesAreNotAdmissionClasses() {
        let facts = WindowFacts(isFullScreen: true, isMinimised: true)
        #expect(admission.decide(facts, bundleID: nil) == .manage)
    }

    @Test(arguments: [
        (WindowFacts(subrole: "AXFloatingWindow"), Admission.FloatReason.subrole("AXFloatingWindow")),
        (WindowFacts(subrole: "AXDialog"), Admission.FloatReason.subrole("AXDialog")),
        (WindowFacts(subrole: nil), Admission.FloatReason.subrole(nil)),
        (WindowFacts(role: "AXSheet", subrole: "AXStandardWindow"), Admission.FloatReason.notAWindow(role: "AXSheet")),
        (WindowFacts(role: nil), Admission.FloatReason.notAWindow(role: nil)),
        (WindowFacts(hasZoomButton: false), Admission.FloatReason.noZoomButton),
        (WindowFacts(layer: 3), Admission.FloatReason.layer(3)),
    ])
    func floatsWithTheFailingReason(facts: WindowFacts, reason: Admission.FloatReason) {
        #expect(admission.decide(facts, bundleID: "com.apple.TextEdit") == .float(reason))
    }

    @Test func appExceptionBeatsEveryOtherCheck() {
        let facts = WindowFacts(role: "AXSheet", subrole: "AXDialog", hasZoomButton: false, layer: 3)
        #expect(admission.decide(facts, bundleID: "com.example.exception") == .float(.appException))
    }

    @Test func appExceptionFloatsAnOtherwiseStandardWindow() {
        #expect(admission.decide(WindowFacts(), bundleID: "com.example.exception") == .float(.appException))
    }

    @Test func otherBundleIDIsNotAnException() {
        #expect(admission.decide(WindowFacts(), bundleID: "com.example.other") == .manage)
    }

    @Test func roleIsCheckedBeforeSubrole() {
        let facts = WindowFacts(role: "AXSheet", subrole: nil)
        #expect(admission.decide(facts, bundleID: nil) == .float(.notAWindow(role: "AXSheet")))
    }

    @Test func subroleIsCheckedBeforeZoomButton() {
        let facts = WindowFacts(subrole: "AXDialog", hasZoomButton: false)
        #expect(admission.decide(facts, bundleID: nil) == .float(.subrole("AXDialog")))
    }

    @Test func zoomButtonIsCheckedBeforeLayer() {
        let facts = WindowFacts(hasZoomButton: false, layer: 3)
        #expect(admission.decide(facts, bundleID: nil) == .float(.noZoomButton))
    }
}

@Suite struct AdmissionKnownFloatingAppsTests {
    @Test func systemSettingsAlwaysFloats() {
        #expect(Admission.knownFloatingApps.contains("com.apple.systempreferences"))
    }
}

@Suite struct AdmissionCaseTests {
    @Test(arguments: ["com.example.exception", "COM.EXAMPLE.EXCEPTION", "Com.Example.Exception"])
    func aListedIDMatchesWhateverTheCaseOfTheBundleID(bundleID: String) {
        let admission = Admission(floatingApps: ["com.example.exception"])
        #expect(admission.decide(WindowFacts(), bundleID: bundleID) == .float(.appException))
    }

    @Test(arguments: ["com.Example.Exception", "COM.EXAMPLE.EXCEPTION"])
    func aMixedCaseListedIDMatchesALowerCaseBundleID(listed: String) {
        let admission = Admission(floatingApps: [listed])
        #expect(admission.decide(WindowFacts(), bundleID: "com.example.exception") == .float(.appException))
    }

    @Test func aMixedCaseListedIDMatchesAMixedCaseBundleID() {
        let admission = Admission(floatingApps: ["com.APPLE.TextEdit"])
        #expect(admission.decide(WindowFacts(), bundleID: "Com.Apple.textedit") == .float(.appException))
    }

    @Test func aDifferentIDStillDoesNotMatch() {
        let admission = Admission(floatingApps: ["com.example.exception"])
        #expect(admission.decide(WindowFacts(), bundleID: "COM.EXAMPLE.OTHER") == .manage)
    }

    @Test func anEmptyListFloatsNothing() {
        #expect(Admission(floatingApps: []).decide(WindowFacts(), bundleID: "com.apple.calculator") == .manage)
    }

    @Test func calculatorIsAKnownFloatingApp() {
        #expect(Admission.knownFloatingApps.contains("com.apple.calculator"))
    }

    @Test func theDefaultAdmissionFloatsCalculator() {
        #expect(Admission().decide(WindowFacts(), bundleID: "com.apple.Calculator") == .float(.appException))
    }
}
