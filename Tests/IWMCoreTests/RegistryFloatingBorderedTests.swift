import Testing
import CoreGraphics
import IWMCore

private let wid: WindowID = 1
private let settings = "com.apple.systempreferences"

/// A registry with window 1 described by `facts` on `space`, owned by an app with `bundleID`.
private func registryWith(
    _ facts: WindowFacts?, bundleID: String? = "com.example.app", space: UInt64? = 1
) -> Registry {
    var reg = registry()
    _ = reg.apply(.appLaunched(pid: 100, bundleID: bundleID, name: "App"))
    addWindow(&reg, wid, space: space, facts: facts)
    return reg
}

/// A standard window that floats because it has no zoom button.
private func fixedSizeWindow(space: UInt64? = 1, facts: WindowFacts = WindowFacts(hasZoomButton: false)) -> Registry {
    registryWith(facts, space: space)
}

/// A managed tiled window.
private func tiledWindow() -> Registry { registryWith(WindowFacts()) }

private func settingsWindow(_ facts: WindowFacts = WindowFacts()) -> Registry {
    registryWith(facts, bundleID: settings)
}

private func bordered(_ reg: Registry) -> Set<WindowID> { reg.floatingBordered }

@Suite struct RegistryFloatingBorderedReasonTests {
    @Test func anAppExceptionWindowIsBordered() {
        #expect(bordered(settingsWindow()) == [wid])
    }

    @Test func aWindowWithoutAZoomButtonIsBordered() {
        #expect(bordered(fixedSizeWindow()) == [wid])
    }

    @Test func aResizeRefusedWindowIsBordered() {
        var reg = tiledWindow()
        _ = reg.apply(.resizeRefused(wid))
        #expect(bordered(reg) == [wid])
    }

    @Test func aUserFloatedWindowIsBordered() {
        var reg = tiledWindow()
        _ = reg.apply(.floatToggled(wid))
        #expect(bordered(reg) == [wid])
    }

    @Test func aManagedTiledWindowIsNotBordered() {
        #expect(bordered(tiledWindow()) == [])
    }

    @Test func aWindowToggledTwiceIsTiledAgainAndNotBordered() {
        var reg = tiledWindow()
        _ = applyAll(&reg, [.floatToggled(wid), .floatToggled(wid)])
        #expect(bordered(reg) == [])
    }

    @Test func anUndescribedWindowIsNotBordered() {
        #expect(bordered(registryWith(nil)) == [])
    }

    @Test func onlyFloatingWindowsAreInTheSet() {
        var reg = fixedSizeWindow()
        addWindow(&reg, 2)
        #expect(bordered(reg) == [wid])
    }

    private static let unbordered: [(String, WindowFacts)] = [
        ("role AXSheet", WindowFacts(role: "AXSheet", hasZoomButton: false)),
        ("nil role", WindowFacts(role: nil, hasZoomButton: false)),
        ("subrole AXDialog", WindowFacts(subrole: "AXDialog", hasZoomButton: false)),
        ("subrole AXFloatingWindow", WindowFacts(subrole: "AXFloatingWindow", hasZoomButton: false)),
        ("nil subrole", WindowFacts(subrole: nil, hasZoomButton: false)),
        ("layer 3", WindowFacts(hasZoomButton: false, layer: 3)),
    ]

    @Test(arguments: unbordered)
    func aNonStandardFloatIsNotBordered(_ name: String, _ facts: WindowFacts) {
        #expect(bordered(fixedSizeWindow(facts: facts)) == [], "\(name)")
    }

    private static let unborderedSettings: [(String, WindowFacts)] = [
        ("subrole AXDialog", WindowFacts(subrole: "AXDialog")),
        ("layer 3", WindowFacts(layer: 3)),
        ("role AXSheet", WindowFacts(role: "AXSheet")),
    ]

    @Test(arguments: unborderedSettings)
    func anAppExceptionWindowThatIsNotStandardIsNotBordered(_ name: String, _ facts: WindowFacts) {
        #expect(bordered(settingsWindow(facts)) == [], "\(name)")
    }
}

@Suite struct RegistryFloatingBorderedVisibilityTests {
    private static let hiding: [(String, [WindowEvent])] = [
        ("minimised", [.minimised(wid)]),
        ("ordered out", [.orderedOut(wid)]),
        ("tab hidden", [.orderedOut(wid), .leftSpace(wid, space: 1)]),
        ("carried", [.leftSpace(wid, space: 1)]),
        ("app hidden", [.appHidden(pid: 100)]),
    ]

    private static let restoring: [(String, [WindowEvent])] = [
        ("minimised then restored", [.minimised(wid), .restored(wid)]),
        ("ordered out then in", [.orderedOut(wid), .orderedIn(wid)]),
        ("carried then joined", [.leftSpace(wid, space: 1), .joinedSpace(wid, pid: 100, space: 1)]),
        ("app hidden then shown", [.appHidden(pid: 100), .appShown(pid: 100)]),
    ]

    @Test(arguments: hiding)
    func aHiddenFloatIsNotBordered(_ name: String, _ events: [WindowEvent]) {
        var reg = fixedSizeWindow()
        _ = applyAll(&reg, events)
        #expect(bordered(reg) == [], "after \(name)")
    }

    @Test(arguments: restoring)
    func aRevealedFloatIsBorderedAgain(_ name: String, _ events: [WindowEvent]) {
        var reg = fixedSizeWindow()
        _ = applyAll(&reg, events)
        #expect(bordered(reg) == [wid], "after \(name)")
    }

    @Test func aFloatOnAnInactiveSpaceIsNotBordered() {
        #expect(bordered(fixedSizeWindow(space: 83)) == [])
    }

    @Test func aFloatIsBorderedOnceItsSpaceBecomesActive() {
        var reg = fixedSizeWindow(space: 83)
        _ = reg.apply(.activeSpaceChanged(display: laptopUUID, space: 83))
        #expect(bordered(reg) == [wid])
    }

    @Test func aFloatIsNotBorderedOnceItsSpaceStopsBeingActive() {
        var reg = fixedSizeWindow(space: 1)
        _ = reg.apply(.activeSpaceChanged(display: laptopUUID, space: 83))
        #expect(bordered(reg) == [])
    }

    @Test func aFloatOnTheOtherDisplaysActiveSpaceIsBordered() {
        #expect(bordered(fixedSizeWindow(space: 72)) == [wid])
    }

    @Test func aFloatOnAFullScreenSpaceIsNotBordered() {
        var reg = fixedSizeWindow(space: 90)
        _ = reg.apply(.activeSpaceChanged(display: laptopUUID, space: 90))
        #expect(bordered(reg) == [])
    }

    @Test func aNativeFullScreenFloatIsNotBordered() {
        let facts = WindowFacts(hasZoomButton: false, isFullScreen: true)
        #expect(bordered(fixedSizeWindow(facts: facts)) == [])
    }

    @Test func aFloatOnASpaceUnknownToTheTopologyIsNotBordered() {
        #expect(bordered(fixedSizeWindow(space: 999)) == [])
    }

    @Test func aFloatWithoutASpaceIsNotBordered() {
        #expect(bordered(fixedSizeWindow(space: nil)) == [])
    }

    @Test func aHiddenAppHidesOnlyItsOwnWindows() {
        var reg = fixedSizeWindow()
        addWindow(&reg, 2, pid: 200, facts: WindowFacts(hasZoomButton: false))
        _ = reg.apply(.appHidden(pid: 100))
        #expect(bordered(reg) == [2])
    }
}
