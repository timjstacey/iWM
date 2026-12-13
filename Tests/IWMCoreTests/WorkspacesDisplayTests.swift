import Testing
import CoreGraphics
import IWMCore

private let a1 = SpaceKey(display: "A", space: 1)
private let a5 = SpaceKey(display: "A", space: 5)
private let b2 = SpaceKey(display: "B", space: 2)
private let c1 = SpaceKey(display: "C", space: 1)
private let d4 = SpaceKey(display: "D", space: 4)

/// Displays "B" then "A" (set up in that order), each with the laptop viewport and one active Space.
private func bothDisplays() -> Workspaces {
    var ws = Workspaces()
    ws.setViewport(laptopViewport, for: "B")
    ws.setViewport(laptopViewport, for: "A")
    ws.setActiveSpace(1, on: "A")
    ws.setActiveSpace(2, on: "B")
    return ws
}

/// Inserts or appends, as the case asks.
@discardableResult
private func place(_ ws: inout Workspaces, _ window: WindowID, into key: SpaceKey, viaInsert: Bool) -> Bool {
    guard !viaInsert else { return ws.insert(window, into: key) }
    return ws.append(window, into: key)
}

@Suite struct WorkspacesAppendTests {
    @Test func appendPutsTheWindowAtTheBottomOfTheStackAndKeepsFocus() {
        var ws = bothDisplays()
        fill(&ws, a1, [1, 2, 3])
        ws.focus(2)
        let result = ws.append(9, into: a1)
        #expect(result)
        #expect(ws.tile(a1)?.windows == [1, 2, 3, 9])
        #expect(ws.tile(a1)?.focused == 2)
        #expect(ws.space(of: 9) == a1)
    }

    @Test func appendCreatesTheTileOnFirstSight() {
        var ws = bothDisplays()
        let result = ws.append(9, into: a5)
        #expect(result)
        #expect(ws.tile(a5)?.master == 9)
        #expect(ws.tile(a5)?.focused == 9)
    }

    @Test func appendWithoutAViewportIsFalseButQueuesTheWindow() {
        var ws = bothDisplays()
        let result = ws.append(9, into: c1)
        #expect(!result)
        #expect(ws.space(of: 9) == nil)
        #expect(ws.pendingWindows == [c1: [9]])
    }

    @Test(arguments: [SpaceKey(display: "A", space: 1), SpaceKey(display: "A", space: 5), SpaceKey(display: "B", space: 2)])
    func appendOfAWindowInAnyTileIsAFalseNoOp(target: SpaceKey) {
        var ws = bothDisplays()
        fill(&ws, a1, [1])
        fill(&ws, b2, [2])
        let before = ws
        let result = ws.append(1, into: target)
        #expect(!result)
        #expect(ws == before)
    }

    @Test func applyAppendIntentAppendsTheWindow() {
        var ws = bothDisplays()
        fill(&ws, a1, [1, 2])
        ws.focus(1)
        ws.apply([.append(9, into: a1)])
        #expect(ws.tile(a1)?.windows == [1, 2, 9])
        #expect(ws.tile(a1)?.focused == 1)
    }

    @Test func applyInsertIntentFocusesTheWindow() {
        var ws = bothDisplays()
        fill(&ws, a1, [1, 2])
        ws.focus(1)
        ws.apply([.insert(9, into: a1)])
        #expect(ws.tile(a1)?.focused == 9)
    }

    @Test func applyAppendIntentOfAPlacedWindowChangesNothing() {
        var ws = bothDisplays()
        fill(&ws, a1, [1, 2])
        let before = ws
        ws.apply([.append(1, into: b2)])
        #expect(ws == before)
    }
}

@Suite struct WorkspacesRemoveDisplayTests {
    /// "A" holds Space 5 (inserted first) and Space 1; "B" holds Space 2.
    private func filled() -> Workspaces {
        var ws = bothDisplays()
        fill(&ws, a5, [5, 6])
        fill(&ws, a1, [1, 2])
        fill(&ws, b2, [3])
        return ws
    }

    @Test func returnsTheWindowsInSpaceOrderThenMasterThenStack() {
        var ws = filled()
        let removed = ws.removeDisplay("A")
        #expect(removed == [1, 2, 5, 6])
    }

