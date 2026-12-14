import Testing
import CoreGraphics
import IWMCore

// twoDisplays(): "A" laptop (0,30,1440,870) Space 1; "B" (1440,25,1920,1055) Space 7. On A with
// windows 1, 2, 3 the master is 696 wide, window 2 is (728, 46, 696, 411).

private let a1 = key("A", 1)
private let b7 = key("B", 7)

private func setup(a: [WindowID] = [1, 2, 3], b: [WindowID] = [4, 5]) -> Workspaces {
    var ws = twoDisplays()
    fill(&ws, a1, a)
    fill(&ws, b7, b)
    return ws
}

@Suite struct WorkspacesDropMoveTests {
    @Test func aDropOnAnotherDisplayIsMovedToItsActiveSpace() {
        var ws = setup()
        #expect(drop(&ws, 2, .translate(dx: 1000, dy: 0)) == .moved(b7))
    }

    @Test func theMovedWindowJoinsTheBottomOfTheTargetStackFocused() {
        var ws = setup()
        _ = drop(&ws, 2, .translate(dx: 1000, dy: 0))
        #expect(ws.tile(b7)?.windows == [4, 5, 2])
        #expect(ws.tile(b7)?.focused == 2)
        #expect(ws.space(of: 2) == b7)
    }

    @Test func theOldTileLosesTheWindow() {
        var ws = setup()
        _ = drop(&ws, 2, .translate(dx: 1000, dy: 0))
        #expect(ws.tile(a1)?.windows == [1, 3])
    }

    @Test func theOldTilesWeightsResetWhenItClosesTheGap() {
        var ws = setup(a: [1, 2, 3, 4], b: [])
        ws.focus(2)
        ws.resize(.down, on: "A")
        #expect(!near(ws.tile(a1)?.weights, [1.0 / 3, 1.0 / 3, 1.0 / 3]))  // the step changed them
        _ = drop(&ws, 4, .translate(dx: 1000, dy: 0))
        #expect(near(ws.tile(a1)?.weights, [0.5, 0.5]))
    }

    @Test func aWindowDroppedOnAnEmptyTargetTileBecomesItsMaster() {
        var ws = setup(b: [])
        let result = drop(&ws, 2, .translate(dx: 1000, dy: 0))
        #expect(result == .moved(b7))
        #expect(ws.tile(b7)?.master == 2)
        #expect(ws.tile(b7)?.focused == 2)
    }

    @Test func aWindowDroppedOnTheSameDisplaySnapsBackWithTheTileUntouched() {
        var ws = setup()
        let before = ws
        #expect(drop(&ws, 2, .translate(dx: -300, dy: 40)) == .snapBack)
        #expect(ws == before)
    }

    @Test func aWindowDroppedOverNoDisplaySnapsBackWithTheTileUntouched() {
        var ws = setup()
        let before = ws
        #expect(drop(&ws, 2, .translate(dx: 0, dy: -5000)) == .snapBack)
        #expect(ws == before)
    }

    @Test func aDropOnADisplayWithoutAnActiveSpaceSnapsBackWithTheTileUntouched() {
        var ws = workspaces()
        fill(&ws, a1, [1, 2, 3])
        ws.setViewport(secondViewport, for: "B")
        let before = ws
        #expect(drop(&ws, 2, .translate(dx: 1000, dy: 0)) == .snapBack)
        #expect(ws == before)
    }

    @Test func aWindowOverTwoDisplaysGoesToTheOneItOverlapsMore() {
        // x 1100...1796: 340 wide on A, 356 on B.
        var ws = setup()
        #expect(drop(&ws, 2, .translate(dx: 372, dy: 0)) == .moved(b7))
    }

    @Test func aWindowMostlyOverItsOwnDisplayStaysThere() {
        // x 1000...1696: 440 wide on A, 256 on B.
        var ws = setup()
        let before = ws
        #expect(drop(&ws, 2, .translate(dx: 272, dy: 0)) == .snapBack)
        #expect(ws == before)
    }

    @Test func aFullScreenWindowDroppedOnItsOwnDisplayStaysFullScreen() {
        var ws = setup()
        ws.toggleFullScreen(on: "A")  // window 3, the last inserted, is focused
        let before = ws
        #expect(drop(&ws, 3, .translate(dx: 30, dy: 10)) == .snapBack)
        #expect(ws == before)
        #expect(ws.tile(a1)?.fullScreen == 3)
    }

    @Test func aFullScreenWindowDroppedOnAnotherDisplayLeavesAndClearsFullScreen() {
        var ws = setup()
        ws.toggleFullScreen(on: "A")
        let result = drop(&ws, 3, .translate(dx: 1500, dy: 60))
        #expect(result == .moved(b7))
        #expect(ws.tile(a1)?.fullScreen == nil)
        #expect(ws.tile(b7)?.windows == [4, 5, 3])
    }

    @Test func aMoveOfAWindowInNoActiveTileIsUnchanged() {
        var ws = setup()
        ws.insert(9, into: key("A", 2))
        let before = ws
        let frame = CGRect(x: 100, y: 100, width: 200, height: 200)
        #expect(ws.drop(9, from: frame, to: frame.offsetBy(dx: 1500, dy: 0)) == .unchanged)
        #expect(ws == before)
    }

    @Test func aDropWithNoMovedEdgeIsUnchanged() {
        var ws = setup()
        let before = ws
        #expect(drop(&ws, 2, .translate(dx: 1, dy: -1)) == .unchanged)
        #expect(ws == before)
    }
}

