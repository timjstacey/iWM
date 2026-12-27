import Testing
import IWMCore

private let orientations: [Orientation] = [.landscape, .portrait]

@Suite struct TileMasterDeckMoveTests {
    @Test(arguments: orientations)
    func moveLeftSwapsADeckWindowWithTheMaster(orientation: Orientation) {
        var tile = masterDeckOf([1, 2, 3, 4], focusing: [3])
        tile.move(.left, orientation)
        #expect(tile.windows == [3, 2, 1, 4])
        #expect(tile.focused == 3)
    }

    @Test func moveLeftPutsTheOldMasterDirectlyBehindTheFocusedWindow() {
        var tile = masterDeckOf([1, 2, 3, 4], focusing: [3])  // recency [3, 4, 2, 1]
        tile.move(.left, .landscape)
        #expect(tile.recency == [3, 1, 4, 2])
        #expect(tile.deckFront == 1)
    }

    @Test(arguments: orientations)
    func moveRightSwapsTheMasterWithTheDeckFront(orientation: Orientation) {
        var tile = masterDeckOf([1, 2, 3, 4], focusing: [3, 1])  // recency [1, 3, 4, 2]
        tile.move(.right, orientation)
        #expect(tile.windows == [3, 2, 1, 4])
        #expect(tile.focused == 1)
        #expect(tile.recency == [1, 3, 4, 2])
    }

    @Test func moveLeftThenRightPutsBothWindowsBack() {
        var tile = masterDeckOf([1, 2, 3, 4], focusing: [3])
        tile.move(.left, .landscape)
        #expect(tile.master == 3)
        tile.move(.right, .landscape)
        #expect(tile.windows == [1, 2, 3, 4])
        #expect(tile.focused == 3)
    }

    @Test(arguments: [
        (Orientation.landscape, Direction.left, 1), (.portrait, .left, 1),
        (.landscape, .right, 3), (.portrait, .right, 3),
        (.landscape, .up, 1), (.landscape, .down, 1), (.landscape, .up, 3), (.landscape, .down, 3),
        (.portrait, .up, 1), (.portrait, .down, 1), (.portrait, .up, 3), (.portrait, .down, 3),
    ] as [(Orientation, Direction, WindowID)])
    func aMoveWithNothingThereChangesNothing(orientation: Orientation, direction: Direction, focused: WindowID) {
        var tile = masterDeckOf([1, 2, 3, 4], focusing: [focused])
        let before = tile
        tile.move(direction, orientation)
        #expect(tile == before)
    }

    @Test(arguments: [1, 3] as [WindowID])
    func moveNextRotatesTheRing(focused: WindowID) {
        var tile = masterDeckOf([1, 2, 3, 4], focusing: [focused])
        tile.moveNext()
        #expect(tile.windows == [4, 1, 2, 3])
        #expect(tile.focused == focused)
    }

    @Test func movePreviousRotatesTheRingTheOtherWay() {
        var tile = masterDeckOf([1, 2, 3, 4])
        tile.movePrevious()
        #expect(tile.windows == [2, 3, 4, 1])
    }

    @Test func rotatingKeepsTheDepthOrder() {
        var tile = masterDeckOf([1, 2, 3, 4], focusing: [3])
        tile.moveNext()
        #expect(tile.windows == [4, 1, 2, 3])
        #expect(tile.recency == [3, 4, 2, 1])
    }
}

@Suite struct TileMasterDeckSwapTests {
    @Test func swappingADeckWindowWithTheMasterPutsTheOldMasterDirectlyBehindIt() {
        var tile = masterDeckOf([1, 2, 3, 4])  // recency [4, 3, 2, 1]
        let swapped = tile.swap(2, with: 1)
        #expect(swapped)
        #expect(tile.windows == [2, 1, 3, 4])
        #expect(tile.focused == 2)
        #expect(tile.recency == [2, 1, 4, 3])
    }

    @Test func swappingTheMasterWithADeckWindowFocusesTheDraggedMaster() {
        var tile = masterDeckOf([1, 2, 3, 4])
        let swapped = tile.swap(1, with: 4)
        #expect(swapped)
        #expect(tile.windows == [4, 2, 3, 1])
        #expect(tile.focused == 1)
        #expect(tile.deckFront == 1)
    }

