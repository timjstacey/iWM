import Testing
import CoreGraphics
import IWMCore

private let a1 = key("A", 1)
private let a2 = key("A", 2)

/// Display "A" with three windows in Space 1 (master 1, stack 2 and 3, 3 focused).
private func threeWindows() -> Workspaces {
    var ws = workspaces()
    fill(&ws, a1, [1, 2, 3])
    return ws
}

/// Display "P" with the portrait viewport, Space 1 and windows 1 (master), 2, 3.
private func portraitDisplay() -> Workspaces {
    var ws = Workspaces()
    ws.setViewport(portraitViewport, for: "P")
    ws.setActiveSpace(1, on: "P")
    fill(&ws, key("P", 1), [1, 2, 3])
    return ws
}

private func frame(_ ws: Workspaces, _ window: WindowID, on display: String = "A") -> CGRect? {
    ws.layout(on: display)?.frames[window]
}

@Suite struct WorkspacesFocusActionTests {
    @Test func focusLeftGoesToTheMasterOfTheActiveTile() {
        var ws = threeWindows()
        ws.focus(.left, on: "A")
        #expect(ws.tile(a1)?.focused == 1)
    }

    @Test func focusRightFromTheMasterGoesToTheLastStackWindow() {
        var ws = threeWindows()
        ws.focus(.left, on: "A")
        ws.focus(.right, on: "A")
        #expect(ws.tile(a1)?.focused == 3)
    }

    @Test func focusUpGoesToThePreviousStackWindow() {
        var ws = threeWindows()
        ws.focus(.up, on: "A")
        #expect(ws.tile(a1)?.focused == 2)
    }

    @Test func focusFollowsThePortraitOrientationOfTheDisplay() {
        var ws = portraitDisplay()
        ws.focus(.up, on: "P")
        ws.focus(.up, on: "P")
        #expect(ws.tile(key("P", 1))?.focused == 1)
    }

    @Test func focusDoesNotTouchInactiveTilesOfTheSameDisplay() {
        var ws = workspaces()
        fill(&ws, a2, [4, 5, 6])
        let before = ws.tile(a2)
        ws.focus(.left, on: "A")
        #expect(ws.tile(a2) == before)
    }

    @Test func focusOnOneDisplayDoesNotTouchTheOther() {
        var ws = twoDisplays()
        fill(&ws, a1, [1, 2, 3])
        fill(&ws, key("B", 7), [4, 5, 6])
        ws.focus(.left, on: "A")
        #expect(ws.tile(a1)?.focused == 1)
        #expect(ws.tile(key("B", 7))?.focused == 6)
    }

    @Test func focusOnADisplayWithoutAnActiveSpaceIsANoOp() {
        var ws = threeWindows()
        let before = ws
        ws.focus(.left, on: "Z")
        #expect(ws == before)
    }
}

@Suite struct WorkspacesMoveActionTests {
    @Test func moveLeftSwapsTheFocusedWindowWithTheMaster() {
        var ws = threeWindows()
        ws.move(.left, on: "A")
        #expect(ws.tile(a1)?.windows == [3, 2, 1])
        #expect(ws.tile(a1)?.focused == 3)
    }

    @Test func moveUpMovesTheFocusedWindowUpTheStack() {
        var ws = threeWindows()
        ws.move(.up, on: "A")
        #expect(ws.tile(a1)?.windows == [1, 3, 2])
    }

    @Test func moveFollowsThePortraitOrientationOfTheDisplay() {
        var ws = portraitDisplay()
        ws.focus(.up, on: "P")
        ws.move(.up, on: "P")
        #expect(ws.tile(key("P", 1))?.windows == [2, 1, 3])
    }

    @Test func movesLeaveInactiveTilesAlone() {
        var ws = threeWindows()
        fill(&ws, a2, [7, 8, 9])
        let before = ws.tile(a2)
        ws.move(.left, on: "A")
        #expect(ws.tile(a2) == before)
    }

