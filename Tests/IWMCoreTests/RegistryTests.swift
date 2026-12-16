import Testing
import CoreGraphics
import IWMCore

private let dialog = WindowFacts(subrole: "AXDialog")
/// What a read taken while the window is minimised returns (Safari reports AXDialog then).
private let minimisedDialog = WindowFacts(subrole: "AXDialog", isMinimised: true)

@Suite struct RegistryCreateTests {
    @Test func appearedCreatesAnUndescribedRecord() {
        var r = registry()
        let intents = r.apply(.appeared(10, pid: 100, space: 1))
        let record = r.windows[10]
        #expect(intents == [])
        #expect(record?.pid == 100)
        #expect(record?.space == 1)
        #expect(record?.facts == nil)
        #expect(record?.decision == nil)
        #expect(record?.isCarried == false)
        #expect(record?.isMinimised == false)
        #expect(record?.placement == nil)
    }

    @Test func joinedSpaceWithPidCreatesTheRecord() {
        var r = registry()
        _ = r.apply(.joinedSpace(10, pid: 100, space: 83))
        #expect(r.windows[10]?.pid == 100)
        #expect(r.windows[10]?.space == 83)
    }

    @Test func appearedThenJoinedSpaceKeepsOneRecordAndUpdatesTheSpace() {
        var r = registry()
        applyAll(&r, [.appeared(10, pid: 100, space: nil), .joinedSpace(10, pid: 100, space: 83)])
        #expect(r.windows.count == 1)
        #expect(r.windows[10]?.space == 83)
    }

    @Test func joinedSpaceThenAppearedKeepsOneRecordAndSpace() {
        var r = registry()
        applyAll(&r, [.joinedSpace(10, pid: 100, space: 83), .appeared(10, pid: 100, space: nil)])
        #expect(r.windows.count == 1)
        #expect(r.windows[10]?.space == 83)
    }

    @Test func appearedWithASpaceUpdatesAKnownWindowsSpace() {
        var r = registry()
        applyAll(&r, [.appeared(10, pid: 100, space: 1), .appeared(10, pid: 100, space: 83)])
        #expect(r.windows[10]?.space == 83)
    }

    @Test func joinedSpaceWithoutPidForAnUnknownWindowIsIgnored() {
        var r = registry()
        let intents = r.apply(.joinedSpace(10, pid: nil, space: 1))
        #expect(intents == [])
        #expect(r.windows[10] == nil)
    }

    @Test func joinedSpaceWithoutPidUpdatesAKnownWindow() {
        var r = registry()
        applyAll(&r, [.appeared(10, pid: 100, space: 1), .joinedSpace(10, pid: nil, space: 83)])
        #expect(r.windows[10]?.space == 83)
    }

    @Test func aDescribedManagedWindowOnAResolvableSpaceIsInserted() {
        var r = registry()
        let intents = addWindow(&r, 10)
        #expect(intents == [.insert(10, into: laptopKey(1))])
        #expect(r.windows[10]?.placement == laptopKey(1))
        #expect(r.windows[10]?.decision == .manage)
    }

    @Test func spaceKeyResolvesThroughTheDisplays() {
        let r = registry()
        #expect(r.spaceKey(for: 83) == laptopKey(83))
        #expect(r.spaceKey(for: 68) == dellKey(68))
        #expect(r.spaceKey(for: 999) == nil)
    }
}

@Suite struct RegistryGoneTests {
    @Test func goneRemovesTheRecordAndTheStripEntry() {
        var r = registry()
        addWindow(&r, 10)
        let intents = r.apply(.gone(10))
        #expect(intents == [.remove(10)])
        #expect(r.windows[10] == nil)
    }

    @Test func goneForAnUnplacedWindowEmitsNothing() {
        var r = registry()
        addWindow(&r, 10, facts: nil)
        #expect(r.apply(.gone(10)) == [])
        #expect(r.windows[10] == nil)
    }

    @Test func aLateJoinedSpaceAfterGoneIsIgnored() {
        var r = registry()
        addWindow(&r, 10)
        _ = r.apply(.gone(10))
        let intents = r.apply(.joinedSpace(10, pid: 100, space: 1))
        #expect(intents == [])
        #expect(r.windows[10] == nil)
    }

