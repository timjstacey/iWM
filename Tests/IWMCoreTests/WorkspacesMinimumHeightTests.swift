import Testing
import CoreGraphics
import IWMCore

private let a1 = key("A", 1)
private let a2 = key("A", 2)

@Suite struct WorkspacesMinimumHeightTests {
    @Test func startsWithNoMinimumHeights() {
        #expect(workspaces().minimumHeights.isEmpty)
    }

    @Test func setMinimumHeightRecordsItEvenForAWindowInNoTile() {
        var ws = workspaces()
        ws.setMinimumHeight(500, for: 7)
        #expect(ws.minimumHeights[7] == 500)
    }

    @Test func aMinimumHeightIsNotAMinimumWidth() {
        var ws = workspaces()
        ws.setMinimumHeight(500, for: 7)
        #expect(ws.minimumWidths.isEmpty)
    }

    @Test func setMinimumHeightShapesTheLayoutOfTheWindowsTile() {
        // Laptop frame: H = 870 - 3*16 = 822, rows 411 each; row 2 wants 600.
        var ws = workspaces()
        fill(&ws, a1, [1, 2, 3])
        ws.setMinimumHeight(600, for: 2)
        #expect(near(ws.layout(on: "A")?.frames[2]?.height, 600))
        #expect(near(ws.layout(on: "A")?.frames[3]?.height, 222))
    }

    @Test func replaceCarriesTheOldMinimumHeight() {
        var ws = workspaces()
        fill(&ws, a1, [1, 2, 3])
        ws.setMinimumHeight(600, for: 2)
        ws.replace(2, with: 8)
        #expect(ws.minimumHeights[8] == 600)
        #expect(near(ws.layout(on: "A")?.frames[8]?.height, 600))
    }

    @Test func replaceKeepsTheNewWindowsOwnMinimumHeight() {
        var ws = workspaces()
        fill(&ws, a1, [1, 2, 3])
        ws.setMinimumHeight(600, for: 2)
        ws.setMinimumHeight(300, for: 8)
        ws.replace(2, with: 8)
        #expect(ws.minimumHeights[8] == 300)
    }

    @Test func theMinimumHeightSurvivesRemoveAndInsertIntoAnotherSpace() {
        var ws = workspaces()
        fill(&ws, a1, [1, 2, 3])
        ws.setMinimumHeight(600, for: 3)
        ws.remove(3)
        fill(&ws, a2, [7, 8])
        ws.insert(3, into: a2)
        ws.setActiveSpace(2, on: "A")
        #expect(near(ws.layout(on: "A")?.frames[3]?.height, 600))
    }
}

/// Resize steps against a limit leave the tile as it was.
@Suite struct WorkspacesResizeUndoTests {
    private let tolerance: CGFloat = 0.5

    private func threeWindows() -> Workspaces {
        var ws = workspaces()
        fill(&ws, a1, [1, 2, 3])
        return ws
    }

    @Test func aStepAgainstAStackMinimumHeightLeavesTheTileUnchanged() {
        var ws = threeWindows()
        ws.setMinimumHeight(600, for: 3)
        ws.focus(2)
        let before = ws.tile(a1)
        ws.resize(.down, on: "A")
        #expect(ws.tile(a1) == before)
    }

    @Test func repeatedPressesAgainstAStackMinimumHeightBuildUpNothing() {
        var ws = threeWindows()
        ws.setMinimumHeight(600, for: 3)
        ws.focus(2)
        let before = ws.tile(a1)
        for _ in 0..<3 { ws.resize(.down, on: "A") }
        #expect(ws.tile(a1) == before)
    }

    @Test func aStepAgainstTheMastersMinimumWidthLeavesTheTileUnchanged() {
        var ws = threeWindows()
        ws.setMinimumWidth(700, for: 1)
        ws.focus(1)
        let before = ws.tile(a1)
        ws.resize(.left, on: "A")
        #expect(ws.tile(a1) == before)
    }

    @Test func aStepAgainstAStackMinimumWidthLeavesTheTileUnchanged() {
        var ws = threeWindows()
        ws.setMinimumWidth(1100, for: 2)
        ws.focus(1)
        let before = ws.tile(a1)
        ws.resize(.right, on: "A")
        #expect(ws.tile(a1) == before)
    }

    @Test func pressesAgainstAPinnedMasterLeaveNoHiddenRatioForTheNextPressTheOtherWay() {
        var pressed = threeWindows(), fresh = threeWindows()
        pressed.setMinimumWidth(700, for: 1)
        fresh.setMinimumWidth(700, for: 1)
        pressed.focus(1)
        fresh.focus(1)
        for _ in 0..<3 { pressed.resize(.left, on: "A") }
        pressed.resize(.right, on: "A")
        fresh.resize(.right, on: "A")
        #expect(pressed.tile(a1) == fresh.tile(a1))
    }

