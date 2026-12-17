import Testing
import IWMCore

/// A deck of 1 (A, in front), 2 (B) and 3 (C): recency [1, 2, 3].
private func abc() -> Tile {
    var tile = Tile(layout: .deck)
    for id: WindowID in [3, 2, 1] { tile.insert(id) }
    return tile
}

/// Runs `step` on the tile `count` times and returns the focused window after each.
private func walk(_ tile: inout Tile, _ count: Int, _ step: (inout Tile) -> Void) -> [WindowID?] {
    var visited: [WindowID?] = []
    for _ in 0..<count {
        step(&tile)
        visited.append(tile.focused)
    }
    return visited
}

private func next(_ tile: inout Tile) { tile.focusNext() }
private func previous(_ tile: inout Tile) { tile.focusPrevious() }

@Suite struct TileCycleFewWindowsTests {
    @Test(arguments: LayoutChoice.allCases, [0, 1])
    func fewerThanTwoWindowsDoNothing(choice: LayoutChoice, count: Int) {
        var tile = choice.tile()
        for id in 0..<count { tile.insert(WindowID(UInt32(id + 1))) }
        let before = tile
        tile.focusNext()
        tile.focusPrevious()
        #expect(tile == before)
        #expect(tile.cycle == nil)
    }
}

@Suite struct TileCycleMasterStackTests {
    @Test func nextWalksMasterThenStackTopToBottomAndWraps() {
        var tile = tileOf([1, 2, 3, 4], focus: 1)
        #expect(walk(&tile, 5, next) == [2, 3, 4, 1, 2])
    }

    @Test func previousWalksTheRingBackwardsAndWraps() {
        var tile = tileOf([1, 2, 3, 4], focus: 1)
        #expect(walk(&tile, 5, previous) == [4, 3, 2, 1, 4])
    }

    @Test func masterStackLeavesNoCycle() {
        var tile = tileOf([1, 2, 3])
        tile.focusNext()
        #expect(tile.cycle == nil)
    }

    @Test func focusedWindowGoesToTheFrontOfTheRecency() {
        var tile = tileOf([1, 2, 3], focus: 1)
        tile.focusNext()
        #expect(tile.recency.first == 2)
    }

    @Test func masterStackOrderIsUntouched() {
        var tile = tileOf([1, 2, 3, 4], focus: 1)
        _ = walk(&tile, 3, next)
        #expect(tile.windows == [1, 2, 3, 4])
    }
}

@Suite struct TileCycleDeckTests {
    @Test func previousThreeTimesWalksBCA() {
        var tile = abc()
        #expect(walk(&tile, 3, previous) == [2, 3, 1])
    }

    @Test func nextThreeTimesWalksCBA() {
        var tile = abc()
        #expect(walk(&tile, 3, next) == [3, 2, 1])
    }

    @Test func previousThenNextReturnsToBThenA() {
        var tile = abc()
        tile.focusPrevious()
        tile.focusNext()
        #expect(tile.focused == 1)
    }

    @Test func previousReleasePreviousFlipsBackToTheFirstWindow() {
        var tile = abc()
        tile.focusPrevious()
        tile.endCycle()
        tile.focusPrevious()
        #expect(tile.focused == 1)
    }

    @Test func nextWithReleasesBetweenWalksCBA() {
        var tile = abc()
        var visited: [WindowID?] = []
        for _ in 0..<3 {
            tile.focusNext()
            visited.append(tile.focused)
            tile.endCycle()
        }
        #expect(visited == [3, 2, 1])
    }

    @Test func aPressStartsAFrozenCycleOverTheRecency() {
        var tile = abc()
        tile.focusPrevious()
        #expect(tile.cycle?.order == [1, 2, 3])
        #expect(tile.cycle?.index == 1)
    }

    @Test func nextStartsTheIndexAtTheBackOfTheOrder() {
        var tile = abc()
        tile.focusNext()
        #expect(tile.cycle?.order == [1, 2, 3])
        #expect(tile.cycle?.index == 2)
    }

