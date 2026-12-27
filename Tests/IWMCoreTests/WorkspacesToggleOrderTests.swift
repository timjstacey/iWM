import Testing
import IWMCore

private let a1 = key("A", 1)
private let b7 = key("B", 7)

private func recency(_ ws: Workspaces, _ k: SpaceKey) -> [WindowID] {
    ws.tile(k)?.recency ?? []
}

@Suite struct WorkspacesToggleOrderTests {
    private func filled() -> Workspaces {
        var ws = twoDisplays()
        fill(&ws, a1, [1, 2, 3])
        fill(&ws, b7, [4, 5, 6])
        return ws
    }

    @Test func intoTheDeckOrdersOnlyThatDisplaysActiveTile() {
        var ws = filled()
        let otherBefore = recency(ws, b7)
        ws.cycleLayout(on: "A")  // master-deck
        ws.cycleLayout(on: "A", frontToBack: [1, 3, 2, 6, 5, 4])
        #expect(ws.tile(a1)?.layout == .deck)
        #expect(recency(ws, a1) == [1, 3, 2])
        #expect(recency(ws, b7) == otherBefore)
        #expect(ws.tile(b7)?.layout == .masterStack)
    }

    @Test func outOfTheDeckIgnoresTheOrder() {
        var ws = filled()
        cycleToDeck(&ws, on: "A")
        let before = recency(ws, a1)
        ws.cycleLayout(on: "A", frontToBack: [1, 2, 3])
        #expect(ws.tile(a1)?.layout == .masterStack)
        #expect(recency(ws, a1) == before)
    }

    @Test func anEmptyOrderLeavesRecencyAsIs() {
        var ws = filled()
        let before = recency(ws, a1)
        ws.cycleLayout(on: "A", frontToBack: [])
        ws.cycleLayout(on: "A", frontToBack: [])
        #expect(ws.tile(a1)?.layout == .deck)
        #expect(recency(ws, a1) == before)
    }

    @Test func orderingOneSpaceLeavesTheOthersAlone() {
        var ws = filled()
        let other = ws.tile(b7)
        ws.orderRecency(of: a1, frontToBack: [6, 1, 5, 3, 2])
        #expect(recency(ws, a1) == [1, 3, 2])
        #expect(ws.tile(a1)?.focused == 1)
        #expect(ws.tile(b7) == other)
    }
}
