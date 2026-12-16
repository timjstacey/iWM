import Testing
import CoreGraphics
import IWMCore

private let wid: WindowID = 1
private let exception = "com.example.exception"

private func admitting() -> Admission { Admission(floatingApps: [exception]) }

/// A registry with the app launched (so its bundle ID is known) and window 1 created but not described.
private func undescribed(bundleID: String = "com.example.plain") -> Registry {
    var reg = registry(admission: admitting())
    _ = reg.apply(.appLaunched(pid: 100, bundleID: bundleID, name: "App"))
    _ = reg.apply(.appeared(wid, pid: 100, space: 1))
    return reg
}

/// Applies the event and returns what `Centring.windows` says about it.
private func centring(_ reg: inout Registry, _ event: WindowEvent, fresh: Set<WindowID> = []) -> [WindowID] {
    let before = reg.windows
    _ = reg.apply(event)
    return Centring.windows(before: before, after: reg, fresh: fresh)
}

private func described(_ facts: WindowFacts, bundleID: String = "com.example.plain", fresh: Set<WindowID>) -> [WindowID] {
    var reg = undescribed(bundleID: bundleID)
    return centring(&reg, .described(wid, facts), fresh: fresh)
}

private func managed() -> Registry {
    var reg = undescribed()
    _ = reg.apply(.described(wid, WindowFacts()))
    return reg
}

@Suite struct CentringFreshTests {
    @Test func aFreshAppExceptionWindowCentres() {
        #expect(described(WindowFacts(), bundleID: exception, fresh: [wid]) == [wid])
    }

    @Test func aFreshWindowWithoutAZoomButtonCentres() {
        #expect(described(WindowFacts(hasZoomButton: false), fresh: [wid]) == [wid])
    }

    @Test func aFreshAllDesktopsWindowCentres() {
        #expect(described(WindowFacts(isOnAllSpaces: true), fresh: [wid]) == [wid])
    }

    @Test func aFreshManagedWindowDoesNotCentre() {
        #expect(described(WindowFacts(), fresh: [wid]) == [])
    }

    @Test(arguments: [
        WindowFacts(subrole: "AXDialog"),
        WindowFacts(role: "AXSheet"),
        WindowFacts(layer: 3),
    ])
    func aFreshNonStandardFloatNeverCentres(facts: WindowFacts) {
        #expect(described(facts, fresh: [wid]) == [])
    }

    @Test func aFreshAppExceptionThatIsADialogDoesNotCentre() {
        #expect(described(WindowFacts(subrole: "AXDialog"), bundleID: exception, fresh: [wid]) == [])
    }

    @Test func aFreshAppExceptionWithALayerDoesNotCentre() {
        #expect(described(WindowFacts(layer: 3), bundleID: exception, fresh: [wid]) == [])
    }

    @Test func aFloatedWindowThatIsNotFreshDoesNotCentre() {
        #expect(described(WindowFacts(hasZoomButton: false), fresh: []) == [])
    }

    @Test func aSecondDescriptionOfAFloatingWindowDoesNotCentreAgain() {
        var reg = undescribed()
        _ = reg.apply(.described(wid, WindowFacts(hasZoomButton: false)))
        #expect(centring(&reg, .described(wid, WindowFacts(hasZoomButton: false, title: "x")), fresh: [wid]) == [])
    }

    @Test func aMoveOfAFloatingWindowDoesNotCentre() {
        var reg = undescribed()
        _ = reg.apply(.described(wid, WindowFacts(hasZoomButton: false)))
        let moved = CGRect(x: 3, y: 4, width: 500, height: 400)
        #expect(centring(&reg, .moved(wid, frame: moved), fresh: [wid]) == [])
    }
}

@Suite struct CentringTransitionTests {
    @Test func aRefusedResizeCentresEvenWhenNotFresh() {
        var reg = managed()
        #expect(centring(&reg, .resizeRefused(wid)) == [wid])
    }

