import Testing
import CoreGraphics
import IWMCore

private let wid: WindowID = 1
private let allSpaces = WindowFacts(isOnAllSpaces: true)

private func registryWith(_ facts: WindowFacts, space: UInt64? = 1) -> Registry {
    var reg = registry()
    _ = reg.apply(.appLaunched(pid: 100, bundleID: "com.example.app", name: "App"))
    addWindow(&reg, wid, space: space, facts: facts)
    return reg
}

private func bordered(_ reg: Registry) -> Set<WindowID> { reg.floatingBordered }

@Suite struct RegistryAllSpacesPlacementTests {
    @Test func anAllSpacesWindowGetsNoPlacement() {
        let reg = registryWith(allSpaces)
        #expect(reg.windows[wid]?.placement == nil)
        #expect(reg.windows[wid]?.decision == .float(.allSpaces))
    }

    @Test func describingAnAllSpacesWindowEmitsNoInsert() {
        var reg = registry()
        let intents = addWindow(&reg, wid, facts: allSpaces)
        #expect(windowIntents(intents, wid) == [])
    }

    @Test func aTiledWindowThatBecomesAllSpacesIsRemoved() {
        var reg = registry()
        addWindow(&reg, wid)
        #expect(reg.apply(.described(wid, allSpaces)) == [.remove(wid)])
    }

    @Test func aWindowThatStopsBeingAllSpacesIsInsertedAgain() {
        var reg = registry()
        addWindow(&reg, wid)
        _ = reg.apply(.described(wid, allSpaces))
        #expect(reg.apply(.described(wid, WindowFacts())) == [.insert(wid, into: laptopKey(1))])
    }

    @Test func toggleFloatOnAnAllSpacesWindowChangesNothing() {
        var reg = registryWith(allSpaces)
        #expect(reg.apply(.floatToggled(wid)) == [])
        #expect(reg.windows[wid]?.decision == .float(.allSpaces))
    }

    @Test func leavingASpaceDoesNotMarkAnAllSpacesWindowCarried() {
        var reg = registryWith(allSpaces, space: 83)
        _ = reg.apply(.leftSpace(wid, space: 83))
        #expect(reg.windows[wid]?.isCarried == false)
    }

    @Test func unassignedFromAllDesktopsItIsTiledWhereItJoined() {
        var reg = registryWith(allSpaces, space: 83)
        _ = reg.apply(.leftSpace(wid, space: 83))
        let intents = applyAll(&reg, [.joinedSpace(wid, pid: nil, space: 1), .described(wid, WindowFacts())])
        #expect(windowIntents(intents, wid) == [.insert(wid, into: laptopKey(1))])
    }

    @Test func theDumpShowsAllSpaces() {
        #expect(registryWith(allSpaces).dump().contains("floating (all Spaces)"))
    }
}

@Suite struct RegistryAllSpacesBorderedTests {
    @Test func aStandardAllSpacesWindowIsBordered() {
        #expect(bordered(registryWith(allSpaces)) == [wid])
    }

    @Test func itIsBorderedWhileItsRecordedSpaceIsNotCurrent() {
        var reg = registryWith(allSpaces, space: 1)
        _ = reg.apply(.activeSpaceChanged(display: laptopUUID, space: 83))
        #expect(bordered(reg) == [wid])
    }

    @Test func itIsNotBorderedWhenTheDisplaysCurrentSpaceIsFullScreen() {
        var reg = registryWith(allSpaces, space: 1)
        _ = reg.apply(.activeSpaceChanged(display: laptopUUID, space: 90))
        #expect(bordered(reg) == [])
    }

    @Test func itIsBorderedAgainWhenTheDisplayLeavesFullScreen() {
        var reg = registryWith(allSpaces, space: 1)
        _ = applyAll(&reg, [
            .activeSpaceChanged(display: laptopUUID, space: 90), .activeSpaceChanged(display: laptopUUID, space: 83),
        ])
        #expect(bordered(reg) == [wid])
    }

    @Test func aNonStandardAllSpacesWindowIsNotBordered() {
        let facts = WindowFacts(subrole: "AXFloatingWindow", isOnAllSpaces: true)
        #expect(bordered(registryWith(facts)) == [])
    }

    private static let hiding: [(String, [WindowEvent])] = [
        ("minimised", [.minimised(wid)]),
        ("ordered out", [.orderedOut(wid)]),
        ("app hidden", [.appHidden(pid: 100)]),
    ]

    @Test(arguments: hiding)
    func aHiddenAllSpacesWindowIsNotBordered(_ name: String, _ events: [WindowEvent]) {
        var reg = registryWith(allSpaces)
        _ = applyAll(&reg, events)
        #expect(bordered(reg) == [], "after \(name)")
    }

    @Test func aNativeFullScreenAllSpacesWindowIsNotBordered() {
        #expect(bordered(registryWith(WindowFacts(isFullScreen: true, isOnAllSpaces: true))) == [])
    }
}