    /// Issue 11: an app (Bitwarden) closes its window and later reopens it with the same id.
    @Test func appearedAfterGoneCreatesTheRecordAgain() {
        var r = registry()
        addWindow(&r, 10)
        _ = r.apply(.gone(10))
        #expect(r.apply(.appeared(10, pid: 100, space: 1)) == [])
        #expect(r.windows[10]?.pid == 100)
        #expect(r.windows[10]?.facts == nil)
        #expect(r.apply(.described(10, WindowFacts())) == [.insert(10, into: SpaceKey(display: laptopUUID, space: 1))])
    }

    @Test func aWindowThatCameBackTakesItsEventsAgain() {
        var r = registry()
        addWindow(&r, 10)
        applyAll(&r, [.gone(10), .appeared(10, pid: 100, space: 1), .described(10, WindowFacts())])
        _ = r.apply(.minimised(10))
        #expect(r.windows[10]?.isMinimised == true)
    }

    @Test func aWindowThatCameBackIsTombstonedAgainWhenGone() {
        var r = registry()
        addWindow(&r, 10)
        applyAll(&r, [.gone(10), .appeared(10, pid: 100, space: 1), .described(10, WindowFacts())])
        #expect(r.apply(.gone(10)) == [.remove(10)])
        #expect(r.apply(.joinedSpace(10, pid: 100, space: 1)) == [])
        #expect(r.windows[10] == nil)
    }

    @Test func otherEventsAfterGoneStillDoNotBringTheWindowBack() {
        var r = registry()
        addWindow(&r, 10)
        _ = r.apply(.gone(10))
        applyAll(&r, [.described(10, WindowFacts()), .orderedIn(10), .restored(10)])
        #expect(r.windows[10] == nil)
    }

    @Test func aDuplicateGoneIsANoOp() {
        var r = registry()
        addWindow(&r, 10)
        _ = r.apply(.gone(10))
        #expect(r.apply(.gone(10)) == [])
    }

    @Test func goneForAnUnknownWindowBlocksALateJoinedSpace() {
        var r = registry()
        applyAll(&r, [.gone(10), .joinedSpace(10, pid: 100, space: 1)])
        #expect(r.windows[10] == nil)
    }

    @Test func goneOfACarriedWindowRemovesItFromItsStrip() {
        var r = registry()
        addWindow(&r, 10)
        _ = r.apply(.leftSpace(10, space: 1))
        #expect(r.apply(.gone(10)) == [.remove(10)])
    }

    @Test func goneOnlyAffectsThatWindow() {
        var r = registry()
        addWindow(&r, 10)
        addWindow(&r, 11)
        _ = r.apply(.gone(10))
        #expect(r.windows[11]?.placement == laptopKey(1))
    }
}

@Suite struct RegistryAppTests {
    @Test func appLaunchedStoresTheAppRecord() {
        var r = registry()
        _ = r.apply(.appLaunched(pid: 100, bundleID: "com.apple.finder", name: "Finder"))
        #expect(r.apps[100]?.bundleID == "com.apple.finder")
        #expect(r.apps[100]?.name == "Finder")
        #expect(r.apps[100]?.isHidden == false)
    }

    @Test func appHiddenAndShownToggleTheFlag() {
        var r = registry()
        _ = r.apply(.appLaunched(pid: 100, bundleID: nil, name: nil))
        _ = r.apply(.appHidden(pid: 100))
        #expect(r.apps[100]?.isHidden == true)
        _ = r.apply(.appShown(pid: 100))
        #expect(r.apps[100]?.isHidden == false)
    }

    @Test func appTerminatedRemovesEveryWindowOfThePidAndEmitsRemovesByWid() {
        var r = registry()
        _ = r.apply(.appLaunched(pid: 100, bundleID: nil, name: nil))
        addWindow(&r, 12, pid: 100)
        addWindow(&r, 11, pid: 100)
        addWindow(&r, 13, pid: 100, facts: nil)
        addWindow(&r, 20, pid: 200)
        let intents = r.apply(.appTerminated(pid: 100))
        #expect(intents == [.remove(11), .remove(12)])
        #expect(Set(r.windows.keys) == [20])
        #expect(r.apps[100] == nil)
    }