    @Test func aStepAtTheNinetyPercentLimitLeavesTheTileUnchanged() {
        var ws = threeWindows()
        ws.focus(1)
        for _ in 0..<8 { ws.resize(.right, on: "A") }
        let before = ws.tile(a1)
        ws.resize(.right, on: "A")
        #expect(ws.tile(a1) == before)
    }

    @Test func aStepThatMovesFramesStillApplies() {
        var ws = threeWindows()
        ws.setMinimumHeight(300, for: 3)
        ws.focus(2)
        let before = ws.tile(a1)
        ws.resize(.down, on: "A")
        #expect(ws.tile(a1) != before)
        #expect(near(ws.layout(on: "A")?.frames[2]?.maxY, 457 + 43.5, tolerance: tolerance))
    }

    @Test func aMasterStepWithRoomStillMovesTheDividerWhileAMinimumHeightIsSet() {
        var ws = threeWindows()
        ws.setMinimumHeight(600, for: 3)
        ws.focus(1)
        ws.resize(.right, on: "A")
        #expect(near(ws.layout(on: "A")?.frames[1]?.maxX, 712 + 72, tolerance: tolerance))
    }
}

@Suite struct WorkspacesActiveWindowsTests {
    @Test func isEmptyWithoutWindows() {
        #expect(workspaces().activeWindows.isEmpty)
    }

    @Test func holdsEveryWindowOfTheActiveTile() {
        var ws = workspaces()
        fill(&ws, a1, [1, 2, 3])
        #expect(ws.activeWindows == [1, 2, 3])
    }

    @Test func leavesOutWindowsOfInactiveSpaces() {
        var ws = workspaces()
        fill(&ws, a1, [1, 2])
        fill(&ws, a2, [7, 8])
        #expect(ws.activeWindows == [1, 2])
    }

    @Test func followsTheActiveSpace() {
        var ws = workspaces()
        fill(&ws, a1, [1, 2])
        fill(&ws, a2, [7, 8])
        ws.setActiveSpace(2, on: "A")
        #expect(ws.activeWindows == [7, 8])
    }

    @Test func coversEveryDisplayWithAViewport() {
        var ws = twoDisplays()
        fill(&ws, a1, [1, 2])
        fill(&ws, key("B", 7), [4, 5])
        #expect(ws.activeWindows == [1, 2, 4, 5])
    }

    @Test func leavesOutPendingWindowsOfADisplayWithoutAViewport() {
        var ws = workspaces()
        fill(&ws, a1, [1])
        ws.insert(5, into: key("C", 3))
        #expect(ws.activeWindows == [1])
    }

    @Test func leavesOutTheTileOfADisplayWithoutAnActiveSpace() {
        var ws = workspaces()
        fill(&ws, a1, [1])
        ws.setViewport(secondViewport, for: "B")
        fill(&ws, key("B", 7), [4, 5])
        #expect(ws.activeWindows == [1])
    }

    @Test func dropsAWindowThatWasRemoved() {
        var ws = workspaces()
        fill(&ws, a1, [1, 2, 3])
        ws.remove(2)
        #expect(ws.activeWindows == [1, 3])
    }
}

/// Weights already past a minimum learned later (found in the phase-18 free play): a step must not be
/// undone forever when one step is not enough to move a frame.
@Suite struct WorkspacesResizePastPinTests {
    @Test func aStepBackFromWeightsBeyondALaterMinimumMovesAtOnce() {
        var ws = workspaces()
        fill(&ws, a1, [1, 2, 3])
        ws.focus(2)
        for _ in 0..<3 { ws.resize(.down, on: "A") }
        ws.setMinimumHeight(375, for: 3)
        let pinned = ws.layout(on: "A")?.frames[2]?.height
        ws.resize(.up, on: "A")
        let after = ws.layout(on: "A")?.frames[2]?.height
        #expect(after != nil && pinned != nil && after! < pinned! - 1)
    }

    @Test func aStepIntoTheLimitStillChangesNothing() {
        var ws = workspaces()
        fill(&ws, a1, [1, 2, 3])
        ws.focus(2)
        for _ in 0..<3 { ws.resize(.down, on: "A") }
        ws.setMinimumHeight(375, for: 3)
        let before = ws.tile(a1)
        ws.resize(.down, on: "A")
        #expect(ws.tile(a1) == before)
    }
}
