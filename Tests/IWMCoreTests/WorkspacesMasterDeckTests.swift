import Testing
import CoreGraphics
import IWMCore

private let a1 = key("A", 1)
private let b7 = key("B", 7)

/// Gap 10, usable width 970, master-deck offset (0, 30) and a different full-deck offset.
private let wideViewport = Viewport(
    frame: CGRect(x: 0, y: 0, width: 1000, height: 800), gap: 10,
    deckOffset: CGSize(width: 24, height: 28), masterDeckOffset: CGSize(width: 0, height: 30))

/// Gap 10, usable height 1170 whatever the deck holds.
private let tallViewport = Viewport(
    frame: CGRect(x: 0, y: 0, width: 800, height: 1200), gap: 10, masterDeckOffset: CGSize(width: 0, height: 30))

/// Master 1, deck front to back 4, 3, 2; 4 focused.
private func space(_ viewport: Viewport = wideViewport, _ ids: [WindowID] = [1, 2, 3, 4]) -> Workspaces {
    layoutWorkspaces(.masterDeck, viewport, ids)
}

private func focusing(_ ids: [WindowID], in workspaces: Workspaces) -> Workspaces {
    var ws = workspaces
    for id in ids { ws.focus(id) }
    return ws
}

@Suite struct WorkspacesMasterDeckLayoutTests {
    @Test func theLayoutUsesTheMasterDeckOffset() {
        let frames = space().layout(on: "A")?.frames
        #expect(near(frames?[1], CGRect(x: 10, y: 10, width: 485, height: 780)))
        #expect(near(frames?[4], CGRect(x: 505, y: 70, width: 485, height: 720)))
        #expect(near(frames?[2], CGRect(x: 505, y: 10, width: 485, height: 720)))
    }
}

@Suite struct WorkspacesCycleLayoutOrderTests {
    private func filled() -> Workspaces {
        var ws = twoDisplays()
        fill(&ws, a1, [1, 2, 3])
        fill(&ws, b7, [4, 5, 6])
        return ws
    }

    @Test func enteringMasterDeckOrdersTheActiveTileFrontToBack() {
        var ws = filled()
        let other = ws.tile(b7)
        ws.cycleLayout(on: "A", frontToBack: [1, 3, 2, 6, 5, 4])
        #expect(ws.tile(a1)?.layout == .masterDeck)
        #expect(ws.tile(a1)?.recency == [1, 3, 2])
        #expect(ws.tile(a1)?.focused == 1)
        #expect(ws.tile(b7) == other)
    }

    @Test func returningToMasterStackIgnoresTheOrder() {
        var ws = filled()
        cycleToDeck(&ws, on: "A")
        ws.cycleLayout(on: "A", frontToBack: [1, 2, 3])
        #expect(ws.tile(a1)?.layout == .masterStack)
        #expect(ws.tile(a1)?.recency == [3, 2, 1])
    }
}

@Suite struct WorkspacesMasterDeckRemoveClosedTests {
    @Test func theFocusedDeckFrontClosingReturnsTheNewDeckFront() {
        var ws = focusing([2, 4], in: space())  // recency [4, 2, 3, 1]
        #expect(ws.removeClosed(4) == 2)
        #expect(ws.tile(a1)?.focused == 2)
    }

    @Test func theFocusedMasterClosingReturnsThePromotedDeckFront() {
        var ws = focusing([3, 1], in: space())
        #expect(ws.removeClosed(1) == 3)
        #expect(ws.tile(a1)?.master == 3)
    }

    @Test func theLastDeckWindowClosingReturnsTheMaster() {
        var ws = space(wideViewport, [1, 2])
        #expect(ws.removeClosed(2) == 1)
    }

    @Test func anUnfocusedWindowClosingNeedsNoFocus() {
        var ws = space()
        #expect(ws.removeClosed(2) == nil)
        #expect(ws.tile(a1)?.windows == [1, 3, 4])
    }

    @Test func aMasterDeckOnAnInactiveSpaceNeedsNoFocus() {
        var ws = space()
        ws.setActiveSpace(2, on: "A")
        #expect(ws.removeClosed(4) == nil)
    }
}

@Suite struct WorkspacesMasterDeckSwapRaiseTests {
    @Test func moveLeftFromTheDeckReturnsTheOldMasterToRaise() {
        var ws = focusing([3], in: space())
        #expect(ws.move(.left, on: "A") == 1)
        #expect(ws.tile(a1)?.windows == [3, 2, 1, 4])
    }

    @Test func moveRightFromTheMasterSwapsAndNeedsNoRaise() {
        var ws = focusing([1], in: space())
        #expect(ws.move(.right, on: "A") == nil)
        #expect(ws.tile(a1)?.windows == [4, 2, 3, 1])
    }

    @Test(arguments: [Direction.up, .down, .right])
    func aMoveThatSwapsNothingIntoTheMasterReturnsNil(direction: Direction) {
        var ws = space()
        #expect(ws.move(direction, on: "A") == nil)
    }

    @Test func moveLeftInMasterStackReturnsNil() {
        var ws = layoutWorkspaces(.masterStack, wideViewport, [1, 2, 3])
        #expect(ws.move(.left, on: "A") == nil)
    }

    @Test func raiseAfterSwapIsTheDeckFrontWhenTheMasterIsFocused() {
        let ws = focusing([3, 1], in: space())
        #expect(ws.raiseAfterSwap(on: "A") == 3)
    }

    @Test(arguments: [LayoutKind.masterStack, .deck])
    func raiseAfterSwapIsNilOutsideMasterDeck(layout: LayoutKind) {
        let ws = focusing([1], in: layoutWorkspaces(layout, wideViewport, [1, 2, 3]))
        #expect(ws.raiseAfterSwap(on: "A") == nil)
    }

    @Test func raiseAfterSwapIsNilWithADeckWindowFocused() {
        #expect(space().raiseAfterSwap(on: "A") == nil)
    }

    @Test func raiseAfterSwapIsNilWithoutDeckWindows() {
        #expect(space(wideViewport, [1]).raiseAfterSwap(on: "A") == nil)
    }
}

@Suite struct WorkspacesMasterDeckResizeTests {
    @Test(arguments: [1, 3] as [WindowID])
    func resizeRightMovesTheSplitByAStep(focused: WindowID) {
        var ws = focusing([focused], in: space())
        ws.resize(.right, on: "A")
        #expect(near(ws.layout(on: "A")?.frames[1]?.width, 535))
    }

    @Test(arguments: [1, 3] as [WindowID])
    func portraitResizeDownMovesTheSplitByFivePercentOfTheViewport(focused: WindowID) {
        var ws = focusing([focused], in: space(tallViewport))
        ws.resize(.down, on: "A")
        #expect(near(ws.layout(on: "A")?.frames[1]?.height, 645))
    }

    @Test(arguments: [Direction.up, .down])
    func landscapeResizeUpAndDownChangeNothing(direction: Direction) {
        var ws = space()
        let before = ws
        ws.resize(direction, on: "A")
        #expect(ws == before)
    }

    @Test(arguments: [Direction.left, .right])
    func portraitResizeLeftAndRightChangeNothing(direction: Direction) {
        var ws = space(tallViewport)
        let before = ws
        ws.resize(direction, on: "A")
        #expect(ws == before)
    }
}