    @Test func aTerminatedAppsWindowsAreTombstoned() {
        var r = registry()
        addWindow(&r, 10, pid: 100)
        _ = r.apply(.appTerminated(pid: 100))
        #expect(r.apply(.joinedSpace(10, pid: 100, space: 1)) == [])
        #expect(r.windows[10] == nil)
    }

    @Test func appActivatedSetsTheFrontApp() {
        var r = registry()
        _ = r.apply(.appLaunched(pid: 100, bundleID: nil, name: nil))
        _ = r.apply(.appActivated(pid: 100))
        #expect(r.frontApp == 100)
    }

    @Test func focusedSetsTheFocusedWindowWhenKnown() {
        var r = registry()
        addWindow(&r, 10)
        _ = r.apply(.focused(10))
        #expect(r.focused == 10)
    }

    @Test func focusedForAnUnknownWindowIsIgnored() {
        var r = registry()
        addWindow(&r, 10)
        _ = r.apply(.focused(10))
        _ = r.apply(.focused(99))
        #expect(r.focused == 10)
    }
}

@Suite struct RegistrySpaceMoveTests {
    @Test func leftSpaceOfTheCurrentSpaceCarriesTheWindowWithoutIntents() {
        var r = registry()
        addWindow(&r, 10)
        let intents = r.apply(.leftSpace(10, space: 1))
        #expect(intents == [])
        #expect(r.windows[10]?.isCarried == true)
        #expect(r.windows[10]?.space == 1)
        #expect(r.windows[10]?.placement == laptopKey(1))
    }

    @Test func leftSpaceOfAnotherSpaceIsIgnored() {
        var r = registry()
        addWindow(&r, 10)
        let intents = r.apply(.leftSpace(10, space: 83))
        #expect(intents == [])
        #expect(r.windows[10]?.isCarried == false)
    }

    @Test func leftSpaceForAnUnknownWindowIsIgnored() {
        var r = registry()
        #expect(r.apply(.leftSpace(10, space: 1)) == [])
        #expect(r.windows[10] == nil)
    }

    @Test func carryThenJoinedSpaceOfANewSpaceRemovesAndInserts() {
        var r = registry()
        addWindow(&r, 10)
        _ = r.apply(.leftSpace(10, space: 1))
        let intents = r.apply(.joinedSpace(10, pid: nil, space: 83))
        #expect(intents == [.remove(10), .insert(10, into: laptopKey(83))])
        #expect(r.windows[10]?.isCarried == false)
        #expect(r.windows[10]?.space == 83)
        #expect(r.windows[10]?.placement == laptopKey(83))
    }

    @Test func carryThenDropBackOnTheSameSpaceEmitsNothing() {
        var r = registry()
        addWindow(&r, 10)
        _ = r.apply(.leftSpace(10, space: 1))
        let intents = r.apply(.joinedSpace(10, pid: nil, space: 1))
        #expect(intents == [])
        #expect(r.windows[10]?.isCarried == false)
        #expect(r.windows[10]?.placement == laptopKey(1))
    }

    @Test func carryToAnotherDisplayMovesTheStrip() {
        var r = registry()
        addWindow(&r, 10)
        _ = r.apply(.leftSpace(10, space: 1))
        let intents = r.apply(.joinedSpace(10, pid: nil, space: 72))
        #expect(intents == [.remove(10), .insert(10, into: dellKey(72))])
    }

    @Test func missionControlOrderNewThenOldMovesOnceAndIsNotCarried() {
        var r = registry()
        addWindow(&r, 10)
        let joined = r.apply(.joinedSpace(10, pid: nil, space: 83))
        let left = r.apply(.leftSpace(10, space: 1))
        #expect(joined == [.remove(10), .insert(10, into: laptopKey(83))])
        #expect(left == [])
        #expect(r.windows[10]?.isCarried == false)
        #expect(r.windows[10]?.space == 83)
    }

