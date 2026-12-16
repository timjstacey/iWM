import Testing
import CoreGraphics
import IWMCore

private let wid: WindowID = 1
private let other: WindowID = 2
private let app = "com.example.app"

/// A registry whose app (pid 100) is launched, with the given floating list.
private func launched(floating: Set<String> = []) -> Registry {
    var reg = registry(admission: Admission(floatingApps: floating))
    _ = reg.apply(.appLaunched(pid: 100, bundleID: app, name: "App"))
    return reg
}

private func withWindow(floating: Set<String> = [], facts: WindowFacts? = WindowFacts()) -> Registry {
    var reg = launched(floating: floating)
    addWindow(&reg, wid, facts: facts)
    return reg
}

@Suite struct RegistryFloatingAppsAddedTests {
    @Test func aNewlyListedAppsWindowFloatsAsAnAppException() {
        var reg = withWindow()
        _ = reg.apply(.floatingAppsChanged([app]))
        #expect(reg.windows[wid]?.decision == .float(.appException))
    }

    @Test func aNewlyListedAppsWindowLeavesItsPlacement() {
        var reg = withWindow()
        #expect(reg.apply(.floatingAppsChanged([app])) == [.remove(wid)])
        #expect(reg.windows[wid]?.placement == nil)
    }

    @Test func theListIgnoresCase() {
        var reg = withWindow()
        _ = reg.apply(.floatingAppsChanged(["COM.Example.APP"]))
        #expect(reg.windows[wid]?.decision == .float(.appException))
    }

    @Test func everyWindowOfTheAppFloats() {
        var reg = withWindow()
        addWindow(&reg, other)
        _ = reg.apply(.floatingAppsChanged([app]))
        #expect(reg.windows[other]?.decision == .float(.appException))
    }

    @Test func aWindowOfAnotherAppIsLeftAlone() {
        var reg = withWindow()
        _ = reg.apply(.appLaunched(pid: 200, bundleID: "com.example.other", name: "Other"))
        addWindow(&reg, other, pid: 200)
        let intents = reg.apply(.floatingAppsChanged([app]))
        #expect(reg.windows[other]?.decision == .manage)
        #expect(windowIntents(intents, other) == [])
    }

    @Test func anIDForAnAppThatIsNotRunningIsHarmless() {
        var reg = withWindow()
        #expect(reg.apply(.floatingAppsChanged(["com.example.absent"])) == [])
        #expect(reg.windows[wid]?.decision == .manage)
    }

    @Test func aWindowOpenedAfterTheChangeFloats() {
        var reg = launched()
        _ = reg.apply(.floatingAppsChanged([app]))
        addWindow(&reg, wid)
        #expect(reg.windows[wid]?.decision == .float(.appException))
    }

    @Test func aNewlyListedAppFloatsAWindowAlreadyFloatingForAnotherReason() {
        var reg = withWindow(facts: WindowFacts(hasZoomButton: false))
        _ = reg.apply(.floatingAppsChanged([app]))
        #expect(reg.windows[wid]?.decision == .float(.appException))
    }
}

@Suite struct RegistryFloatingAppsRemovedTests {
    @Test func aRemovedAppsWindowIsManagedAgain() {
        var reg = withWindow(floating: [app])
        #expect(reg.windows[wid]?.decision == .float(.appException))
        _ = reg.apply(.floatingAppsChanged([]))
        #expect(reg.windows[wid]?.decision == .manage)
    }

    @Test func aRemovedAppsWindowIsInsertedIntoItsSpace() {
        var reg = withWindow(floating: [app])
        #expect(reg.apply(.floatingAppsChanged([])) == [.insert(wid, into: laptopKey(1))])
        #expect(reg.windows[wid]?.placement == laptopKey(1))
    }

    @Test func aRemovedAppsWindowStillFloatsWhenItsFactsSayso() {
        var reg = withWindow(floating: [app], facts: WindowFacts(hasZoomButton: false))
        _ = reg.apply(.floatingAppsChanged([]))
        #expect(reg.windows[wid]?.decision == .float(.noZoomButton))
        #expect(reg.windows[wid]?.placement == nil)
    }

    @Test func aRemovedAppsDialogStillFloatsAsADialog() {
        var reg = withWindow(floating: [app], facts: WindowFacts(subrole: "AXDialog"))
        _ = reg.apply(.floatingAppsChanged([]))
        #expect(reg.windows[wid]?.decision == .float(.subrole("AXDialog")))
    }

    @Test func aRemovedAppsUndescribedWindowHasNoDecision() {
        var reg = withWindow(floating: [app], facts: nil)
        _ = reg.apply(.floatingAppsChanged([]))
        #expect(reg.windows[wid]?.decision == nil)
    }

    @Test func anAppThatStaysListedKeepsFloating() {
        var reg = withWindow(floating: [app])
        #expect(reg.apply(.floatingAppsChanged([app, "com.example.more"])) == [])
        #expect(reg.windows[wid]?.decision == .float(.appException))
    }

