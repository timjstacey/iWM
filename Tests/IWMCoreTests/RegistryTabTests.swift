import Testing
import CoreGraphics
import IWMCore

// Tabs (816 then 1326 for the window's own Space), the Space-switch 816/815, and refused resizes.

/// A registry with managed window 10 on laptop Space 1.
private func withWindow() -> Registry {
    var r = registry()
    addWindow(&r, 10)
    return r
}

/// Managed window 10 that has been ordered out and has left its own Space: a hidden tab.
private func withHiddenTab() -> Registry {
    var r = withWindow()
    applyAll(&r, [.orderedOut(10), .leftSpace(10, space: 1)])
    return r
}

@Suite struct RegistryNewFlagsTests {
    @Test func aNewRecordHasAllThreeFlagsClear() {
        let r = withWindow()
        #expect(r.windows[10]?.isOrderedOut == false)
        #expect(r.windows[10]?.isTabHidden == false)
        #expect(r.windows[10]?.isResizeRefused == false)
    }
}

@Suite struct RegistryOrderedTests {
    @Test func orderedOutSetsTheFlag() {
        var r = withWindow()
        _ = r.apply(.orderedOut(10))
        #expect(r.windows[10]?.isOrderedOut == true)
    }

    @Test func orderedOutAloneChangesNothingElse() {
        var r = withWindow()
        let before = r.windows[10]
        let intents = r.apply(.orderedOut(10))
        var expected = before
        expected?.isOrderedOut = true
        #expect(intents == [])
        #expect(r.windows[10] == expected)
    }

    @Test func orderedInClearsTheFlag() {
        var r = withWindow()
        applyAll(&r, [.orderedOut(10), .orderedIn(10)])
        #expect(r.windows[10]?.isOrderedOut == false)
    }

    @Test func aSpaceSwitchAwayAndBackEmitsNothing() {
        var r = withWindow()
        let intents = applyAll(&r, [.orderedOut(10), .orderedIn(10)])
        #expect(intents == [])
        #expect(r.windows[10]?.placement == laptopKey(1))
    }

    @Test func orderedInRestoresAMinimisedWindow() {
        var r = withWindow()
        _ = r.apply(.minimised(10))
        let intents = r.apply(.orderedIn(10))
        #expect(r.windows[10]?.isMinimised == false)
        #expect(intents == [.insert(10, into: laptopKey(1))])
    }

    @Test func orderedInLeavesAWindowThatIsNotMinimisedAlone() {
        var r = withWindow()
        let before = r.windows[10]
        let intents = r.apply(.orderedIn(10))
        #expect(intents == [])
        #expect(r.windows[10] == before)
    }

    @Test(arguments: [WindowEvent.orderedOut(10), .orderedIn(10), .resizeRefused(10)])
    func eventsForAnUnknownWindowCreateNothing(event: WindowEvent) {
        var r = registry()
        let intents = r.apply(event)
        #expect(intents == [])
        #expect(r.windows.isEmpty)
    }

    @Test(arguments: [WindowEvent.orderedOut(10), .orderedIn(10), .resizeRefused(10)])
    func eventsForAGoneWindowAreIgnored(event: WindowEvent) {
        var r = withWindow()
        _ = r.apply(.gone(10))
        let before = r
        let intents = r.apply(event)
        #expect(intents == [])
        #expect(r == before)
    }
}

@Suite struct RegistryHiddenTabTests {
    @Test func aLeaveOfTheOwnSpaceAfterOrderedOutHidesTheTab() {
        let r = withHiddenTab()
        #expect(r.windows[10]?.isTabHidden == true)
        #expect(r.windows[10]?.isCarried == false)
    }

    @Test func aHiddenTabLeavesItsStrip() {
        var r = withWindow()
        let intents = applyAll(&r, [.orderedOut(10), .leftSpace(10, space: 1)])
        #expect(intents == [.remove(10)])
        #expect(r.windows[10]?.placement == nil)
    }

    @Test func aLeaveOfTheOwnSpaceWithoutOrderedOutIsStillACarry() {
        var r = withWindow()
        let intents = r.apply(.leftSpace(10, space: 1))
        #expect(r.windows[10]?.isCarried == true)
        #expect(r.windows[10]?.isTabHidden == false)
        #expect(intents == [])
    }

