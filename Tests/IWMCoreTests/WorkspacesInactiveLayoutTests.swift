import Testing
import CoreGraphics
import IWMCore

/// "A" with windows 1, 2 on active Space 1 and windows 3, 4, 5 on inactive Space 5.
private func withInactiveSpace() -> Workspaces {
    var ws = workspaces()
    fill(&ws, key("A", 1), [1, 2])
    fill(&ws, key("A", 5), [3, 4, 5])
    return ws
}

@Suite struct WorkspacesInactiveLayoutTests {
    @Test func layoutOfTheActiveSpaceEqualsLayoutOnItsDisplay() {
        let ws = withInactiveSpace()
        #expect(ws.layout(of: key("A", 1)) != nil)
        #expect(ws.layout(of: key("A", 1)) == ws.layout(on: "A"))
    }

    @Test func layoutOfAnInactiveSpaceIsWhatItWouldBeOnceActive() {
        var active = withInactiveSpace()
        active.setActiveSpace(5, on: "A")
        let expected = active.layout(on: "A")
        #expect(expected?.frames.keys.sorted() == [3, 4, 5])
        #expect(withInactiveSpace().layout(of: key("A", 5)) == expected)
    }

    @Test func layoutOfAnInactiveSpaceUsesTheLearnedMinimums() {
        var ws = withInactiveSpace()
        var active = withInactiveSpace()
        active.setActiveSpace(5, on: "A")
        ws.setMinimumWidth(900, for: 3)
        active.setMinimumWidth(900, for: 3)
        #expect(ws.layout(of: key("A", 5)) == active.layout(on: "A"))
    }

    @Test func layoutOfASpaceWithoutATileIsNil() {
        #expect(withInactiveSpace().layout(of: key("A", 9)) == nil)
    }

    @Test func layoutOfADisplayWithoutAViewportIsNil() {
        var ws = withInactiveSpace()
        ws.insert(7, into: key("Z", 3))
        #expect(ws.layout(of: key("Z", 3)) == nil)
    }

    @Test func allLayoutsHoldsEveryTileIncludingInactiveOnes() {
        let ws = withInactiveSpace()
        #expect(Set(ws.allLayouts.keys) == [key("A", 1), key("A", 5)])
        #expect(ws.allLayouts[key("A", 5)] == ws.layout(of: key("A", 5)))
        #expect(ws.allLayouts[key("A", 1)] == ws.layout(on: "A"))
    }

    @Test func allLayoutsSkipsTilesOnDisplaysWithoutAViewport() {
        var ws = withInactiveSpace()
        ws.insert(7, into: key("Z", 3))
        #expect(ws.allLayouts[key("Z", 3)] == nil)
        #expect(ws.allLayouts.count == 2)
    }
}