    @Test func theOrderStaysFrozenWhileRecencyChanges() {
        var tile = abc()
        _ = walk(&tile, 2, previous)
        #expect(tile.cycle?.order == [1, 2, 3])
        #expect(tile.recency == [3, 2, 1])
    }

    @Test func aPressPutsTheFocusedWindowFirstInTheRecency() {
        var tile = abc()
        tile.focusPrevious()
        #expect(tile.recency == [2, 1, 3])
    }

    @Test func endCycleClearsTheCycle() {
        var tile = abc()
        tile.focusPrevious()
        tile.endCycle()
        #expect(tile.cycle == nil)
    }

    @Test func endCycleWithoutACycleChangesNothing() {
        var tile = abc()
        let before = tile
        tile.endCycle()
        #expect(tile == before)
    }

    @Test func togglingTheLayoutClearsTheCycle() {
        var tile = abc()
        tile.focusPrevious()
        tile.toggleLayout()
        #expect(tile.cycle == nil)
    }

    @Test func replaceMapsTheWindowInsideTheCycleOrder() {
        var tile = abc()
        tile.focusPrevious()
        tile.replace(3, with: 9)
        #expect(tile.cycle?.order == [1, 2, 9])
    }

    @Test func aCycleSurvivesAReplaceAndKeepsWalking() {
        var tile = abc()
        tile.focusPrevious()
        tile.replace(3, with: 9)
        tile.focusPrevious()
        #expect(tile.focused == 9)
    }
}

@Suite struct TileCycleRestartTests {
    @Test func movingFocusMidCycleRestartsFromTheNewFront() {
        var tile = abc()
        tile.focusPrevious()  // 2; frozen order [1, 2, 3]
        tile.focus(3)  // recency [3, 2, 1]
        tile.focusPrevious()
        #expect(tile.focused == 2)
        #expect(tile.cycle?.order == [3, 2, 1])
        #expect(tile.cycle?.index == 1)
    }

    @Test func aWindowJoiningMidCycleRestartsTheCycle() {
        var tile = abc()
        tile.focusPrevious()  // 2; recency [2, 1, 3]
        tile.append(4)  // recency [2, 1, 3, 4], focus stays
        tile.focusPrevious()
        #expect(tile.focused == 1)
        #expect(tile.cycle?.order == [2, 1, 3, 4])
    }

    @Test func aWindowLeavingMidCycleRestartsTheCycle() {
        var tile = abc()
        tile.focusPrevious()  // 2; recency [2, 1, 3]
        tile.remove(3)
        tile.focusPrevious()
        #expect(tile.focused == 1)
        #expect(tile.cycle?.order == [2, 1])
    }
}

@Suite struct TileCycleDirectionTests {
    @Test(arguments: [Orientation.landscape, .portrait])
    func focusUpThreeTimesWalksBCA(orientation: Orientation) {
        var tile = abc()
        #expect(walk(&tile, 3) { $0.focus(.up, orientation) } == [2, 3, 1])
    }

    @Test(arguments: [Orientation.landscape, .portrait])
    func focusDownThreeTimesWalksCBA(orientation: Orientation) {
        var tile = abc()
        #expect(walk(&tile, 3) { $0.focus(.down, orientation) } == [3, 2, 1])
    }

    @Test func focusUpStartsACycleLikeFocusPrevious() {
        var viaDirection = abc()
        var viaAction = abc()
        viaDirection.focus(.up, .landscape)
        viaAction.focusPrevious()
        #expect(viaDirection == viaAction)
    }

    @Test func focusDownStartsACycleLikeFocusNext() {
        var viaDirection = abc()
        var viaAction = abc()
        viaDirection.focus(.down, .landscape)
        viaAction.focusNext()
        #expect(viaDirection == viaAction)
    }

    @Test(arguments: [Direction.left, .right])
    func leftAndRightStartNoCycle(direction: Direction) {
        var tile = abc()
        tile.focus(direction, .landscape)
        #expect(tile.cycle == nil)
    }

    @Test(arguments: [Direction.up, .down])
    func masterStackDirectionalFocusStartsNoCycle(direction: Direction) {
        var tile = tileOf([1, 2, 3])
        tile.focus(direction, .landscape)
        #expect(tile.cycle == nil)
    }
}