    @Test func aLeaveOfAnotherSpaceAfterOrderedOutIsIgnored() {
        var r = withWindow()
        let intents = applyAll(&r, [.orderedOut(10), .leftSpace(10, space: 83)])
        #expect(r.windows[10]?.isTabHidden == false)
        #expect(r.windows[10]?.isCarried == false)
        #expect(intents == [])
    }

    /// An 816 whose 815 was missed must not turn a later title-bar move into a hidden tab.
    @Test func joiningASpaceClearsAStaleOrderedOutFlag() {
        var r = withWindow()
        applyAll(&r, [.orderedOut(10), .joinedSpace(10, pid: nil, space: 1)])
        #expect(r.windows[10]?.isOrderedOut == false)
        let intents = r.apply(.leftSpace(10, space: 1))
        #expect(r.windows[10]?.isCarried == true)
        #expect(r.windows[10]?.isTabHidden == false)
        #expect(intents == [])
    }

    @Test func restoredClearsAStaleOrderedOutFlag() {
        var r = withWindow()
        applyAll(&r, [.minimised(10), .orderedOut(10), .restored(10)])
        #expect(r.windows[10]?.isOrderedOut == false)
    }

    /// A real hidden tab never gets 815; a window that does is on screen again and must not stay out.
    @Test func orderedInClearsTheHiddenFlagAndReinserts() {
        var r = withHiddenTab()
        let intents = r.apply(.orderedIn(10))
        #expect(r.windows[10]?.isTabHidden == false)
        #expect(intents == [.insert(10, into: laptopKey(1))])
    }

    @Test func joiningTheSpaceAgainClearsTheHiddenFlagAndReinserts() {
        var r = withHiddenTab()
        let intents = r.apply(.joinedSpace(10, pid: nil, space: 1))
        #expect(r.windows[10]?.isTabHidden == false)
        #expect(intents == [.insert(10, into: laptopKey(1))])
    }
}

@Suite struct RegistryResizeRefusedTests {
    @Test func resizeRefusedSetsTheFlagAndFloatsTheWindow() {
        var r = withWindow()
        _ = r.apply(.resizeRefused(10))
        #expect(r.windows[10]?.isResizeRefused == true)
        #expect(r.windows[10]?.decision == .float(.resizeRefused))
    }

    @Test func resizeRefusedRemovesTheWindowFromItsStrip() {
        var r = withWindow()
        let intents = r.apply(.resizeRefused(10))
        #expect(intents == [.remove(10)])
        #expect(r.windows[10]?.placement == nil)
    }

    @Test func aLaterDescriptionDoesNotChangeTheDecision() {
        var r = withWindow()
        applyAll(&r, [.resizeRefused(10), .described(10, WindowFacts())])
        #expect(r.windows[10]?.decision == .float(.resizeRefused))
        #expect(r.windows[10]?.placement == nil)
    }

    @Test func aLaterAppLaunchDoesNotChangeTheDecision() {
        var r = withWindow()
        applyAll(&r, [.resizeRefused(10), .appLaunched(pid: 100, bundleID: "com.example.app", name: "App")])
        #expect(r.windows[10]?.decision == .float(.resizeRefused))
    }

    @Test func aRefusalBeforeTheFirstDescriptionStillSticks() {
        var r = registry()
        addWindow(&r, 10, facts: nil)
        applyAll(&r, [.resizeRefused(10), .described(10, WindowFacts())])
        #expect(r.windows[10]?.decision == .float(.resizeRefused))
        #expect(r.windows[10]?.placement == nil)
    }
}

@Suite struct RegistryTabDumpTests {
    private func line(_ r: Registry) -> Substring? {
        r.dump().split(separator: "\n").first { $0.hasPrefix("    10 ") }
    }

    @Test func dumpPrintsResizeRefused() {
        var r = withWindow()
        _ = r.apply(.resizeRefused(10))
        #expect(line(r) == Substring("    10 pid 100 floating (resize refused) \"\""))
    }

    @Test func dumpPrintsHiddenTabAfterTheDecision() {
        #expect(line(withHiddenTab()) == Substring("    10 pid 100 managed hidden tab \"\""))
    }

    @Test func dumpPrintsHiddenTabAfterMinimised() {
        var r = withHiddenTab()
        _ = r.apply(.minimised(10))
        #expect(line(r) == Substring("    10 pid 100 managed minimised hidden tab \"\""))
    }
}