    @Test func movesOnADisplayWithoutAnActiveSpaceAreNoOps() {
        var ws = threeWindows()
        let before = ws
        ws.move(.left, on: "Z")
        #expect(ws == before)
    }
}

@Suite struct WorkspacesFullScreenActionTests {
    @Test func toggleFullScreenActsOnTheActiveTilesFocusedWindow() {
        var ws = threeWindows()
        ws.toggleFullScreen(on: "A")
        #expect(ws.tile(a1)?.fullScreen == 3)
        #expect(ws.layout(on: "A")?.fullScreen == 3)
    }

    @Test func toggleFullScreenTwiceClearsIt() {
        var ws = threeWindows()
        ws.toggleFullScreen(on: "A")
        ws.toggleFullScreen(on: "A")
        #expect(ws.tile(a1)?.fullScreen == nil)
    }

    @Test func toggleFullScreenOnADisplayWithoutAnActiveSpaceIsANoOp() {
        var ws = threeWindows()
        let before = ws
        ws.toggleFullScreen(on: "Z")
        #expect(ws == before)
    }

    @Test func toggleFullScreenLeavesInactiveTilesAlone() {
        var ws = threeWindows()
        fill(&ws, a2, [7, 8])
        let before = ws.tile(a2)
        ws.toggleFullScreen(on: "A")
        #expect(ws.tile(a2) == before)
    }
}

/// Resize moves an edge by 5% of the display's visible frame, within half a point.
@Suite struct WorkspacesResizeActionTests {
    private let tolerance: CGFloat = 0.5

    // Laptop frame (0, 30, 1440, 870): master spans x 16...712, stack rows 46...457 and 473...884.
    @Test func landscapeRightMovesTheDividerFivePercentOfTheWidth() {
        var ws = threeWindows()
        ws.focus(1)
        ws.resize(.right, on: "A")
        #expect(near(frame(ws, 1)?.maxX, 712 + 72, tolerance: tolerance))
        #expect(near(frame(ws, 2)?.minX, 728 + 72, tolerance: tolerance))
    }

    @Test func landscapeLeftMovesTheDividerFivePercentOfTheWidthBack() {
        var ws = threeWindows()
        ws.resize(.left, on: "A")
        #expect(near(frame(ws, 1)?.maxX, 712 - 72, tolerance: tolerance))
    }

    @Test func landscapeDownMovesAStackWindowsLowerEdgeFivePercentOfTheHeight() {
        var ws = threeWindows()
        ws.focus(2)
        ws.resize(.down, on: "A")
        #expect(near(frame(ws, 2)?.maxY, 457 + 43.5, tolerance: tolerance))
        #expect(near(frame(ws, 3)?.minY, 473 + 43.5, tolerance: tolerance))
        #expect(near(frame(ws, 3)?.maxY, 884, tolerance: tolerance))
    }

    @Test func landscapeUpOnTheBottomStackWindowMovesItsTopEdge() {
        var ws = threeWindows()
        ws.resize(.up, on: "A")
        #expect(near(frame(ws, 3)?.minY, 473 - 43.5, tolerance: tolerance))
        #expect(near(frame(ws, 2)?.maxY, 457 - 43.5, tolerance: tolerance))
    }

    @Test func theStepFollowsTheDisplaysOwnViewport() {
        var ws = twoDisplays()
        fill(&ws, key("B", 7), [4, 5, 6])
        ws.focus(4)
        // Frame width 1920: master right edge 1440 + 16 + 936 = 2392, then 5% of 1920 = 96 further.
        ws.resize(.right, on: "B")
        #expect(near(frame(ws, 4, on: "B")?.maxX, 2392 + 96, tolerance: tolerance))
    }

    @Test func portraitDownOnTheMasterMovesItsLowerEdgeFivePercentOfTheHeight() {
        var ws = portraitDisplay()
        ws.focus(1)
        // Master row spans y 16...944; 5% of 1920 = 96.
        ws.resize(.down, on: "P")
        #expect(near(frame(ws, 1, on: "P")?.maxY, 944 + 96, tolerance: tolerance))
    }

