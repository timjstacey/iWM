import Testing
import CoreGraphics
import IWMCore

@Suite struct WorkspacesOrientationTests {
    private let key = SpaceKey(display: "A", space: 1)

    /// Three windows on a landscape display, the ratio moved off its default.
    private func landscapeWorkspaces() -> Workspaces {
        var ws = Workspaces()
        ws.setViewport(landscapeViewport, for: "A")
        ws.setActiveSpace(1, on: "A")
        for id: WindowID in [1, 2, 3] { ws.insert(id, into: key) }
        ws.focus(1)
        ws.resize(.right, on: "A")
        return ws
    }

    private func solved(_ ws: Workspaces, _ viewport: Viewport, _ orientation: Orientation) -> Layout? {
        guard let tile = ws.tile(key) else { return nil }
        return Solver.solve(tile, in: viewport, orientation: orientation)
    }

    @Test func aPortraitViewportGivesThePortraitSolve() {
        var ws = landscapeWorkspaces()
        ws.setViewport(portraitViewport, for: "A")
        #expect(ws.layout(on: "A") == solved(ws, portraitViewport, .portrait))
    }

    @Test func theRatioAndWeightsSurviveTheOrientationChange() {
        var ws = landscapeWorkspaces()
        let before = ws.tile(key)
        #expect(before?.ratio != 0.5)
        ws.setViewport(portraitViewport, for: "A")
        #expect(ws.tile(key) == before)
    }

    @Test func goingBackToLandscapeGivesTheLandscapeFramesAgain() {
        var ws = landscapeWorkspaces()
        let before = ws.layout(on: "A")
        ws.setViewport(portraitViewport, for: "A")
        ws.setViewport(landscapeViewport, for: "A")
        #expect(ws.layout(on: "A") == before)
    }
}
