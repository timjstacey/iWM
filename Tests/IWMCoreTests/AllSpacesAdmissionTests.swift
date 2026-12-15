import Testing
import IWMCore

private let admission = Admission(floatingApps: ["com.example.exception"])
private let everywhere = true

@Suite struct AllSpacesAdmissionTests {
    @Test func isOnAllSpacesDefaultsToFalse() {
        #expect(WindowFacts().isOnAllSpaces == false)
    }

    @Test func aStandardWindowOnAllSpacesFloatsForAllSpaces() {
        let facts = WindowFacts(isOnAllSpaces: everywhere)
        #expect(admission.decide(facts, bundleID: "com.apple.TextEdit") == .float(.allSpaces))
    }

    @Test func allSpacesBeatsTheSubroleZoomButtonAndLayerChecks() {
        let facts = WindowFacts(subrole: "AXDialog", hasZoomButton: false, layer: 3, isOnAllSpaces: everywhere)
        #expect(admission.decide(facts, bundleID: nil) == .float(.allSpaces))
    }

    @Test func notAWindowBeatsAllSpaces() {
        let facts = WindowFacts(role: "AXSheet", isOnAllSpaces: everywhere)
        #expect(admission.decide(facts, bundleID: nil) == .float(.notAWindow(role: "AXSheet")))
    }

    @Test func anAppExceptionBeatsAllSpaces() {
        let facts = WindowFacts(isOnAllSpaces: everywhere)
        #expect(admission.decide(facts, bundleID: "com.example.exception") == .float(.appException))
    }
}
