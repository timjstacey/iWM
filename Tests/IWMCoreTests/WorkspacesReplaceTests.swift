import Testing
import CoreGraphics
import IWMCore

private let spaceA1 = SpaceKey(display: "A", space: 1)
private let spaceA5 = SpaceKey(display: "A", space: 5)

/// Display "A" with the laptop viewport and active Space 1.
private func workspaces() -> Workspaces {
    var ws = Workspaces()
    ws.setViewport(laptopViewport, for: "A")
    ws.setActiveSpace(1, on: "A")
    return ws
}

private func fill(_ ws: inout Workspaces, _ key: SpaceKey, _ ids: [WindowID]) {
    for id in ids { ws.insert(id, into: key) }
}

@Suite struct WorkspacesReplaceTests {
    @Test func replaceSwapsTheWindowInItsStripAndReturnsTheSpace() {
        var ws = workspaces()
        fill(&ws, spaceA1, [1, 2, 3])
        let key = ws.replace(2, with: 9)
        #expect(key == spaceA1)
        #expect(ws.strip(spaceA1)?.windows == [1, 9, 3])
        #expect(ws.space(of: 2) == nil)
        #expect(ws.space(of: 9) == spaceA1)
    }

    @Test func replaceWorksInANonActiveSpace() {
        var ws = workspaces()
        fill(&ws, spaceA5, [4, 5])
        let key = ws.replace(5, with: 9)
        #expect(key == spaceA5)
        #expect(ws.strip(spaceA5)?.windows == [4, 9])
    }

    @Test func replaceOfAWindowInNoStripIsANilNoOp() {
        var ws = workspaces()
        fill(&ws, spaceA1, [1])
        let before = ws
        let key = ws.replace(7, with: 9)
        #expect(key == nil)
        #expect(ws == before)
    }

    @Test func replaceWithAWindowInAnotherSpaceIsANilNoOp() {
        var ws = workspaces()
        fill(&ws, spaceA1, [1])
        fill(&ws, spaceA5, [2])
        let before = ws
        let key = ws.replace(1, with: 2)
        #expect(key == nil)
        #expect(ws == before)
    }

    @Test func replaceWithAWindowInTheSameStripIsANilNoOp() {
        var ws = workspaces()
        fill(&ws, spaceA1, [1, 2])
        let before = ws
        let key = ws.replace(1, with: 2)
        #expect(key == nil)
        #expect(ws == before)
    }

    @Test func applyReplaceIntentSwapsTheWindow() {
        var ws = workspaces()
        fill(&ws, spaceA1, [1, 2])
        ws.apply([.replace(1, with: 9)])
        #expect(ws.strip(spaceA1)?.windows == [9, 2])
    }

    @Test func applyReplaceIntentOfAnUnknownWindowChangesNothing() {
        var ws = workspaces()
        fill(&ws, spaceA1, [1, 2])
        let before = ws
        ws.apply([.replace(7, with: 9)])
        #expect(ws == before)
    }
}

@Suite struct WorkspacesFocusWindowTests {
    @Test func focusSelectsTheWindowInTheActiveStrip() {
        var ws = workspaces()
        fill(&ws, spaceA1, [1, 2, 3])
        let result = ws.focus(1)
        #expect(result)
        #expect(ws.strip(spaceA1)?.focusedWindow == 1)
    }

    @Test func focusWorksInANonActiveSpace() {
        var ws = workspaces()
        fill(&ws, spaceA5, [4, 5, 6])
        let result = ws.focus(4)
        #expect(result)
        #expect(ws.strip(spaceA5)?.focusedWindow == 4)
    }

    @Test func focusOfAWindowInNoStripIsFalseAndChangesNothing() {
        var ws = workspaces()
        fill(&ws, spaceA1, [1, 2])
        let before = ws
        let result = ws.focus(7)
        #expect(!result)
        #expect(ws == before)
    }
}