    @Test func aCarriedWindowOfAnotherAppIsUnaffected() {
        var r = registry()
        addWindow(&r, 10)
        addWindow(&r, 11)
        _ = r.apply(.leftSpace(10, space: 1))
        #expect(r.windows[11]?.isCarried == false)
    }
}

@Suite struct RegistryPlacementTests {
    private struct Case: Sendable, CustomTestStringConvertible {
        let name: String
        let facts: WindowFacts?
        let space: UInt64
        var testDescription: String { name }
    }

    private static let cases = [
        Case(name: "undescribed", facts: nil, space: 1),
        Case(name: "floating", facts: dialog, space: 1),
        Case(name: "minimised facts", facts: WindowFacts(isMinimised: true), space: 1),
        Case(name: "full-screen facts", facts: WindowFacts(isFullScreen: true), space: 1),
        Case(name: "full-screen Space", facts: WindowFacts(), space: 90),
        Case(name: "unresolvable Space", facts: WindowFacts(), space: 999),
    ]

    @Test(arguments: cases)
    private func hasNoPlacementAndNoIntents(_ c: Case) {
        var r = registry()
        let intents = addWindow(&r, 10, space: c.space, facts: c.facts)
        #expect(intents == [])
        #expect(r.windows[10]?.placement == nil)
    }

    @Test func aWindowOnTheOtherDisplayIsPlacedThere() {
        var r = registry()
        #expect(addWindow(&r, 10, space: 68) == [.insert(10, into: dellKey(68))])
    }

    @Test func aWindowWithoutASpaceIsNotPlaced() {
        var r = registry()
        #expect(addWindow(&r, 10, space: nil) == [])
    }

    @Test func minimisedRemovesTheWindowFromItsStrip() {
        var r = registry()
        addWindow(&r, 10)
        #expect(r.apply(.minimised(10)) == [.remove(10)])
        #expect(r.windows[10]?.isMinimised == true)
        #expect(r.windows[10]?.placement == nil)
    }

    @Test func restoredInsertsItAgain() {
        var r = registry()
        addWindow(&r, 10)
        _ = r.apply(.minimised(10))
        #expect(r.apply(.restored(10)) == [.insert(10, into: laptopKey(1))])
        #expect(r.windows[10]?.isMinimised == false)
    }

    @Test func describedWithAMinimisedFactStoresMinimisedAndPlacesNothing() {
        var r = registry()
        addWindow(&r, 10, facts: nil)
        let intents = r.apply(.described(10, WindowFacts(isMinimised: true)))
        #expect(intents == [])
        #expect(r.windows[10]?.isMinimised == true)
    }

    @Test func fullScreenFactRemovesAPlacedWindow() {
        var r = registry()
        addWindow(&r, 10)
        #expect(r.apply(.described(10, WindowFacts(isFullScreen: true))) == [.remove(10)])
    }

    @Test func leavingFullScreenInsertsAgain() {
        var r = registry()
        addWindow(&r, 10)
        _ = r.apply(.described(10, WindowFacts(isFullScreen: true)))
        #expect(r.apply(.described(10, WindowFacts())) == [.insert(10, into: laptopKey(1))])
    }

    @Test(arguments: [
        WindowEvent.transitionBegan(1), .transitionEnded(1),
        .displayReconfigurationBegan, .displayReconfigurationEnded,
    ])
    func transitionsAndDisplaySignalsChangeNoPlacement(_ event: WindowEvent) {
        var r = registry()
        addWindow(&r, 10)
        #expect(r.apply(event) == [])
        #expect(r.windows[10]?.placement == laptopKey(1))
    }

    @Test func movedStoresTheFrameAndEmitsNothing() {
        var r = registry()
        addWindow(&r, 10)
        let frame = CGRect(x: 10, y: 20, width: 300, height: 200)
        #expect(r.apply(.moved(10, frame: frame)) == [])
        #expect(r.windows[10]?.frame == frame)
    }