    @Test func aRefusedResizeOnANonStandardWindowDoesNotCentre() {
        var reg = undescribed()
        _ = reg.apply(.described(wid, WindowFacts(subrole: "AXFloatingWindow")))
        #expect(centring(&reg, .resizeRefused(wid)) == [])
    }

    @Test func theUserFloatingAManagedWindowCentresEvenWhenNotFresh() {
        var reg = managed()
        #expect(centring(&reg, .floatToggled(wid)) == [wid])
    }

    @Test func theUserUnfloatingAWindowDoesNotCentre() {
        var reg = managed()
        _ = reg.apply(.floatToggled(wid))
        #expect(centring(&reg, .floatToggled(wid)) == [])
    }

    @Test func floatingAgainAfterTilingCentresAgain() {
        var reg = managed()
        _ = reg.apply(.floatToggled(wid))
        _ = reg.apply(.floatToggled(wid))
        #expect(centring(&reg, .floatToggled(wid)) == [wid])
    }

    @Test func aToggleOnADialogDoesNotCentre() {
        var reg = undescribed()
        _ = reg.apply(.described(wid, WindowFacts(subrole: "AXDialog")))
        #expect(centring(&reg, .floatToggled(wid)) == [])
    }

    @Test func anUnrelatedEventOnAManagedWindowDoesNotCentre() {
        var reg = managed()
        #expect(centring(&reg, .moved(wid, frame: CGRect(x: 1, y: 2, width: 3, height: 4)), fresh: [wid]) == [])
    }
}

@Suite struct CentringOrderTests {
    @Test func theResultIsSortedByWindowID() {
        var reg = registry(admission: admitting())
        _ = reg.apply(.appLaunched(pid: 100, bundleID: "com.example.plain", name: "App"))
        for id in [WindowID(9), 3, 5] { addWindow(&reg, id) }
        let before = reg.windows
        for id in [WindowID(9), 3, 5] { _ = reg.apply(.floatToggled(id)) }
        #expect(Centring.windows(before: before, after: reg, fresh: []) == [3, 5, 9])
    }

    @Test func nothingChangedCentresNothing() {
        let reg = managed()
        #expect(Centring.windows(before: reg.windows, after: reg, fresh: [wid]) == [])
    }
}

@Suite struct CentringFloatingAppsChangedTests {
    private func listing() -> WindowEvent { .floatingAppsChanged([exception, "com.example.plain"]) }

    @Test func aManagedWindowOfANewlyListedAppCentres() {
        var reg = managed()
        #expect(centring(&reg, listing()) == [wid])
    }

    @Test func aUserFloatedWindowOfANewlyListedAppDoesNotCentre() {
        var reg = managed()
        _ = reg.apply(.floatToggled(wid))
        #expect(centring(&reg, listing()) == [])
    }

    @Test func aDialogOfANewlyListedAppDoesNotCentre() {
        var reg = undescribed()
        _ = reg.apply(.described(wid, WindowFacts(subrole: "AXDialog")))
        #expect(centring(&reg, listing()) == [])
    }

    @Test func aWindowOfAnUnlistedAppDoesNotCentre() {
        var reg = managed()
        #expect(centring(&reg, .floatingAppsChanged([exception])) == [])
    }

    @Test func aWindowAlreadyFloatingAsAnAppExceptionDoesNotCentreAgain() {
        var reg = managed()
        _ = reg.apply(listing())
        #expect(centring(&reg, .floatingAppsChanged([exception, "com.example.plain", "com.example.more"])) == [])
    }

    @Test func aWindowGoingBackToManagedDoesNotCentre() {
        var reg = managed()
        _ = reg.apply(listing())
        #expect(centring(&reg, .floatingAppsChanged([exception])) == [])
    }

    @Test func aResizeRefusedWindowDoesNotCentreAgain() {
        var reg = managed()
        _ = reg.apply(.resizeRefused(wid))
        #expect(centring(&reg, listing()) == [])
    }
}
