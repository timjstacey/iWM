import Testing
import CoreGraphics
import IWMCore

private func key(_ display: String, _ space: UInt64) -> SpaceKey {
    SpaceKey(display: display, space: space)
}

private let a1 = key("A", 1)
private let a2 = key("A", 2)

/// Display "A" with the laptop viewport and active Space 1.
private func workspaces() -> Workspaces {
    var ws = Workspaces()
    ws.setViewport(laptopViewport, for: "A")
    ws.setActiveSpace(1, on: "A")
    return ws
}

private func fill(_ ws: inout Workspaces, _ ids: [WindowID], into k: SpaceKey = a1) {
    for id in ids { _ = ws.insert(id, into: k) }
}

private func minimum(_ ws: Workspaces, _ k: SpaceKey, column: Int = 0) -> CGFloat? {
    ws.strip(k)?.columns[column].minimumWidth
}

@Suite struct WorkspacesMinimumWidthTests {
    @Test func startsWithNoMinimums() {
        #expect(workspaces().minimumWidths.isEmpty)
    }

    @Test func setMinimumWidthRecordsItEvenForAWindowInNoStrip() {
        var ws = workspaces()
        ws.setMinimumWidth(500, for: 7)
        #expect(ws.minimumWidths[7] == 500)
    }

    @Test func setMinimumWidthAppliesToTheWindowsStrip() {
        var ws = workspaces()
        fill(&ws, [1, 2])
        ws.setMinimumWidth(800, for: 1)
        #expect(minimum(ws, a1, column: 0) == 800)
        #expect(minimum(ws, a1, column: 1) == 0)
        #expect(ws.minimumWidths[1] == 800)
    }

    @Test func theMinimumSurvivesRemoveAndInsertIntoAnotherSpace() {
        var ws = workspaces()
        fill(&ws, [1])
        ws.setMinimumWidth(800, for: 1)
        ws.remove(1)
        ws.insert(1, into: a2)
        #expect(minimum(ws, a2) == 800)
    }

    @Test func theMinimumSurvivesRemoveAndAppendIntoAnotherSpace() {
        var ws = workspaces()
        fill(&ws, [1])
        ws.setMinimumWidth(800, for: 1)
        ws.remove(1)
        ws.append(1, into: a2)
        #expect(minimum(ws, a2) == 800)
    }

    @Test func aQueuedInsertGetsTheMinimumWhenTheViewportArrives() {
        var ws = Workspaces()
        ws.setActiveSpace(1, on: "A")
        ws.insert(1, into: a1)
        ws.setMinimumWidth(500, for: 1)
        ws.setViewport(laptopViewport, for: "A")
        #expect(minimum(ws, a1) == 500)
    }

    @Test func aQueuedAppendGetsTheMinimumWhenTheViewportArrives() {
        var ws = Workspaces()
        ws.setActiveSpace(1, on: "A")
        ws.append(1, into: a1)
        ws.setMinimumWidth(500, for: 1)
        ws.setViewport(laptopViewport, for: "A")
        #expect(minimum(ws, a1) == 500)
    }

    @Test func theMinimumSurvivesRemoveSpaceAndReinsert() {
        var ws = workspaces()
        fill(&ws, [1])
        ws.setMinimumWidth(800, for: 1)
        let windows = ws.removeSpace(a1)
        ws.setActiveSpace(1, on: "A")
        ws.insert(windows[0], into: a1)
        #expect(minimum(ws, a1) == 800)
    }

    @Test func theMinimumSurvivesRemoveDisplayAndReinsert() {
        var ws = workspaces()
        fill(&ws, [1])
        ws.setMinimumWidth(800, for: 1)
        let windows = ws.removeDisplay("A")
        ws.setViewport(laptopViewport, for: "B")
        ws.setActiveSpace(4, on: "B")
        ws.insert(windows[0], into: key("B", 4))
        #expect(minimum(ws, key("B", 4)) == 800)
    }
}

@Suite struct WorkspacesReplaceMinimumTests {
    @Test func replaceCopiesTheMinimumToTheNewWindow() {
        var ws = workspaces()
        fill(&ws, [1])
        ws.setMinimumWidth(500, for: 1)
        _ = ws.replace(1, with: 2)
        #expect(ws.minimumWidths[2] == 500)
    }

    @Test func theCopiedMinimumSurvivesRemoveAndInsertElsewhere() {
        var ws = workspaces()
        fill(&ws, [1])
        ws.setMinimumWidth(500, for: 1)
        _ = ws.replace(1, with: 2)
        ws.remove(2)
        ws.insert(2, into: a2)
        #expect(minimum(ws, a2) == 500)
    }

    @Test func theNewWindowsOwnMinimumWinsOnTheColumn() {
        var ws = workspaces()
        fill(&ws, [1])
        ws.setMinimumWidth(500, for: 1)
        ws.setMinimumWidth(300, for: 2)
        _ = ws.replace(1, with: 2)
        #expect(minimum(ws, a1) == 300)
        #expect(ws.minimumWidths[2] == 300)
    }

    @Test func noMinimumForEitherLeavesNoEntry() {
        var ws = workspaces()
        fill(&ws, [1])
        _ = ws.replace(1, with: 2)
        #expect(ws.minimumWidths[2] == nil)
    }
}

@Suite struct WorkspacesActiveStripActionTests {
    private func fiveWindows() -> Workspaces {
        var ws = workspaces()
        fill(&ws, [1, 2, 3, 4, 5])
        return ws
    }

    @Test func toggleMaximizeActsOnTheActiveStrip() {
        var ws = workspaces()
        fill(&ws, [1, 2])
        ws.toggleMaximize(on: "A")
        #expect(ws.strip(a1)?.columns[1].width == 1)
    }

    @Test func moveLeftActsOnTheActiveStrip() {
        var ws = workspaces()
        fill(&ws, [1, 2, 3])
        ws.moveLeft(on: "A")
        #expect(ws.strip(a1)?.windows == [1, 3, 2])
        #expect(ws.strip(a1)?.focusedWindow == 3)
    }

    @Test func moveRightActsOnTheActiveStrip() {
        var ws = workspaces()
        fill(&ws, [1, 2, 3])
        ws.focusLeft(on: "A")
        ws.moveRight(on: "A")
        #expect(ws.strip(a1)?.windows == [1, 3, 2])
        #expect(ws.strip(a1)?.focusedWindow == 2)
    }

    @Test func actionsLeaveNonActiveStripsAlone() {
        var ws = workspaces()
        fill(&ws, [1, 2, 3])
        fill(&ws, [7, 8, 9], into: a2)
        let before = ws.strip(a2)
        ws.moveLeft(on: "A")
        #expect(ws.strip(a2) == before)
    }

    @Test func actionsOnADisplayWithNoActiveSpaceAreNoOps() {
        var ws = workspaces()
        fill(&ws, [1, 2, 3])
        let before = ws
        ws.moveLeft(on: "Z")
        #expect(ws == before)
    }
}
