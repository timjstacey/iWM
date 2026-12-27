import Testing
import IWMCore

/// Rotates the tile one place: next when `forward`, previous otherwise.
private func rotate(_ tile: inout Tile, forward: Bool) {
    guard forward else {
        tile.movePrevious()
        return
    }
    tile.moveNext()
}

struct LastStackCase: Sendable {
    let focus: WindowID
    let forward: Bool
    let order: [WindowID]
    let lastStack: WindowID
}

/// Windows [1 | 2 3 4].
let lastStackCases = [
    LastStackCase(focus: 1, forward: true, order: [4, 1, 2, 3], lastStack: 1),  // master into the stack
    LastStackCase(focus: 2, forward: true, order: [4, 1, 2, 3], lastStack: 2),  // stays in the stack
    LastStackCase(focus: 4, forward: true, order: [4, 1, 2, 3], lastStack: 3),  // lands in the master
    LastStackCase(focus: 1, forward: false, order: [2, 3, 4, 1], lastStack: 1),  // wraps to the stack bottom
    LastStackCase(focus: 3, forward: false, order: [2, 3, 4, 1], lastStack: 3),  // stays in the stack
    LastStackCase(focus: 2, forward: false, order: [2, 3, 4, 1], lastStack: 3),  // lands in the master
]

@Suite struct TileRotateOrderTests {
    @Test(arguments: [1, 2, 3, 4] as [WindowID])
    func nextSendsEveryWindowOnePlaceDownTheRing(focus: WindowID) {
        var tile = tileOf([1, 2, 3, 4], focus: focus)
        tile.moveNext()
        #expect(tile.windows == [4, 1, 2, 3])
    }

    @Test(arguments: [1, 2, 3, 4] as [WindowID])
    func previousSendsEveryWindowOnePlaceUpTheRing(focus: WindowID) {
        var tile = tileOf([1, 2, 3, 4], focus: focus)
        tile.movePrevious()
        #expect(tile.windows == [2, 3, 4, 1])
    }

    @Test(arguments: [true, false])
    func twoWindowsSwap(forward: Bool) {
        var tile = tileOf([1, 2])
        rotate(&tile, forward: forward)
        #expect(tile.windows == [2, 1])
    }

    @Test(arguments: [2, 3, 4, 5])
    func nPressesReturnToTheStartInEitherDirection(count: Int) {
        let ids = (1...count).map { WindowID(UInt32($0)) }
        var forward = tileOf(ids)
        var backward = tileOf(ids)
        for _ in 0..<count {
            forward.moveNext()
            backward.movePrevious()
        }
        #expect(forward.windows == ids)
        #expect(backward.windows == ids)
    }

    @Test func nextThenPreviousIsTheIdentityOnOrder() {
        var tile = tileOf([1, 2, 3, 4])
        tile.moveNext()
        tile.movePrevious()
        #expect(tile.windows == [1, 2, 3, 4])
    }

    @Test func previousThenNextIsTheIdentityOnOrder() {
        var tile = tileOf([1, 2, 3, 4])
        tile.movePrevious()
        tile.moveNext()
        #expect(tile.windows == [1, 2, 3, 4])
    }
}

@Suite struct TileRotateUnchangedTests {
    @Test(arguments: [true, false], [0, 1])
    func fewerThanTwoWindowsChangeNothing(forward: Bool, count: Int) {
        var tile = Tile()
        for id in 0..<count { tile.insert(WindowID(UInt32(id + 1))) }
        let before = tile
        rotate(&tile, forward: forward)
        #expect(tile == before)
    }

    @Test(arguments: [true, false])
    func theDeckIsWhollyUnchanged(forward: Bool) {
        var tile = tileOf([1, 2, 3])
        tile.setLayout(.deck)
        let before = tile
        rotate(&tile, forward: forward)
        #expect(tile == before)
    }

    @Test(arguments: [true, false])
    func aDeckWalkInProgressIsUnchanged(forward: Bool) {
        var tile = tileOf([1, 2, 3])
        tile.setLayout(.deck)
        tile.focusPrevious()
        let before = tile
        rotate(&tile, forward: forward)
        #expect(tile.cycle != nil)
        #expect(tile == before)
    }

    @Test(arguments: [true, false])
    func focusRecencyWeightsRatioAndFullScreenStay(forward: Bool) {
        var tile = tileOf([1, 2, 3, 4], focus: 3)
        tile.setRatio(0.7)
        tile.setWeights([0.2, 0.3, 0.5])
        tile.toggleFullScreen()
        let before = tile
        rotate(&tile, forward: forward)
        #expect(tile.focused == before.focused)
        #expect(tile.recency == before.recency)
        #expect(tile.fullScreen == before.fullScreen)
        #expect(tile.ratio == before.ratio)
        #expect(tile.weights == before.weights)
    }
}

@Suite struct TileRotateLastStackTests {
    @Test(arguments: lastStackCases)
    func lastStackFollowsTheFocusedWindowOrThePlaceItLeft(_ test: LastStackCase) {
        var tile = tileOf([1, 2, 3, 4], focus: test.focus)
        rotate(&tile, forward: test.forward)
        #expect(tile.windows == test.order)
        #expect(tile.lastStack == test.lastStack)
    }

    @Test(arguments: [true, false])
    func twoWindowsLeaveTheSameLastStackAsASwap(forward: Bool) {
        var tile = tileOf([1, 2], focus: 1)
        var swapped = tile
        _ = swapped.swap(1, with: 2)
        rotate(&tile, forward: forward)
        #expect(tile == swapped)
    }
}