    @Test func dropsTheViewportActiveSpaceAndTiles() {
        var ws = filled()
        ws.removeDisplay("A")
        #expect(ws.viewport(for: "A") == nil)
        #expect(ws.activeSpace(on: "A") == nil)
        #expect(ws.tile(a1) == nil)
        #expect(ws.tile(a5) == nil)
        #expect(ws.layout(on: "A") == nil)
        #expect(ws.allTiles.allSatisfy { $0.key.display != "A" })
        #expect(ws.space(of: 1) == nil)
    }

    @Test func otherDisplaysAreUntouched() {
        var ws = filled()
        ws.removeDisplay("A")
        var expected = Workspaces()
        expected.setViewport(laptopViewport, for: "B")
        expected.setActiveSpace(2, on: "B")
        fill(&expected, b2, [3])
        #expect(ws == expected)
    }

    @Test func aDisplayWithNoWindowsReturnsNothingAndIsDropped() {
        var ws = bothDisplays()
        let removed = ws.removeDisplay("A")
        #expect(removed == [])
        #expect(ws.viewport(for: "A") == nil)
        #expect(ws.activeSpace(on: "A") == nil)
    }

    @Test func anUnknownDisplayReturnsNothingAndChangesNothing() {
        var ws = filled()
        let before = ws
        let removed = ws.removeDisplay("Z")
        #expect(removed == [])
        #expect(ws == before)
    }
}

@Suite struct WorkspacesDisplaysTests {
    @Test func displaysAreThoseWithAViewportSorted() {
        #expect(bothDisplays().displays == ["A", "B"])
    }

    @Test func aFreshWorkspacesHasNoDisplays() {
        #expect(Workspaces().displays == [])
    }

    @Test func aDisplayWithOnlyAnActiveSpaceIsNotListed() {
        var ws = bothDisplays()
        ws.setActiveSpace(1, on: "C")
        #expect(ws.displays == ["A", "B"])
    }

    @Test func aRemovedDisplayIsNoLongerListed() {
        var ws = bothDisplays()
        ws.removeDisplay("A")
        #expect(ws.displays == ["B"])
    }
}

/// Display "C" has no viewport; queue one insert, one append, one insert (windows 1, 2, 3).
private func queued() -> Workspaces {
    var ws = bothDisplays()
    ws.insert(1, into: c1)
    ws.append(2, into: c1)
    ws.insert(3, into: c1)
    return ws
}

@Suite struct WorkspacesPendingTests {
    @Test func insertWithoutAViewportIsFalseButQueuesTheWindow() {
        var ws = bothDisplays()
        let result = ws.insert(9, into: c1)
        #expect(!result)
        #expect(ws.pendingWindows == [c1: [9]])
    }

    @Test func aFreshWorkspacesHasNoPendingWindows() {
        #expect(Workspaces().pendingWindows.isEmpty)
    }

    @Test func aQueuedWindowIsInNoSpace() {
        #expect(queued().space(of: 1) == nil)
    }

    @Test func queuedWindowsKeepTheirOrder() {
        #expect(queued().pendingWindows == [c1: [1, 2, 3]])
    }

    @Test func setViewportAppliesTheQueueInOrderWithItsKinds() {
        var ws = queued()
        ws.setViewport(laptopViewport, for: "C")
        // insert 1 -> master; append 2 -> stack [2], focus stays 1; insert 3 -> stack [2, 3], focus 3.
        #expect(ws.tile(c1)?.windows == [1, 2, 3])
        #expect(ws.tile(c1)?.focused == 3)
        #expect(ws.space(of: 2) == c1)
    }

    @Test func aQueuedAppendDoesNotTakeFocus() {
        var ws = bothDisplays()
        ws.insert(1, into: c1)
        ws.append(2, into: c1)
        ws.setViewport(laptopViewport, for: "C")
        #expect(ws.tile(c1)?.focused == 1)
    }

    @Test func setViewportEmptiesTheQueue() {
        var ws = queued()
        ws.setViewport(laptopViewport, for: "C")
        #expect(ws.pendingWindows.isEmpty)
    }