    @Test func resizedStoresTheFrameAndEmitsNothing() {
        var r = registry()
        addWindow(&r, 10)
        let frame = CGRect(x: 10, y: 20, width: 640, height: 480)
        #expect(r.apply(.resized(10, frame: frame)) == [])
        #expect(r.windows[10]?.frame == frame)
    }

    @Test func titleChangedStoresTheTitle() {
        var r = registry()
        addWindow(&r, 10)
        #expect(r.apply(.titleChanged(10, "New title")) == [])
        #expect(r.windows[10]?.title == "New title")
    }
}

@Suite struct RegistryDescribedTests {
    @Test func describedStoresFactsTitleAndFrame() {
        var r = registry()
        let frame = CGRect(x: 1, y: 2, width: 3, height: 4)
        let facts = WindowFacts(title: "Doc", frame: frame)
        addWindow(&r, 10, facts: facts)
        #expect(r.windows[10]?.facts == facts)
        #expect(r.windows[10]?.title == "Doc")
        #expect(r.windows[10]?.frame == frame)
    }

    @Test func describedAsFloatingDecidesAndEmitsNothing() {
        var r = registry()
        #expect(addWindow(&r, 10, facts: dialog) == [])
        #expect(r.windows[10]?.decision == .float(.subrole("AXDialog")))
    }

    @Test func aNewReadReclassifiesAManagedWindow() {
        var r = registry()
        addWindow(&r, 10)
        #expect(r.apply(.described(10, dialog)) == [.remove(10)])
        #expect(r.windows[10]?.decision == .float(.subrole("AXDialog")))
    }

    @Test func aReadWhileMinimisedDoesNotReclassifyADecidedWindow() {
        var r = registry()
        addWindow(&r, 10)
        _ = r.apply(.minimised(10))
        #expect(r.apply(.described(10, minimisedDialog)) == [])
        #expect(r.windows[10]?.decision == .manage)
        #expect(r.windows[10]?.facts == minimisedDialog)
    }

    @Test func theUnchangedDecisionPlacesTheWindowOnRestore() {
        var r = registry()
        addWindow(&r, 10)
        _ = r.apply(.minimised(10))
        _ = r.apply(.described(10, minimisedDialog))
        #expect(r.apply(.restored(10)) == [.insert(10, into: laptopKey(1))])
    }

    @Test func aReadWhileTheAppIsHiddenDoesNotReclassifyADecidedWindow() {
        var r = registry()
        _ = r.apply(.appLaunched(pid: 100, bundleID: nil, name: nil))
        addWindow(&r, 10)
        _ = r.apply(.appHidden(pid: 100))
        #expect(r.apply(.described(10, dialog)) == [])
        #expect(r.windows[10]?.decision == .manage)
    }

    @Test func aReadWhileMinimisedStillDecidesAnUndescribedWindow() {
        var r = registry()
        addWindow(&r, 10, facts: nil)
        _ = r.apply(.minimised(10))
        _ = r.apply(.described(10, dialog))
        #expect(r.windows[10]?.decision == .float(.subrole("AXDialog")))
    }

    @Test func aReadWhileTheAppIsHiddenStillDecidesAnUndescribedWindow() {
        var r = registry()
        _ = r.apply(.appLaunched(pid: 100, bundleID: nil, name: nil))
        addWindow(&r, 10, facts: nil)
        _ = r.apply(.appHidden(pid: 100))
        _ = r.apply(.described(10, dialog))
        #expect(r.windows[10]?.decision == .float(.subrole("AXDialog")))
    }

    @Test func aReadAfterTheAppIsShownReclassifies() {
        var r = registry()
        _ = r.apply(.appLaunched(pid: 100, bundleID: nil, name: nil))
        addWindow(&r, 10)
        _ = r.apply(.appHidden(pid: 100))
        _ = r.apply(.appShown(pid: 100))
        #expect(r.apply(.described(10, dialog)) == [.remove(10)])
    }
}

@Suite struct RegistryExceptionAppTests {
    private let exception = Admission(floatingApps: ["com.example.exception"])

