import Testing
import CoreGraphics
import IWMCore

private let secondViewport = Viewport(frame: CGRect(x: 1440, y: 25, width: 1920, height: 1055))
private let narrowViewport = Viewport(frame: CGRect(x: 0, y: 30, width: 1000, height: 870))

private func key(_ display: String, _ space: UInt64) -> SpaceKey {
    SpaceKey(display: display, space: space)
}

/// Display "A" with the laptop viewport and active Space 1.
private func workspaces() -> Workspaces {
    var ws = Workspaces()
    ws.setViewport(laptopViewport, for: "A")
    ws.setActiveSpace(1, on: "A")
    return ws
}

private func twoDisplays() -> Workspaces {
    var ws = workspaces()
    ws.setViewport(secondViewport, for: "B")
    ws.setActiveSpace(7, on: "B")
    return ws
}

private func fill(_ ws: inout Workspaces, _ k: SpaceKey, _ ids: [WindowID]) {
    for id in ids { _ = ws.insert(id, into: k) }
}

@Suite struct WorkspacesInsertTests {
    @Test func insertGoesToTheGivenSpacesStrip() {
        var ws = workspaces()
        let result = ws.insert(1, into: key("A", 1))
        #expect(result)
        #expect(ws.strip(key("A", 1))?.windows == [1])
        #expect(ws.space(of: 1) == key("A", 1))
    }

    @Test func insertIntoUnseenSpaceCreatesItsStrip() {
        var ws = workspaces()
        let result = ws.insert(1, into: key("A", 5))
        #expect(result)
        #expect(ws.strip(key("A", 5))?.windows == [1])
    }

    @Test func insertIntoNonActiveSpaceLeavesActiveStripAlone() {
        var ws = workspaces()
        _ = ws.insert(1, into: key("A", 1))
        _ = ws.insert(2, into: key("A", 5))
        #expect(ws.strip(key("A", 1))?.windows == [1])
    }

    @Test func insertFailsWithoutViewportForDisplay() {
        var ws = workspaces()
        let result = ws.insert(1, into: key("Z", 1))
        #expect(!result)
        #expect(ws.space(of: 1) == nil)
    }

    @Test func insertFailsForWindowAlreadyInSameStrip() {
        var ws = workspaces()
        _ = ws.insert(1, into: key("A", 1))
        let result = ws.insert(1, into: key("A", 1))
        #expect(!result)
        #expect(ws.strip(key("A", 1))?.windows == [1])
    }

    @Test func insertFailsForWindowAlreadyInAnotherSpace() {
        var ws = workspaces()
        _ = ws.insert(1, into: key("A", 1))
        let result = ws.insert(1, into: key("A", 2))
        #expect(!result)
        #expect(ws.space(of: 1) == key("A", 1))
    }

    @Test func insertFailsForWindowAlreadyOnAnotherDisplay() {
        var ws = twoDisplays()
        _ = ws.insert(1, into: key("A", 1))
        let result = ws.insert(1, into: key("B", 7))
        #expect(!result)
    }
}

@Suite struct WorkspacesActiveSpaceTests {
    @Test func setActiveSpaceRecordsItAndCreatesEmptyStrip() {
        var ws = Workspaces()
        ws.setViewport(laptopViewport, for: "A")
        ws.setActiveSpace(3, on: "A")
        #expect(ws.activeSpace(on: "A") == 3)
        #expect(ws.strip(key("A", 3))?.windows == [])
    }

    @Test func unknownDisplayHasNoActiveSpace() {
        #expect(workspaces().activeSpace(on: "Z") == nil)
    }

    @Test func switchingActiveSpaceKeepsOtherStripFocusAndOffset() {
        var ws = workspaces()
        fill(&ws, key("A", 1), [1, 2, 3])
        ws.focusLeft(on: "A")
        let before = ws.strip(key("A", 1))
        ws.setActiveSpace(2, on: "A")
        fill(&ws, key("A", 2), [4, 5, 6, 7])
        ws.focusLeft(on: "A")
        #expect(ws.activeSpace(on: "A") == 2)
        #expect(ws.strip(key("A", 1)) == before)
        #expect(ws.strip(key("A", 1))?.focusedWindow == 2)
        #expect(near(ws.strip(key("A", 1))?.viewOffset, 712))
    }

    @Test func switchingBackToASpaceFindsItsStripAsLeft() {
        var ws = workspaces()
        fill(&ws, key("A", 1), [1, 2, 3])
        let before = ws.strip(key("A", 1))
        ws.setActiveSpace(2, on: "A")
        ws.setActiveSpace(1, on: "A")
        #expect(ws.strip(key("A", 1)) == before)
    }
}

@Suite struct WorkspacesRemoveTests {
    @Test func removeFindsTheHoldingStripAndReturnsItsKey() {
        var ws = workspaces()
        fill(&ws, key("A", 1), [1, 2])
        fill(&ws, key("A", 2), [3, 4])
        let result = ws.remove(4)
        #expect(result == key("A", 2))
        #expect(ws.strip(key("A", 2))?.windows == [3])
        #expect(ws.strip(key("A", 1))?.windows == [1, 2])
        #expect(ws.space(of: 4) == nil)
    }

    @Test func removeAbsentWindowReturnsNil() {
        var ws = workspaces()
        fill(&ws, key("A", 1), [1])
        let result = ws.remove(9)
        #expect(result == nil)
    }

    @Test func removeSpaceReturnsWindowsInStripOrder() {
        var ws = workspaces()
        fill(&ws, key("A", 1), [1, 2, 3])
        let result = ws.removeSpace(key("A", 1))
        #expect(result == [1, 2, 3])
        #expect(ws.strip(key("A", 1)) == nil)
        #expect(ws.space(of: 2) == nil)
    }

