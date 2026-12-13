import Testing
import CoreGraphics
import IWMCore

private let a1 = SpaceKey(display: "A", space: 1)
private let a5 = SpaceKey(display: "A", space: 5)
private let b2 = SpaceKey(display: "B", space: 2)
private let c1 = SpaceKey(display: "C", space: 1)
private let d4 = SpaceKey(display: "D", space: 4)

/// Displays "B" then "A" (set up in that order), each with the laptop viewport and one active Space.
private func workspaces() -> Workspaces {
    var ws = Workspaces()
    ws.setViewport(laptopViewport, for: "B")
    ws.setViewport(laptopViewport, for: "A")
    ws.setActiveSpace(1, on: "A")
    ws.setActiveSpace(2, on: "B")
    return ws
}

private func fill(_ ws: inout Workspaces, _ key: SpaceKey, _ ids: [WindowID]) {
    for id in ids { ws.insert(id, into: key) }
}

@Suite struct WorkspacesAppendTests {
    @Test func appendPutsTheWindowAtTheRightEndAndKeepsFocus() {
        var ws = workspaces()
        fill(&ws, a1, [1, 2, 3])
        ws.focus(2)
        let result = ws.append(9, into: a1)
        #expect(result)
        #expect(ws.strip(a1)?.windows == [1, 2, 3, 9])
        #expect(ws.strip(a1)?.focusedWindow == 2)
        #expect(ws.space(of: 9) == a1)
    }

    @Test func appendCreatesTheStripOnFirstSight() {
        var ws = workspaces()
        let result = ws.append(9, into: a5)
        #expect(result)
        #expect(ws.strip(a5)?.windows == [9])
        #expect(ws.strip(a5)?.focusedWindow == 9)
    }

    @Test func appendWithoutAViewportIsFalseButQueuesTheWindow() {
        var ws = workspaces()
        let result = ws.append(9, into: c1)
        #expect(!result)
        #expect(ws.space(of: 9) == nil)
        #expect(ws.pendingWindows == [c1: [9]])
    }

    @Test(arguments: [SpaceKey(display: "A", space: 1), SpaceKey(display: "A", space: 5), SpaceKey(display: "B", space: 2)])
    func appendOfAWindowInAnyStripIsAFalseNoOp(target: SpaceKey) {
        var ws = workspaces()
        fill(&ws, a1, [1])
        fill(&ws, b2, [2])
        let before = ws
        let result = ws.append(1, into: target)
        #expect(!result)
        #expect(ws == before)
    }

    @Test func applyAppendIntentAppendsTheWindow() {
        var ws = workspaces()
        fill(&ws, a1, [1, 2])
        ws.focus(1)
        ws.apply([.append(9, into: a1)])
        #expect(ws.strip(a1)?.windows == [1, 2, 9])
        #expect(ws.strip(a1)?.focusedWindow == 1)
    }

    @Test func applyAppendIntentOfAPlacedWindowChangesNothing() {
        var ws = workspaces()
        fill(&ws, a1, [1, 2])
        let before = ws
        ws.apply([.append(1, into: b2)])
        #expect(ws == before)
    }
}

@Suite struct WorkspacesRemoveDisplayTests {
    /// "A" holds Space 5 (inserted first) and Space 1; "B" holds Space 2.
    private func filled() -> Workspaces {
        var ws = workspaces()
        fill(&ws, a5, [5, 6])
        fill(&ws, a1, [1, 2])
        fill(&ws, b2, [3])
        return ws
    }

    @Test func returnsTheWindowsInStripKeyOrderThenStripOrder() {
        var ws = filled()
        let removed = ws.removeDisplay("A")
        #expect(removed == [1, 2, 5, 6])
    }

    @Test func dropsTheViewportActiveSpaceAndStrips() {
        var ws = filled()
        ws.removeDisplay("A")
        #expect(ws.viewport(for: "A") == nil)
        #expect(ws.activeSpace(on: "A") == nil)
        #expect(ws.strip(a1) == nil)
        #expect(ws.strip(a5) == nil)
        #expect(ws.layout(on: "A") == nil)
        #expect(ws.allStrips.allSatisfy { $0.key.display != "A" })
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
        var ws = workspaces()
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
        #expect(workspaces().displays == ["A", "B"])
    }

    @Test func aFreshWorkspacesHasNoDisplays() {
        #expect(Workspaces().displays == [])
    }

    @Test func aDisplayWithOnlyAnActiveSpaceIsNotListed() {
        var ws = workspaces()
        ws.setActiveSpace(1, on: "C")
        #expect(ws.displays == ["A", "B"])
    }

    @Test func aRemovedDisplayIsNoLongerListed() {
        var ws = workspaces()
        ws.removeDisplay("A")
        #expect(ws.displays == ["B"])
    }
}

/// Display "C" has no viewport; queue one insert, one append, one insert (windows 1, 2, 3).
private func queued() -> Workspaces {
    var ws = workspaces()
    ws.insert(1, into: c1)
    ws.append(2, into: c1)
    ws.insert(3, into: c1)
    return ws
}

@Suite struct WorkspacesPendingTests {
    @Test func insertWithoutAViewportIsFalseButQueuesTheWindow() {
        var ws = workspaces()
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
        // insert 1 -> [1]; append 2 -> [1, 2]; insert 3 right of focus 1 -> [1, 3, 2], focus 3.
        #expect(ws.strip(c1)?.windows == [1, 3, 2])
        #expect(ws.strip(c1)?.focusedWindow == 3)
        #expect(ws.space(of: 2) == c1)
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
        #expect(ws.strip(c1)?.windows == [1, 3])
        #expect(ws.space(of: 2) == nil)
    }

    @Test func removingTheLastQueuedWindowLeavesNoEntry() {
        var ws = workspaces()
        ws.insert(9, into: c1)
        ws.remove(9)
        #expect(ws.pendingWindows.isEmpty)
    }

    @Test func insertOfAQueuedWindowIntoAStripMovesIt() {
        var ws = queued()
        let result = ws.insert(2, into: a1)
        #expect(result)
        #expect(ws.space(of: 2) == a1)
        #expect(ws.pendingWindows == [c1: [1, 3]])
    }

    @Test func appendOfAQueuedWindowIntoAStripMovesIt() {
        var ws = queued()
        let result = ws.append(2, into: a1)
        #expect(result)
        #expect(ws.space(of: 2) == a1)
        #expect(ws.pendingWindows == [c1: [1, 3]])
    }

    @Test func insertOfAQueuedWindowIntoAnotherPendingKeyMovesIt() {
        var ws = queued()
        let result = ws.insert(2, into: d4)
        #expect(!result)
        #expect(ws.pendingWindows == [c1: [1, 3], d4: [2]])
    }

    @Test func appendOfAQueuedWindowIntoAnotherPendingKeyMovesIt() {
        var ws = queued()
        let result = ws.append(2, into: d4)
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
        #expect(ws.strip(c1)?.windows ?? [] == [])
    }
}

@Suite struct WorkspacesPendingIntentTests {
    @Test func applyingInsertAndAppendIntentsQueuesThem() {
        var ws = workspaces()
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
        var ws = workspaces()
        ws.apply([.insert(1, into: c1), .append(2, into: c1), .insert(3, into: c1)])
        ws.setViewport(laptopViewport, for: "C")
        #expect(ws.strip(c1)?.windows == [1, 3, 2])
        #expect(ws.pendingWindows.isEmpty)
    }
}