    @Test func aWindowThatFloatsForAnotherReasonIsUnchanged() {
        var reg = withWindow(facts: WindowFacts(hasZoomButton: false))
        #expect(reg.apply(.floatingAppsChanged(["com.example.other"])) == [])
        #expect(reg.windows[wid]?.decision == .float(.noZoomButton))
    }

    @Test func theListReplacesTheOldOne() {
        var reg = withWindow(floating: [app])
        _ = reg.apply(.floatingAppsChanged(["com.example.other"]))
        #expect(reg.windows[wid]?.decision == .manage)
    }
}

@Suite struct RegistryFloatingAppsKeepFloatingTests {
    private func userFloated(floating: Set<String> = []) -> Registry {
        var reg = withWindow(floating: floating)
        _ = reg.apply(.floatToggled(wid))
        return reg
    }

    @Test func aUserFloatedWindowStaysFlaggedWhenItsAppIsListed() {
        var reg = userFloated()
        #expect(reg.apply(.floatingAppsChanged([app])) == [])
        #expect(reg.windows[wid]?.isUserFloated == true)
        #expect(reg.windows[wid]?.placement == nil)
    }

    @Test func aUserFloatedWindowStaysFlaggedAndOutOfATileWhenItsAppIsUnlisted() {
        var reg = userFloated()
        _ = reg.apply(.floatingAppsChanged([app]))
        #expect(reg.apply(.floatingAppsChanged([])) == [])
        #expect(reg.windows[wid]?.isUserFloated == true)
        #expect(reg.windows[wid]?.decision == .manage)
        #expect(reg.windows[wid]?.placement == nil)
    }

    @Test func aUserFloatedWindowOfAListedAppStaysOutOfATileWhenUnlisted() {
        var reg = withWindow()
        _ = reg.apply(.floatToggled(wid))
        _ = reg.apply(.floatingAppsChanged([app]))
        #expect(reg.windows[wid]?.isUserFloated == true)
    }

    @Test func aResizeRefusedWindowKeepsFloatingWhenItsAppIsListed() {
        var reg = withWindow()
        _ = reg.apply(.resizeRefused(wid))
        _ = reg.apply(.floatingAppsChanged([app]))
        #expect(reg.windows[wid]?.decision == .float(.resizeRefused))
        #expect(reg.windows[wid]?.isResizeRefused == true)
    }

    @Test func aResizeRefusedWindowKeepsFloatingWhenItsAppIsUnlisted() {
        var reg = withWindow()
        _ = reg.apply(.resizeRefused(wid))
        _ = reg.apply(.floatingAppsChanged([app]))
        _ = reg.apply(.floatingAppsChanged([]))
        #expect(reg.windows[wid]?.decision == .float(.resizeRefused))
        #expect(reg.windows[wid]?.placement == nil)
    }

    @Test func aMinimisedWindowOfAListedAppFloats() {
        var reg = withWindow()
        _ = reg.apply(.minimised(wid))
        _ = reg.apply(.floatingAppsChanged([app]))
        #expect(reg.windows[wid]?.decision == .float(.appException))
    }
}

/// A window that is minimised, or whose app is hidden, when its app leaves the list keeps floating:
/// its stored facts may come from an unstable read. A stable read decides it again.
@Suite struct RegistryFloatingAppsUnstableTests {
    @Test func aMinimisedWindowOfARemovedAppKeepsFloating() {
        var reg = withWindow(floating: [app])
        _ = reg.apply(.minimised(wid))
        _ = reg.apply(.floatingAppsChanged([]))
        #expect(reg.windows[wid]?.decision == .float(.appException))
        #expect(reg.isUnlistedAppException(wid))
    }

    @Test func aWindowOfAHiddenRemovedAppKeepsFloating() {
        var reg = withWindow(floating: [app])
        _ = reg.apply(.appHidden(pid: 100))
        _ = reg.apply(.floatingAppsChanged([]))
        #expect(reg.windows[wid]?.decision == .float(.appException))
        #expect(reg.isUnlistedAppException(wid))
    }

    @Test func aStableReadAfterRestoreManagesIt() {
        var reg = withWindow(floating: [app])
        _ = reg.apply(.minimised(wid))
        _ = reg.apply(.floatingAppsChanged([]))
        _ = reg.apply(.restored(wid))
        _ = reg.apply(.described(wid, WindowFacts()))
        #expect(reg.windows[wid]?.decision == .manage)
        #expect(!reg.isUnlistedAppException(wid))
    }

    @Test func aListedAppsWindowIsNotAnUnlistedException() {
        let reg = withWindow(floating: [app])
        #expect(!reg.isUnlistedAppException(wid))
    }

    @Test func aManagedWindowIsNotAnUnlistedException() {
        let reg = withWindow()
        #expect(!reg.isUnlistedAppException(wid))
        #expect(!reg.isUnlistedAppException(99))
    }
}
