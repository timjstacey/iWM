import Testing
import IWMCore

@Suite struct TileSwapTests {
    @Test func aStackWindowSwappedWithTheMasterBecomesMaster() {
        var tile = tileOf([1, 2, 3])
        let swapped = tile.swap(2, with: 1)
        #expect(swapped)
        #expect(tile.windows == [2, 1, 3])
    }

    @Test func theMasterSwappedWithAStackWindowTakesItsSlot() {
        var tile = tileOf([1, 2, 3])
        let swapped = tile.swap(1, with: 3)
        #expect(swapped)
        #expect(tile.windows == [3, 2, 1])
    }

    @Test func twoStackWindowsExchangeSlots() {
        var tile = tileOf([1, 2, 3, 4])
        let swapped = tile.swap(2, with: 4)
        #expect(swapped)
        #expect(tile.windows == [1, 4, 3, 2])
    }

    @Test func focusEndsOnTheDraggedWindow() {
        var tile = tileOf([1, 2, 3], focus: 3)
        tile.swap(2, with: 1)
        #expect(tile.focused == 2)
    }

    @Test func ratioAndWeightsStayWithTheSlots() {
        var tile = tileOf([1, 2, 3])
        tile.setRatio(0.7)
        tile.setWeights([0.25, 0.75])
        tile.swap(2, with: 3)
        #expect(tile.ratio == 0.7)
        #expect(near(tile.weights, [0.25, 0.75]))
    }

    @Test func theDeckIsLeftUntouched() {
        var tile = tileOf([1, 2, 3])
        tile.setLayout(.deck)
        let before = tile
        let swapped = tile.swap(2, with: 1)
        #expect(!swapped)
        #expect(tile == before)
    }

    @Test(arguments: [(WindowID(9), WindowID(1)), (1, 9), (2, 2)])
    func anUnknownOrSameWindowChangesNothing(window: WindowID, other: WindowID) {
        var tile = tileOf([1, 2, 3])
        let before = tile
        let swapped = tile.swap(window, with: other)
        #expect(!swapped)
        #expect(tile == before)
    }
}
