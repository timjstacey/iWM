import Testing
import CoreGraphics
import IWMCore

// twoDisplays(): "A" laptop Space 1 holds 1, 2, 3 (window 2 is the top stack slot); "B" Space 7
// holds 4, 5. Window 9 is in A's inactive Space 2.

private let a1 = key("A", 1)
private let a2 = key("A", 2)

private func setup() -> Workspaces {
    var ws = twoDisplays()
    fill(&ws, a1, [1, 2, 3])
    fill(&ws, key("B", 7), [4, 5])
    fill(&ws, a2, [9])
    return ws
}

private let nudge = EdgeShift.translate(dx: -20, dy: 10)

/// Drops `window` by `shift` with `onto` under the cursor.
private func dropOnto(_ ws: inout Workspaces, _ window: WindowID, _ onto: WindowID?, _ shift: EdgeShift = nudge) -> DropResult {
    let old = slot(ws, window)
    return ws.drop(window, from: old, to: shifted(old, by: shift), onto: onto)
}

@Suite struct DropSwapTests {
    @Test func aTitleBarDropOntoAWindowOfTheSameTileSwapsIt() {
        var ws = setup()
        #expect(dropOnto(&ws, 2, 1) == .swapped(1))
        #expect(ws.tile(a1)?.windows == [2, 1, 3])
    }

    @Test func theDraggedWindowIsFocusedAfterTheSwap() {
        var ws = setup()
        ws.focus(3)
        _ = dropOnto(&ws, 2, 3)
        #expect(ws.tile(a1)?.focused == 2)
    }

    @Test func ratioAndWeightsStayAfterTheSwap() {
        var ws = setup()
        let before = ws.tile(a1)
        _ = dropOnto(&ws, 2, 3)
        #expect(ws.tile(a1)?.ratio == before?.ratio)
        #expect(ws.tile(a1)?.weights == before?.weights)
    }

    @Test func theMasterDraggedOntoAStackWindowSwaps() {
        var ws = setup()
        #expect(dropOnto(&ws, 1, 3) == .swapped(3))
        #expect(ws.tile(a1)?.windows == [3, 2, 1])
    }

    @Test func aResizeThatIsReallyAMoveAlsoSwaps() {
        var ws = setup()
        let result = dropOnto(&ws, 2, 1, EdgeShift(left: -30, right: -10))
        #expect(result == .swapped(1))
        #expect(ws.tile(a1)?.windows == [2, 1, 3])
    }

    @Test func aDropWithoutATargetSnapsBack() {
        var ws = setup()
        let before = ws
        #expect(dropOnto(&ws, 2, nil) == .snapBack)
        #expect(ws == before)
    }

    @Test func theCallWithoutOntoStillSnapsBackAsBefore() {
        var ws = setup()
        let old = slot(ws, 2)
        #expect(ws.drop(2, from: old, to: shifted(old, by: nudge)) == .snapBack)
    }

    @Test func aDropOntoItselfSnapsBack() {
        var ws = setup()
        let before = ws
        #expect(dropOnto(&ws, 2, 2) == .snapBack)
        #expect(ws == before)
    }

    @Test func aDropOntoAWindowOfAnotherDisplaysTileSnapsBack() {
        var ws = setup()
        let before = ws
        #expect(dropOnto(&ws, 2, 4) == .snapBack)
        #expect(ws == before)
    }

    @Test func aDropOntoAWindowOfAnInactiveSpaceSnapsBack() {
        var ws = setup()
        let before = ws
        #expect(dropOnto(&ws, 2, 9) == .snapBack)
        #expect(ws == before)
    }

    @Test func aDropOntoAnUnknownWindowSnapsBack() {
        var ws = setup()
        let before = ws
        #expect(dropOnto(&ws, 2, 77) == .snapBack)
        #expect(ws == before)
    }

    @Test func aDeckTileSnapsBack() {
        var ws = setup()
        cycleToDeck(&ws, on: "A")
        let before = ws
        #expect(dropOnto(&ws, 2, 1) == .snapBack)
        #expect(ws == before)
    }

    @Test func aTileWithAFullScreenWindowSnapsBack() {
        var ws = setup()
        ws.focus(3)
        ws.toggleFullScreen(on: "A")
        let before = ws
        #expect(dropOnto(&ws, 2, 1) == .snapBack)
        #expect(ws == before)
    }

    @Test func aFrameMostlyOnAnotherDisplayStillMovesEvenWithATarget() {
        var ws = setup()
        let result = dropOnto(&ws, 2, 1, .translate(dx: 1000, dy: 0))
        #expect(result == .moved(key("B", 7)))
        #expect(ws.tile(a1)?.windows == [1, 3])
    }
}