    @Test func appLaunchedAfterDescribedReDecidesWithTheBundleID() {
        var r = registry(admission: exception)
        addWindow(&r, 10)
        let intents = r.apply(.appLaunched(pid: 100, bundleID: "com.example.exception", name: nil))
        #expect(intents == [.remove(10)])
        #expect(r.windows[10]?.decision == .float(.appException))
    }

    @Test func appLaunchedBeforeDescribedFloatsOnTheFirstRead() {
        var r = registry(admission: exception)
        _ = r.apply(.appLaunched(pid: 100, bundleID: "com.example.exception", name: nil))
        #expect(addWindow(&r, 10) == [])
        #expect(r.windows[10]?.decision == .float(.appException))
    }

    @Test func appLaunchedWithAnotherBundleKeepsTheWindowManaged() {
        var r = registry(admission: exception)
        addWindow(&r, 10)
        #expect(r.apply(.appLaunched(pid: 100, bundleID: "com.example.other", name: nil)) == [])
        #expect(r.windows[10]?.decision == .manage)
    }

    @Test func appLaunchedOnlyReDecidesThatPidsWindows() {
        var r = registry(admission: exception)
        addWindow(&r, 10, pid: 100)
        addWindow(&r, 11, pid: 200)
        _ = r.apply(.appLaunched(pid: 100, bundleID: "com.example.exception", name: nil))
        #expect(r.windows[11]?.decision == .manage)
    }

    @Test func appLaunchedWhileMinimisedDoesNotReDecide() {
        var r = registry(admission: exception)
        addWindow(&r, 10)
        _ = r.apply(.minimised(10))
        _ = r.apply(.appLaunched(pid: 100, bundleID: "com.example.exception", name: nil))
        #expect(r.windows[10]?.decision == .manage)
    }
}

@Suite struct RegistryTopologyTests {
    @Test func theFirstReadSetsTheActiveSpaceOfEachDisplayInOrder() {
        var r = Registry()
        let intents = r.apply(.spacesRead(initialTopology))
        #expect(intents == [.setActiveSpace(1, on: laptopUUID), .setActiveSpace(72, on: dellUUID)])
        #expect(r.displays == initialTopology)
    }

    @Test func anUnchangedReadEmitsNothing() {
        var r = registry()
        #expect(r.apply(.spacesRead(initialTopology)) == [])
    }

    @Test func aChangedCurrentSpaceEmitsSetActiveSpace() {
        var r = registry()
        var topology = initialTopology
        topology[0].current = 83
        #expect(r.apply(.spacesRead(topology)) == [.setActiveSpace(83, on: laptopUUID)])
    }

    @Test func aVanishedSpaceIsRemovedAndItsWindowsLeaveTheStrip() {
        var r = registry()
        addWindow(&r, 10, space: 68)
        var topology = initialTopology
        topology[1].spaces = [72]
        let intents = r.apply(.spacesRead(topology))
        #expect(intents == [.remove(10), .removeSpace(dellKey(68))])
        #expect(r.windows[10]?.placement == nil)
    }

    @Test func aReturningSpaceInsertsItsWindowsAgain() {
        var r = registry()
        addWindow(&r, 10, space: 68)
        var shrunk = initialTopology
        shrunk[1].spaces = [72]
        _ = r.apply(.spacesRead(shrunk))
        #expect(r.apply(.spacesRead(initialTopology)) == [.insert(10, into: dellKey(68))])
    }

    @Test func aVanishedDisplayRemovesAllItsSpaces() {
        var r = registry()
        let intents = r.apply(.spacesRead([initialTopology[0]]))
        #expect(intents == [.removeSpace(dellKey(72)), .removeSpace(dellKey(68))])
        #expect(r.displays == [initialTopology[0]])
    }

    @Test func aSpaceThatMovesToAnotherDisplayRemovesAndInsertsTheWindow() {
        var r = registry()
        addWindow(&r, 10, space: 68)
        var topology = initialTopology
        topology[0].spaces = [1, 83, 90, 68]
        topology[1].spaces = [72]
        let intents = r.apply(.spacesRead(topology))
        #expect(windowIntents(intents, 10) == [.remove(10), .insert(10, into: laptopKey(68))])
        #expect(r.windows[10]?.placement == laptopKey(68))
    }