    @Test func twoDeckWindowsDoNotSwap() {
        var tile = masterDeckOf([1, 2, 3, 4])
        let before = tile
        let swapped = tile.swap(2, with: 4)
        #expect(!swapped)
        #expect(tile == before)
    }
}

@Suite struct TileMasterDeckResizeTests {
    private func resized(_ direction: Direction, _ orientation: Orientation, focused: WindowID) -> Tile {
        var tile = masterDeckOf([1, 2, 3, 4], focusing: [focused])
        tile.resize(direction, orientation, ratioStep: 0.05, weightStep: 0.05)
        return tile
    }

    @Test(arguments: [
        (Orientation.landscape, Direction.right, 0.55), (.landscape, .left, 0.45),
        (.portrait, .down, 0.55), (.portrait, .up, 0.45),
    ] as [(Orientation, Direction, Double)], [1, 3] as [WindowID])
    func theResizeKeysOnTheSplitAxisMoveTheSplit(key: (Orientation, Direction, Double), focused: WindowID) {
        #expect(near(resized(key.1, key.0, focused: focused).ratio, key.2))
    }

    @Test(arguments: [
        (Orientation.landscape, Direction.up), (.landscape, .down), (.portrait, .left), (.portrait, .right),
    ] as [(Orientation, Direction)], [1, 3] as [WindowID])
    func theResizeKeysOffTheSplitAxisChangeNothing(key: (Orientation, Direction), focused: WindowID) {
        #expect(resized(key.1, key.0, focused: focused) == masterDeckOf([1, 2, 3, 4], focusing: [focused]))
    }
}

@Suite struct TileMasterDeckJoinAndLeaveTests {
    @Test func aNewWindowIsTheFocusedDeckFront() {
        var tile = masterDeckOf([1, 2, 3], focusing: [1])
        tile.insert(4)
        #expect(tile.stack == [2, 3, 4])
        #expect(tile.focused == 4)
        #expect(tile.deckFront == 4)
    }

    @Test func anAppendedWindowGoesToTheBackOfTheDeck() {
        var tile = masterDeckOf([1, 2, 3])
        tile.append(4)
        #expect(tile.deckFront == 3)
        #expect(tile.recency == [3, 2, 1, 4])
    }

    @Test func theFocusedDeckWindowLeavingFocusesTheNewDeckFront() {
        var tile = masterDeckOf([1, 2, 3, 4], focusing: [4, 2, 3])  // recency [3, 2, 4, 1]
        tile.remove(3)
        #expect(tile.focused == 2)
    }

    @Test func theNewDeckFrontIsFocusedEvenIfTheMasterWasMoreRecent() {
        var tile = masterDeckOf([1, 2, 3, 4], focusing: [4, 1, 2])  // recency [2, 1, 4, 3]
        tile.remove(2)
        #expect(tile.focused == 4)
    }

    @Test func theLastDeckWindowLeavingFocusesTheMaster() {
        var tile = masterDeckOf([1, 2])
        tile.remove(2)
        #expect(tile.focused == 1)
    }

    @Test func theFocusedMasterLeavingPromotesAndFocusesTheDeckFront() {
        var tile = masterDeckOf([1, 2, 3, 4], focusing: [3, 1])  // recency [1, 3, 4, 2]
        tile.remove(1)
        #expect(tile.master == 3)
        #expect(tile.stack == [2, 4])
        #expect(tile.focused == 3)
    }

    @Test func anUnfocusedMasterLeavingPromotesTheDeckFrontAndKeepsTheFocus() {
        var tile = masterDeckOf([1, 2, 3, 4], focusing: [3])
        tile.remove(1)
        #expect(tile.master == 3)
        #expect(tile.stack == [2, 4])
        #expect(tile.focused == 3)
        #expect(tile.deckFront == 4)
    }

    @Test func masterStackStillPromotesTheTopOfTheStack() {
        var tile = tileOf([1, 2, 3, 4])
        tile.focus(3)
        tile.focus(1)
        tile.remove(1)
        #expect(tile.master == 2)
        #expect(tile.stack == [3, 4])
    }
}