    @Test func setViewportForAnotherDisplayLeavesTheQueue() {
        var ws = queued()
        ws.setViewport(laptopViewport, for: "D")
        #expect(ws.pendingWindows == [c1: [1, 2, 3]])
        #expect(ws.space(of: 1) == nil)
    }

    @Test func setViewportAppliesOnlyThatDisplaysQueue() {
        var ws = queued()
        ws.insert(7, into: d4)
        ws.setViewport(laptopViewport, for: "C")
        #expect(ws.pendingWindows == [d4: [7]])
    }

    @Test func removeDequeuesTheWindow() {
        var ws = queued()
        ws.remove(2)
        #expect(ws.pendingWindows == [c1: [1, 3]])
        ws.setViewport(laptopViewport, for: "C")
        #expect(ws.tile(c1)?.windows == [1, 3])
        #expect(ws.space(of: 2) == nil)
    }

    @Test func removingTheLastQueuedWindowLeavesNoEntry() {
        var ws = bothDisplays()
        ws.insert(9, into: c1)
        ws.remove(9)
        #expect(ws.pendingWindows.isEmpty)
    }

    @Test(arguments: [true, false])
    func addingAQueuedWindowToATileMovesIt(viaInsert: Bool) {
        var ws = queued()
        let result = place(&ws, 2, into: a1, viaInsert: viaInsert)
        #expect(result)
        #expect(ws.space(of: 2) == a1)
        #expect(ws.pendingWindows == [c1: [1, 3]])
    }

    @Test(arguments: [true, false])
    func addingAQueuedWindowToAnotherPendingKeyMovesIt(viaInsert: Bool) {
        var ws = queued()
        let result = place(&ws, 2, into: d4, viaInsert: viaInsert)
        #expect(!result)
        #expect(ws.pendingWindows == [c1: [1, 3], d4: [2]])
    }

    @Test func removeSpaceDropsItsQueue() {
        var ws = queued()
        ws.insert(7, into: d4)
        ws.removeSpace(c1)
        #expect(ws.pendingWindows == [d4: [7]])
    }

    @Test func removeDisplayDropsItsQueueAndReturnsTheWindows() {
        var ws = queued()
        ws.insert(7, into: d4)
        let removed = ws.removeDisplay("C")
        #expect(removed == [1, 2, 3])
        #expect(ws.pendingWindows == [d4: [7]])
    }

    @Test func aDroppedQueueIsNotAppliedByALaterViewport() {
        var ws = queued()
        ws.removeDisplay("C")
        ws.setViewport(laptopViewport, for: "C")
        #expect(ws.tile(c1)?.windows ?? [] == [])
    }
}

@Suite struct WorkspacesPendingIntentTests {
    @Test func applyingInsertAndAppendIntentsQueuesThem() {
        var ws = bothDisplays()
        ws.apply([.insert(1, into: c1), .append(2, into: c1), .insert(3, into: c1)])
        #expect(ws.pendingWindows == [c1: [1, 2, 3]])
        #expect(ws.space(of: 1) == nil)
    }

    @Test func applyingRemoveDequeues() {
        var ws = queued()
        ws.apply([.remove(1)])
        #expect(ws.pendingWindows == [c1: [2, 3]])
    }

    @Test func applyingInsertOfAQueuedWindowElsewhereMovesIt() {
        var ws = queued()
        ws.apply([.insert(2, into: a1)])
        #expect(ws.space(of: 2) == a1)
        #expect(ws.pendingWindows == [c1: [1, 3]])
    }

    @Test func applyingRemoveSpaceDropsItsQueue() {
        var ws = queued()
        ws.apply([.removeSpace(c1)])
        #expect(ws.pendingWindows.isEmpty)
    }

    @Test func queuedIntentsLandWhenTheViewportArrives() {
        var ws = bothDisplays()
        ws.apply([.insert(1, into: c1), .append(2, into: c1), .insert(3, into: c1)])
        ws.setViewport(laptopViewport, for: "C")
        #expect(ws.tile(c1)?.windows == [1, 2, 3])
        #expect(ws.pendingWindows.isEmpty)
    }
}