    @Test func removeActiveSpaceClearsActiveEntry() {
        var ws = workspaces()
        fill(&ws, key("A", 1), [1])
        _ = ws.removeSpace(key("A", 1))
        #expect(ws.activeSpace(on: "A") == nil)
    }

    @Test func removeNonActiveSpaceKeepsActiveEntry() {
        var ws = workspaces()
        fill(&ws, key("A", 2), [1])
        _ = ws.removeSpace(key("A", 2))
        #expect(ws.activeSpace(on: "A") == 1)
    }

    @Test func removedSpaceWindowsCanBeReinserted() {
        var ws = workspaces()
        fill(&ws, key("A", 2), [1, 2])
        let handedBack = ws.removeSpace(key("A", 2))
        fill(&ws, key("A", 1), handedBack)
        #expect(ws.strip(key("A", 1))?.windows == [1, 2])
    }
}

@Suite struct WorkspacesFocusTests {
    @Test func focusLeftActsOnActiveStrip() {
        var ws = workspaces()
        fill(&ws, key("A", 1), [1, 2, 3])
        ws.focusLeft(on: "A")
        #expect(ws.strip(key("A", 1))?.focusedWindow == 2)
    }

    @Test func focusRightActsOnActiveStrip() {
        var ws = workspaces()
        fill(&ws, key("A", 1), [1, 2, 3])
        ws.focusLeft(on: "A")
        ws.focusRight(on: "A")
        #expect(ws.strip(key("A", 1))?.focusedWindow == 3)
    }

    @Test func focusDoesNotTouchInactiveStripOfSameDisplay() {
        var ws = workspaces()
        fill(&ws, key("A", 2), [4, 5, 6])
        let before = ws.strip(key("A", 2))
        ws.focusLeft(on: "A")
        #expect(ws.strip(key("A", 2)) == before)
    }

    @Test func focusOnOneDisplayDoesNotTouchTheOther() {
        var ws = twoDisplays()
        fill(&ws, key("A", 1), [1, 2, 3])
        fill(&ws, key("B", 7), [4, 5, 6])
        ws.focusLeft(on: "A")
        #expect(ws.strip(key("A", 1))?.focusedWindow == 2)
        #expect(ws.strip(key("B", 7))?.focusedWindow == 6)
    }

    @Test func focusOnDisplayWithoutActiveSpaceIsNoOp() {
        var ws = workspaces()
        fill(&ws, key("A", 1), [1, 2])
        ws.focusLeft(on: "Z")
        #expect(ws.strip(key("A", 1))?.focusedWindow == 2)
    }
}

@Suite struct WorkspacesLayoutTests {
    @Test func layoutIsSolverOfActiveStripWithDisplayViewport() {
        var ws = workspaces()
        fill(&ws, key("A", 1), [1, 2, 3])
        let strip = ws.strip(key("A", 1)) ?? Strip()
        #expect(ws.layout(on: "A") == Solver.solve(strip, in: laptopViewport))
    }

    @Test func layoutUsesActiveSpaceNotOtherSpaces() {
        var ws = workspaces()
        fill(&ws, key("A", 1), [1, 2, 3])
        ws.setActiveSpace(2, on: "A")
        fill(&ws, key("A", 2), [9])
        #expect(ws.layout(on: "A")?.frames.keys.sorted() == [9])
    }

    @Test func displaysAreLaidOutIndependentlyWithTheirOwnViewports() {
        var ws = twoDisplays()
        fill(&ws, key("A", 1), [1])
        fill(&ws, key("B", 7), [2])
        #expect(near(ws.layout(on: "A")?.frames[1], CGRect(x: 16, y: 46, width: 696, height: 838)))
        #expect(near(ws.layout(on: "B")?.frames[2], CGRect(x: 1456, y: 41, width: 936, height: 1023)))
    }

    @Test func activeSpacesAreIndependentPerDisplay() {
        let ws = twoDisplays()
        #expect(ws.activeSpace(on: "A") == 1)
        #expect(ws.activeSpace(on: "B") == 7)
    }

    @Test func layoutIsNilWithoutActiveSpace() {
        #expect(Workspaces().layout(on: "A") == nil)
    }

    @Test func emptyActiveStripLaysOutNothing() {
        let layout = workspaces().layout(on: "A")
        #expect(layout?.frames.isEmpty == true)
        #expect(layout?.parked.isEmpty == true)
    }
}

@Suite struct WorkspacesViewportTests {
    @Test func setViewportRefitsActiveStrip() {
        var ws = workspaces()
        fill(&ws, key("A", 1), [1, 2, 3])
        ws.setViewport(narrowViewport, for: "A")
        #expect(near(ws.strip(key("A", 1))?.viewOffset, 492))
    }

    @Test func setViewportRefitsInactiveStripsOfThatDisplay() {
        var ws = workspaces()
        fill(&ws, key("A", 2), [1, 2, 3])
        ws.setViewport(narrowViewport, for: "A")
        #expect(near(ws.strip(key("A", 2))?.viewOffset, 492))
    }

    @Test func setViewportLeavesOtherDisplayAlone() {
        var ws = twoDisplays()
        fill(&ws, key("B", 7), [1, 2, 3])
        let before = ws.strip(key("B", 7))
        ws.setViewport(narrowViewport, for: "A")
        #expect(ws.strip(key("B", 7)) == before)
    }

    @Test func layoutUsesTheNewViewport() {
        var ws = workspaces()
        fill(&ws, key("A", 1), [1])
        ws.setViewport(narrowViewport, for: "A")
        #expect(near(ws.layout(on: "A")?.frames[1], CGRect(x: 16, y: 46, width: 476, height: 838)))
    }
}
