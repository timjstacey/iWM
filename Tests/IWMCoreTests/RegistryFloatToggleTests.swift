import Testing
import CoreGraphics
import IWMCore

private let wid: WindowID = 1

/// A registry with window 1 managed on laptop Space 1.
private func placedRegistry() -> Registry {
    var reg = registry()
    addWindow(&reg, wid)
    return reg
}

private func floated() -> Registry {
    var reg = placedRegistry()
    _ = reg.apply(.floatToggled(wid))
    return reg
}

@Suite struct RegistryFloatToggleTests {
    @Test func toggleRemovesAPlacedWindowAndSetsTheFlag() {
        var reg = placedRegistry()
        #expect(reg.apply(.floatToggled(wid)) == [.remove(wid)])
        #expect(reg.windows[wid]?.isUserFloated == true)
    }

    @Test func toggleKeepsTheManageDecision() {
        #expect(floated().windows[wid]?.decision == .manage)
    }

    @Test func toggleLeavesNoPlacement() {
        #expect(floated().windows[wid]?.placement == nil)
    }

    @Test func aSecondToggleInsertsIntoTheCurrentSpaceAndClearsTheFlag() {
        var reg = floated()
        #expect(reg.apply(.floatToggled(wid)) == [.insert(wid, into: laptopKey(1))])
        #expect(reg.windows[wid]?.isUserFloated == false)
    }

    @Test func aWindowStartsUnflagged() {
        #expect(placedRegistry().windows[wid]?.isUserFloated == false)
    }

    @Test func toggleOnAFloatedDialogDoesNothing() {
        var reg = registry()
        addWindow(&reg, wid, facts: WindowFacts(subrole: "AXDialog"))
        #expect(reg.apply(.floatToggled(wid)) == [])
        #expect(reg.windows[wid]?.isUserFloated == false)
    }

    @Test func toggleOnAResizeRefusedWindowDoesNothing() {
        var reg = placedRegistry()
        _ = reg.apply(.resizeRefused(wid))
        #expect(reg.apply(.floatToggled(wid)) == [])
        #expect(reg.windows[wid]?.isUserFloated == false)
    }

    @Test func toggleOnAnUndescribedWindowDoesNothing() {
        var reg = registry()
        addWindow(&reg, wid, facts: nil)
        #expect(reg.apply(.floatToggled(wid)) == [])
        #expect(reg.windows[wid]?.isUserFloated == false)
    }

    // Review round 1: a managed window without a placement (native full screen, minimised) is not flagged.
    @Test func toggleOnAManagedWindowInNativeFullScreenDoesNothing() {
        var reg = registry()
        addWindow(&reg, wid, facts: WindowFacts(isFullScreen: true))
        #expect(reg.windows[wid]?.decision == .manage)
        #expect(reg.apply(.floatToggled(wid)) == [])
        #expect(reg.windows[wid]?.isUserFloated == false)
    }

    @Test func toggleOnAMinimisedManagedWindowDoesNothing() {
        var reg = placedRegistry()
        _ = reg.apply(.minimised(wid))
        #expect(reg.apply(.floatToggled(wid)) == [])
        #expect(reg.windows[wid]?.isUserFloated == false)
    }

    @Test func toggleOnAnUnknownWindowDoesNothing() {
        var reg = registry()
        #expect(reg.apply(.floatToggled(9)) == [])
        #expect(reg.windows[9] == nil)
    }

    @Test func toggleOnAGoneWindowDoesNothing() {
        var reg = placedRegistry()
        _ = reg.apply(.gone(wid))
        #expect(reg.apply(.floatToggled(wid)) == [])
        #expect(reg.windows[wid] == nil)
    }

    @Test func dumpShowsAUserFloatedWindowAsFloatingUser() {
        let dump = floated().dump()
        #expect(dump.contains("floating (user)"))
        #expect(!dump.contains("managed"))
    }

    @Test func dumpShowsAnUnflaggedWindowAsManaged() {
        #expect(placedRegistry().dump().contains("managed"))
    }
}

/// Events after which a user-floated window must stay floated: no intent for it, flag still set.
@Suite struct RegistryFloatSurvivalTests {
    private static let survivals: [(String, [WindowEvent])] = [
        ("a new description", [.described(wid, WindowFacts(title: "again"))]),
        ("minimise then restore", [.minimised(wid), .restored(wid)]),
        ("a Space change", [.joinedSpace(wid, pid: 100, space: 83)]),
        ("hide then show", [.appHidden(pid: 100), .appShown(pid: 100)]),
        ("an app launch redecide", [.appLaunched(pid: 100, bundleID: "com.example.app", name: "App")]),
    ]

    @Test(arguments: survivals)
    func theFlagSurvives(_ name: String, _ events: [WindowEvent]) {
        var reg = floated()
        let intents = applyAll(&reg, events)
        #expect(windowIntents(intents, wid) == [], "after \(name)")
        #expect(reg.windows[wid]?.isUserFloated == true, "after \(name)")
        #expect(reg.windows[wid]?.placement == nil, "after \(name)")
    }

    @Test func toggleBackAfterASpaceChangeInsertsIntoTheNewSpace() {
        var reg = floated()
        _ = reg.apply(.joinedSpace(wid, pid: 100, space: 83))
        #expect(reg.apply(.floatToggled(wid)) == [.insert(wid, into: laptopKey(83))])
    }
}