    @Test func oneReadOrdersRemovesRemoveSpacesSetActivesThenInserts() {
        var r = registry()
        addWindow(&r, 3, space: 68)
        addWindow(&r, 2, space: 72)
        addWindow(&r, 20, space: 200)
        addWindow(&r, 10, space: 200)
        let topology = [DisplaySpaces(display: laptopUUID, current: 83, spaces: [1, 83, 90, 200], fullScreen: [90])]
        let intents = r.apply(.spacesRead(topology))
        #expect(intents == [
            .remove(2), .remove(3),
            .removeSpace(dellKey(72)), .removeSpace(dellKey(68)),
            .setActiveSpace(83, on: laptopUUID),
            .insert(10, into: laptopKey(200)), .insert(20, into: laptopKey(200)),
        ])
    }

    @Test func activeSpaceChangedForAKnownDisplayEmitsSetActiveSpace() {
        var r = registry()
        let intents = r.apply(.activeSpaceChanged(display: laptopUUID, space: 83))
        #expect(intents == [.setActiveSpace(83, on: laptopUUID)])
        #expect(r.displays[0].current == 83)
    }

    @Test func activeSpaceChangedForAnUnknownDisplayIsIgnored() {
        var r = registry()
        #expect(r.apply(.activeSpaceChanged(display: "NOPE", space: 5)) == [])
        #expect(r.displays == initialTopology)
    }

    @Test func activeSpaceChangedToTheCurrentSpaceEmitsNothing() {
        var r = registry()
        #expect(r.apply(.activeSpaceChanged(display: laptopUUID, space: 1)) == [])
    }
}

@Suite struct RegistryWorkspacesTests {
    private func start() -> (Registry, Workspaces) {
        var r = Registry()
        var ws = workspacesWithBothDisplays()
        ws.apply(r.apply(.spacesRead(initialTopology)))
        return (r, ws)
    }

    @Test func intentsBuildTheActiveSpacesAndStrips() {
        var (r, ws) = start()
        ws.apply(addWindow(&r, 10))
        ws.apply(addWindow(&r, 11, space: 68))
        #expect(ws.activeSpace(on: laptopUUID) == 1)
        #expect(ws.activeSpace(on: dellUUID) == 72)
        #expect(ws.tile(laptopKey(1))?.windows == [10])
        #expect(ws.space(of: 11) == dellKey(68))
    }

    @Test func aSpaceMoveMovesTheWindowBetweenStrips() {
        var (r, ws) = start()
        ws.apply(addWindow(&r, 10))
        ws.apply(r.apply(.leftSpace(10, space: 1)))
        ws.apply(r.apply(.joinedSpace(10, pid: nil, space: 83)))
        #expect(ws.space(of: 10) == laptopKey(83))
        #expect(ws.tile(laptopKey(1))?.windows == [])
    }

    @Test func minimiseAndRestoreLeaveAndEnterTheStrip() {
        var (r, ws) = start()
        ws.apply(addWindow(&r, 10))
        ws.apply(r.apply(.minimised(10)))
        #expect(ws.space(of: 10) == nil)
        ws.apply(r.apply(.restored(10)))
        #expect(ws.space(of: 10) == laptopKey(1))
    }

    @Test func aVanishedDisplayDropsItsStripsAndMovesNoWindowsIntoThem() {
        var (r, ws) = start()
        ws.apply(addWindow(&r, 10, space: 68))
        ws.apply(r.apply(.spacesRead([initialTopology[0]])))
        #expect(ws.space(of: 10) == nil)
        #expect(ws.tile(dellKey(68)) == nil)
        #expect(ws.activeSpace(on: dellUUID) == nil)
    }

    @Test func goneRemovesTheWindowFromItsStrip() {
        var (r, ws) = start()
        ws.apply(addWindow(&r, 10))
        ws.apply(r.apply(.gone(10)))
        #expect(ws.space(of: 10) == nil)
    }
}