    @Test func portraitDownOnAStackRowMovesItsLowerEdgeFivePercentOfTheHeight() {
        var ws = portraitDisplay()
        ws.focus(2)
        // Row 2 spans y 960...1424.
        ws.resize(.down, on: "P")
        #expect(near(frame(ws, 2, on: "P")?.maxY, 1424 + 96, tolerance: tolerance))
        #expect(near(frame(ws, 3, on: "P")?.maxY, 1904, tolerance: tolerance))
    }

    @Test(arguments: [Direction.left, .right])
    func portraitLeftAndRightDoNothing(direction: Direction) {
        var ws = portraitDisplay()
        let before = ws.layout(on: "P")
        ws.resize(direction, on: "P")
        #expect(ws.layout(on: "P") == before)
    }

    @Test func resizeLeavesInactiveTilesAlone() {
        var ws = threeWindows()
        fill(&ws, a2, [7, 8, 9])
        let before = ws.tile(a2)
        ws.resize(.left, on: "A")
        #expect(ws.tile(a2) == before)
    }

    @Test func resizeOnADisplayWithoutAnActiveSpaceIsANoOp() {
        var ws = threeWindows()
        let before = ws
        ws.resize(.left, on: "Z")
        #expect(ws == before)
    }
}

@Suite struct WorkspacesLayoutTests {
    @Test func layoutIsTheSolverOfTheActiveTileWithTheDisplayViewport() {
        let ws = threeWindows()
        let tile = ws.tile(a1) ?? Tile()
        #expect(ws.layout(on: "A") == Solver.solve(tile, in: laptopViewport, orientation: .landscape))
    }

    @Test func aPortraitViewportIsSolvedAsPortrait() {
        let ws = portraitDisplay()
        let tile = ws.tile(key("P", 1)) ?? Tile()
        #expect(ws.layout(on: "P") == Solver.solve(tile, in: portraitViewport, orientation: .portrait))
    }

    @Test func layoutUsesTheStoredMinimumWidths() {
        var ws = workspaces()
        fill(&ws, a1, [1, 2])
        ws.setMinimumWidth(900, for: 1)
        // W = 1440 - 48 = 1392; the master's minimum is wider than its 696 share.
        #expect(near(frame(ws, 1)?.width, 900))
        #expect(near(frame(ws, 2)?.width, 492))
    }

    @Test func layoutUsesActiveSpaceNotOtherSpaces() {
        var ws = threeWindows()
        ws.setActiveSpace(2, on: "A")
        fill(&ws, a2, [9])
        #expect(ws.layout(on: "A")?.frames.keys.sorted() == [9])
    }

    @Test func displaysAreLaidOutIndependentlyWithTheirOwnViewports() {
        var ws = twoDisplays()
        fill(&ws, a1, [1])
        fill(&ws, key("B", 7), [2])
        #expect(near(frame(ws, 1), CGRect(x: 16, y: 46, width: 1408, height: 838)))
        #expect(near(frame(ws, 2, on: "B"), CGRect(x: 1456, y: 41, width: 1888, height: 1023)))
    }

    @Test func layoutIsNilWithoutActiveSpace() {
        #expect(Workspaces().layout(on: "A") == nil)
    }

    @Test func emptyActiveTileLaysOutNothing() {
        let layout = workspaces().layout(on: "A")
        #expect(layout?.frames.isEmpty == true)
        #expect(layout?.fullScreen == nil)
    }

    @Test func layoutUsesTheNewViewportAfterSetViewport() {
        var ws = workspaces()
        fill(&ws, a1, [1])
        ws.setViewport(Viewport(frame: CGRect(x: 0, y: 30, width: 1000, height: 870), gap: 16), for: "A")
        #expect(near(frame(ws, 1), CGRect(x: 16, y: 46, width: 968, height: 838)))
    }

    @Test func aViewportThatBecomesPortraitIsSolvedAsPortrait() {
        var ws = threeWindows()
        ws.setViewport(portraitViewport, for: "A")
        #expect(near(frame(ws, 1)?.width, 1048))
    }
}
