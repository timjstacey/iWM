import Testing
import CoreGraphics
import IWMCore

private let a1 = key("A", 1)
private let b7 = key("B", 7)

/// Display "A", Space 1: master 1, stack 2 and 3, 3 focused.
private func threeWindows() -> Workspaces {
    var ws = workspaces()
    fill(&ws, a1, [1, 2, 3])
    return ws
}

private func frame(_ ws: Workspaces, _ window: WindowID) -> CGRect? {
    ws.layout(on: "A")?.frames[window]
}

private func rotate(_ ws: inout Workspaces, forward: Bool, on display: String) {
    guard forward else {
        ws.movePrevious(on: display)
        return
    }
    ws.moveNext(on: display)
}

@Suite struct WorkspacesRotateTests {
    @Test func moveNextActsOnTheActiveTileOfTheDisplay() {
        var ws = threeWindows()
        ws.moveNext(on: "A")
        #expect(ws.tile(a1)?.windows == [3, 1, 2])
    }

    @Test func movePreviousActsOnTheActiveTileOfTheDisplay() {
        var ws = threeWindows()
        ws.movePrevious(on: "A")
        #expect(ws.tile(a1)?.windows == [2, 3, 1])
    }

    @Test func windowsTakeTheFramesOfTheirNewPlaces() {
        let before = threeWindows()
        var ws = before
        ws.moveNext(on: "A")
        #expect(near(frame(ws, 3), frame(before, 1) ?? .null))
        #expect(near(frame(ws, 1), frame(before, 2) ?? .null))
        #expect(near(frame(ws, 2), frame(before, 3) ?? .null))
    }

    @Test(arguments: [true, false])
    func anUnknownDisplayDoesNothing(forward: Bool) {
        var ws = threeWindows()
        let before = ws.tile(a1)
        rotate(&ws, forward: forward, on: "nowhere")
        #expect(ws.tile(a1) == before)
    }

    @Test(arguments: [true, false])
    func theOtherDisplayIsLeftAlone(forward: Bool) {
        var ws = twoDisplays()
        fill(&ws, a1, [1, 2, 3])
        fill(&ws, b7, [4, 5, 6])
        let before = ws.tile(b7)
        rotate(&ws, forward: forward, on: "A")
        #expect(ws.tile(b7) == before)
    }

    @Test(arguments: [true, false])
    func anInactiveSpaceIsLeftAlone(forward: Bool) {
        var ws = threeWindows()
        ws.setActiveSpace(2, on: "A")
        let before = ws.tile(a1)
        rotate(&ws, forward: forward, on: "A")
        #expect(ws.tile(a1) == before)
    }
}
