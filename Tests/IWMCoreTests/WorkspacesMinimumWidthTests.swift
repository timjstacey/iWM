import Testing
import CoreGraphics
import IWMCore

private let a1 = key("A", 1)
private let a2 = key("A", 2)

/// Space 2 holds window 9 as master; window 1 will join it as a stack window with a 900 minimum,
/// which narrows the master to 1392 - 900 = 492 when the minimum is in force.
private func masterWidthInSpace2(_ ws: Workspaces) -> CGFloat? {
    var ws = ws
    ws.setActiveSpace(2, on: "A")
    return ws.layout(on: "A")?.frames[9]?.width
}

private func spaceTwoWithMaster9() -> Workspaces {
    var ws = workspaces()
    ws.insert(9, into: a2)
    ws.insert(1, into: a1)
    ws.setMinimumWidth(900, for: 1)
    return ws
}

@Suite struct WorkspacesMinimumWidthTests {
    @Test func startsWithNoMinimums() {
        #expect(workspaces().minimumWidths.isEmpty)
    }

    @Test func setMinimumWidthRecordsItEvenForAWindowInNoTile() {
        var ws = workspaces()
        ws.setMinimumWidth(500, for: 7)
        #expect(ws.minimumWidths[7] == 500)
    }

    @Test func setMinimumWidthShapesTheLayoutOfTheWindowsTile() {
        var ws = workspaces()
        fill(&ws, a1, [1, 2])
        ws.setMinimumWidth(800, for: 2)
        #expect(near(ws.layout(on: "A")?.frames[2]?.width, 800))
        #expect(near(ws.layout(on: "A")?.frames[1]?.width, 592))
    }

    @Test func theMinimumSurvivesRemoveAndInsertIntoAnotherSpace() {
        var ws = spaceTwoWithMaster9()
        ws.remove(1)
        ws.insert(1, into: a2)
        #expect(near(masterWidthInSpace2(ws), 492))
    }

    @Test func theMinimumSurvivesRemoveAndAppendIntoAnotherSpace() {
        var ws = spaceTwoWithMaster9()
        ws.remove(1)
        ws.append(1, into: a2)
        #expect(near(masterWidthInSpace2(ws), 492))
    }

    @Test func aQueuedInsertGetsTheMinimumWhenTheViewportArrives() {
        var ws = Workspaces()
        ws.setActiveSpace(1, on: "A")
        ws.insert(9, into: a1)
        ws.insert(1, into: a1)
        ws.setMinimumWidth(900, for: 1)
        ws.setViewport(laptopViewport, for: "A")
        #expect(near(ws.layout(on: "A")?.frames[9]?.width, 492))
    }

    @Test func aQueuedAppendGetsTheMinimumWhenTheViewportArrives() {
        var ws = Workspaces()
        ws.setActiveSpace(1, on: "A")
        ws.insert(9, into: a1)
        ws.append(1, into: a1)
        ws.setMinimumWidth(900, for: 1)
        ws.setViewport(laptopViewport, for: "A")
        #expect(near(ws.layout(on: "A")?.frames[9]?.width, 492))
    }

    @Test func theMinimumSurvivesRemoveSpaceAndReinsert() {
        var ws = spaceTwoWithMaster9()
        let windows = ws.removeSpace(a1)
        ws.setActiveSpace(1, on: "A")
        ws.insert(windows[0], into: a2)
        #expect(near(masterWidthInSpace2(ws), 492))
    }

    @Test func theMinimumSurvivesRemoveDisplayAndReinsert() {
        var ws = spaceTwoWithMaster9()
        let windows = ws.removeDisplay("A")
        ws.setViewport(laptopViewport, for: "B")
        ws.setActiveSpace(4, on: "B")
        ws.insert(9, into: key("B", 4))
        ws.insert(windows[0], into: key("B", 4))
        ws.setActiveSpace(4, on: "B")
        #expect(near(ws.layout(on: "B")?.frames[9]?.width, 492))
    }
}

@Suite struct WorkspacesReplaceMinimumTests {
    @Test func replaceCopiesTheMinimumToTheNewWindow() {
        var ws = workspaces()
        fill(&ws, a1, [1])
        ws.setMinimumWidth(500, for: 1)
        ws.replace(1, with: 2)
        #expect(ws.minimumWidths[2] == 500)
    }

    @Test func theCopiedMinimumShapesTheLayout() {
        var ws = workspaces()
        fill(&ws, a1, [9, 1])
        ws.setMinimumWidth(900, for: 1)
        ws.replace(1, with: 2)
        #expect(near(ws.layout(on: "A")?.frames[9]?.width, 492))
    }

    @Test func theCopiedMinimumSurvivesRemoveAndInsertElsewhere() {
        var ws = workspaces()
        fill(&ws, a1, [1])
        ws.setMinimumWidth(500, for: 1)
        ws.replace(1, with: 2)
        ws.remove(2)
        ws.insert(2, into: a2)
        #expect(ws.minimumWidths[2] == 500)
    }

    @Test func theNewWindowsOwnMinimumWins() {
        var ws = workspaces()
        fill(&ws, a1, [9, 1])
        ws.setMinimumWidth(900, for: 1)
        ws.setMinimumWidth(800, for: 2)
        ws.replace(1, with: 2)
        #expect(ws.minimumWidths[2] == 800)
        #expect(near(ws.layout(on: "A")?.frames[9]?.width, 592))
    }

    @Test func noMinimumForEitherLeavesNoEntry() {
        var ws = workspaces()
        fill(&ws, a1, [1])
        ws.replace(1, with: 2)
        #expect(ws.minimumWidths[2] == nil)
    }
}
