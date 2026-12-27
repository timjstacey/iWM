import Testing
import IWMCore

private let orientations: [Orientation] = [.landscape, .portrait]

/// Runs `step` on the tile `count` times and returns the focused window after each.
private func walk(_ tile: inout Tile, _ count: Int, _ step: (inout Tile) -> Void) -> [WindowID?] {
    var visited: [WindowID?] = []
    for _ in 0..<count {
        step(&tile)
        visited.append(tile.focused)
    }
    return visited
}

@Suite struct TileMasterDeckWalkTests {
    // [1 | 2 3 4], focused 4: recency [4, 3, 2, 1], deck order [4, 3, 2].

    @Test(arguments: orientations)
    func focusDownWalksOnlyTheDeckWindowsBackToFront(orientation: Orientation) {
        var tile = masterDeckOf([1, 2, 3, 4])
        #expect(walk(&tile, 4) { $0.focus(.down, orientation) } == [2, 3, 4, 2])
    }

    @Test(arguments: orientations)
    func focusUpWalksTheDeckWindowsTheOtherWay(orientation: Orientation) {
        var tile = masterDeckOf([1, 2, 3, 4])
        #expect(walk(&tile, 4) { $0.focus(.up, orientation) } == [3, 2, 4, 3])
    }

    @Test func theWalkSkipsAMasterThatWasFocusedRecently() {
        var tile = masterDeckOf([1, 2, 3, 4], focusing: [1, 3])  // recency [3, 1, 4, 2]
        #expect(walk(&tile, 3) { $0.focus(.down, .landscape) } == [2, 4, 3])
    }

    @Test func theWalkOrderHoldsTheDeckWindowsAlone() {
        var tile = masterDeckOf([1, 2, 3, 4])
        tile.focus(.down, .landscape)
        #expect(tile.cycle?.order == [4, 3, 2])
    }

    @Test func releasingTheKeysStartsTheNextWalkFromTheNewFront() {
        var tile = masterDeckOf([1, 2, 3, 4])
        tile.focus(.up, .landscape)
        tile.endCycle()
        tile.focus(.up, .landscape)
        #expect(tile.focused == 4)
    }

    @Test(arguments: orientations, [Direction.up, .down])
    func theWalkDoesNothingWithOneDeckWindow(orientation: Orientation, direction: Direction) {
        var tile = masterDeckOf([1, 2])
        let before = tile
        tile.focus(direction, orientation)
        #expect(tile == before)
    }
}

@Suite struct TileMasterDeckRingTests {
    @Test func focusNextWalksTheMasterThenTheStackInFixedOrder() {
        var tile = masterDeckOf([1, 2, 3, 4], focusing: [3, 1])
        #expect(walk(&tile, 5) { $0.focusNext() } == [2, 3, 4, 1, 2])
    }

    @Test func focusPreviousWalksTheRingBackwards() {
        var tile = masterDeckOf([1, 2, 3, 4], focusing: [3, 1])
        #expect(walk(&tile, 5) { $0.focusPrevious() } == [4, 3, 2, 1, 4])
    }

    @Test func theRingClearsTheDeckWalk() {
        var tile = masterDeckOf([1, 2, 3, 4])
        tile.focus(.down, .landscape)  // 2
        #expect(tile.cycle != nil)
        tile.focusNext()
        #expect(tile.focused == 3)
        #expect(tile.cycle == nil)
    }
}
