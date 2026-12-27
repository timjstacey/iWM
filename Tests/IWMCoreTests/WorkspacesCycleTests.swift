import Testing
import CoreGraphics
import IWMCore

private let a1 = key("A", 1)
private let b7 = key("B", 7)

/// Display "A", Space 1: windows 1, 2, 3 with 1 focused (A in front when a deck).
private func space(deck: Bool) -> Workspaces {
    var ws = workspaces()
    fill(&ws, a1, [3, 2, 1])
    guard deck else { return ws }
    cycleToDeck(&ws, on: "A")
    return ws
}

@Suite struct WorkspacesCycleTests {
    @Test func focusNextActsOnTheActiveTileOfTheDisplay() {
        var ws = space(deck: false)
        ws.focusNext(on: "A")  // master 3, stack [2, 1], 1 focused: next wraps to the master
        #expect(ws.tile(a1)?.focused == 3)
    }

    @Test func focusPreviousActsOnTheActiveTileOfTheDisplay() {
        var ws = space(deck: false)
        ws.focusPrevious(on: "A")
        #expect(ws.tile(a1)?.focused == 2)
    }

    @Test func focusPreviousWalksTheDeckFrozenOrder() {
        var ws = space(deck: true)
        ws.focusPrevious(on: "A")
        ws.focusPrevious(on: "A")
        #expect(ws.tile(a1)?.focused == 3)
    }

    @Test func focusNextOnAnUnknownDisplayDoesNothing() {
        var ws = space(deck: true)
        let before = ws
        ws.focusNext(on: "nowhere")
        #expect(ws.tile(a1) == before.tile(a1))
    }

    @Test func focusNextLeavesTheOtherDisplayAlone() {
        var ws = twoDisplays()
        fill(&ws, a1, [3, 2, 1])
        fill(&ws, b7, [6, 5, 4])
        let before = ws.tile(b7)
        ws.focusNext(on: "A")
        #expect(ws.tile(b7) == before)
    }

    @Test func endCyclesClearsTheCycleOnEveryTile() {
        var ws = twoDisplays()
        fill(&ws, a1, [3, 2, 1])
        fill(&ws, b7, [6, 5, 4])
        cycleToDeck(&ws, on: "A")
        cycleToDeck(&ws, on: "B")
        ws.focusPrevious(on: "A")
        ws.focusPrevious(on: "B")
        ws.endCycles()
        #expect(ws.tile(a1)?.cycle == nil)
        #expect(ws.tile(b7)?.cycle == nil)
    }

    @Test func endCyclesClearsAnInactiveSpacesCycle() {
        var ws = space(deck: true)
        ws.focusPrevious(on: "A")
        ws.setActiveSpace(2, on: "A")
        ws.endCycles()
        #expect(ws.tile(a1)?.cycle == nil)
    }

    @Test func aPressAfterEndCyclesFlipsBack() {
        var ws = space(deck: true)
        ws.focusPrevious(on: "A")
        ws.endCycles()
        ws.focusPrevious(on: "A")
        #expect(ws.tile(a1)?.focused == 1)
    }
}