// A resize that is really a move: macOS shrinks or trims a window dragged onto another display,
// or the drag moved opposite edges. Window 2 on A is (728, 46, 696, 411); A spans x 0...1440.
@Suite struct WorkspacesDropResizeAsMoveTests {
    @Test func aWindowDraggedToAnotherDisplayWhoseFrameShrankIsMoved() {
        // All four edges move: x 1728...2424, y 66...462 (height 411 -> 396), wholly on B.
        var ws = setup()
        let shift = EdgeShift(left: 1000, right: 1000, top: 20, bottom: 5)
        #expect(drop(&ws, 2, shift) == .moved(b7))
        #expect(ws.tile(b7)?.windows == [4, 5, 2])
        #expect(ws.tile(b7)?.focused == 2)
    }

    @Test func theLeaversTileIsResetAsForAnyMoveNotClamped() {
        var ws = setup()
        var expected = ws
        expected.moveToDisplay(2, to: "B")
        _ = drop(&ws, 2, EdgeShift(left: 1000, right: 1000, top: 20, bottom: 5))
        #expect(ws == expected)
    }

    @Test func leftAndRightBothMovedWithAWidthChangeOnTheSameDisplaySnapsBack() {
        var ws = setup()
        let before = ws
        #expect(drop(&ws, 2, EdgeShift(left: -50, right: 30)) == .snapBack)
        #expect(ws == before)
    }

    @Test func topAndBottomBothMovedWithAHeightChangeOnAStackRowSnapsBack() {
        var ws = setup()
        let before = ws
        #expect(drop(&ws, 2, EdgeShift(top: -10, bottom: 20)) == .snapBack)
        #expect(ws == before)
    }

    @Test func aSingleEdgeResizeOverlappingAnotherDisplayMoreIsMoved() {
        // Right edge +1500: x 728...2924. On A 728...1440 is 712 wide; on B 1440...2924 is 1484 wide.
        var ws = setup()
        #expect(drop(&ws, 2, EdgeShift(right: 1500)) == .moved(b7))
        #expect(ws.tile(b7)?.windows == [4, 5, 2])
    }

    @Test func aSingleEdgeResizeMostlyOnItsOwnDisplayStillResizes() {
        // The master's right edge +40: x 16...752, wholly on A.
        var ws = setup()
        #expect(drop(&ws, 1, EdgeShift(right: 40)) == .resized)
    }
}

@Suite struct WorkspacesDropTargetTests {
    @Test func theDisplayHoldingTheFrameIsTheTarget() {
        let ws = setup()
        #expect(ws.dropTarget(for: CGRect(x: 100, y: 100, width: 300, height: 300)) == "A")
        #expect(ws.dropTarget(for: CGRect(x: 2000, y: 100, width: 300, height: 300)) == "B")
    }

    @Test func theLargestOverlapWins() {
        let ws = setup()
        #expect(ws.dropTarget(for: CGRect(x: 1300, y: 100, width: 600, height: 300)) == "B")  // 140 wide on A, 460 on B
        #expect(ws.dropTarget(for: CGRect(x: 1000, y: 100, width: 600, height: 300)) == "A")  // 440 wide on A, 160 on B
    }

    @Test func aFrameOverNoDisplayHasNoTarget() {
        let ws = setup()
        #expect(ws.dropTarget(for: CGRect(x: 100, y: -4000, width: 300, height: 300)) == nil)
    }

    @Test func aWorkspaceWithoutViewportsHasNoTarget() {
        #expect(Workspaces().dropTarget(for: CGRect(x: 0, y: 0, width: 100, height: 100)) == nil)
    }

    @Test func aDisplayWithoutAnActiveSpaceIsStillATarget() {
        var ws = workspaces()
        ws.setViewport(secondViewport, for: "B")
        #expect(ws.dropTarget(for: CGRect(x: 2000, y: 100, width: 300, height: 300)) == "B")
    }
}

@Suite struct WorkspacesMoveToDisplayTests {
    @Test func theWindowJoinsTheBottomOfTheTargetStackFocusedAndTheKeyIsReturned() {
        var ws = setup()
        #expect(ws.moveToDisplay(2, to: "B") == b7)
        #expect(ws.tile(b7)?.windows == [4, 5, 2])
        #expect(ws.tile(b7)?.focused == 2)
    }

    @Test func theOldTileLosesTheWindow() {
        var ws = setup()
        _ = ws.moveToDisplay(2, to: "B")
        #expect(ws.tile(a1)?.windows == [1, 3])
    }

    @Test func anEmptyTargetTileTakesTheWindowAsMaster() {
        var ws = setup(b: [])
        _ = ws.moveToDisplay(2, to: "B")
        #expect(ws.tile(b7)?.master == 2)
    }

    @Test func theMastersLeavingPromotesTheTopStackWindow() {
        var ws = setup()
        _ = ws.moveToDisplay(1, to: "B")
        #expect(ws.tile(a1)?.master == 2)
    }

    @Test func aWindowInNoTileReturnsNilAndChangesNothing() {
        var ws = setup()
        let before = ws
        #expect(ws.moveToDisplay(99, to: "B") == nil)
        #expect(ws == before)
    }

    @Test func aWindowAlreadyOnTheDisplayReturnsNilAndChangesNothing() {
        var ws = setup()
        let before = ws
        #expect(ws.moveToDisplay(2, to: "A") == nil)
        #expect(ws == before)
    }

    @Test func aDisplayWithoutAViewportReturnsNilAndChangesNothing() {
        var ws = setup()
        let before = ws
        #expect(ws.moveToDisplay(2, to: "C") == nil)
        #expect(ws == before)
    }

    @Test func aDisplayWithoutAnActiveSpaceReturnsNilAndChangesNothing() {
        var ws = workspaces()
        fill(&ws, a1, [1, 2, 3])
        ws.setViewport(secondViewport, for: "B")
        let before = ws
        #expect(ws.moveToDisplay(2, to: "B") == nil)
        #expect(ws == before)
    }
}