@Suite struct RegistryDumpTests {
    private func dumpRegistry() -> Registry {
        let topology = [
            DisplaySpaces(display: laptopUUID, current: 1, spaces: [1, 83], fullScreen: [83]),
            DisplaySpaces(display: dellUUID, current: 68, spaces: [72, 68]),
        ]
        var r = registry(topology: topology)
        _ = r.apply(.appLaunched(pid: 100, bundleID: "com.apple.finder", name: "Finder"))
        _ = r.apply(.appLaunched(pid: 200, bundleID: "com.example.app", name: nil))
        addWindow(&r, 10, pid: 100, space: 1, facts: WindowFacts(title: "Docs"))
        addWindow(&r, 11, pid: 200, space: 1, facts: WindowFacts(subrole: "AXDialog", title: "Prefs"))
        _ = r.apply(.minimised(11))
        addWindow(&r, 12, pid: 300, space: 83, facts: nil)
        addWindow(&r, 13, pid: 100, space: 68, facts: WindowFacts(title: "Moving"))
        _ = r.apply(.leftSpace(13, space: 68))
        addWindow(&r, 14, pid: 100, space: 999)
        return r
    }

    @Test func dumpMatchesTheFormat() {
        let expected = """
            laptop
              Space 1 (1) active
                10 Finder (com.apple.finder) managed "Docs"
                11 com.example.app floating (subrole AXDialog) minimised "Prefs"
              Space 2 (83) full screen
                12 pid 300 undescribed ""
            10C63F6F-E513-6225-0857-D6964E3302DB
              Space 1 (72)
              Space 2 (68) active
                13 Finder (com.apple.finder) managed carried "Moving"
            Unknown Space
                14 Finder (com.apple.finder) managed ""
            """
        #expect(dumpRegistry().dump(displayNames: [laptopUUID: "laptop"]) == expected)
    }

    @Test func dumpShowsAnAppWithoutAnIDByNameOnly() {
        var r = registry(topology: [initialTopology[0]])
        _ = r.apply(.appLaunched(pid: 100, bundleID: nil, name: "Plain"))
        addWindow(&r, 10)
        #expect(r.dump().split(separator: "\n")[2] == Substring("    10 Plain managed \"\""))
    }

    @Test func dumpShowsAnAppWithoutANameByIDOnly() {
        var r = registry(topology: [initialTopology[0]])
        _ = r.apply(.appLaunched(pid: 100, bundleID: "com.x.y", name: nil))
        addWindow(&r, 10)
        #expect(r.dump().split(separator: "\n")[2] == Substring("    10 com.x.y managed \"\""))
    }

    @Test func dumpHasNoUnknownSectionWhenEveryWindowResolves() {
        var r = registry()
        addWindow(&r, 10)
        #expect(!r.dump().contains("Unknown Space"))
    }

    @Test func dumpUsesTheUUIDWithoutADisplayName() {
        let lines = registry().dump().split(separator: "\n")
        #expect(lines.first == Substring(laptopUUID))
    }

    @Test func dumpOfAnEmptyRegistryIsEmpty() {
        #expect(Registry().dump() == "")
    }

    @Test(arguments: [
        (WindowFacts(), "com.x", "app exception"),
        (WindowFacts(role: "AXSheet"), "com.y", "role AXSheet"),
        (WindowFacts(role: nil), "com.y", "role -"),
        (WindowFacts(subrole: "AXDialog"), "com.y", "subrole AXDialog"),
        (WindowFacts(subrole: nil), "com.y", "subrole -"),
        (WindowFacts(hasZoomButton: false), "com.y", "no zoom button"),
        (WindowFacts(layer: 3), "com.y", "layer 3"),
    ])
    func dumpPrintsTheFloatReason(facts: WindowFacts, bundle: String, reason: String) {
        var r = registry(topology: [initialTopology[0]], admission: Admission(floatingApps: ["com.x"]))
        _ = r.apply(.appLaunched(pid: 100, bundleID: bundle, name: nil))
        addWindow(&r, 10, facts: facts)
        let line = r.dump().split(separator: "\n")[2]
        #expect(line == Substring("    10 \(bundle) floating (\(reason)) \"\""))
    }
}
