import Testing
import IWMCore

/// A deck tile built by inserting the windows in order (first is the master, last is focused).
private func deckOf(_ ids: [WindowID]) -> Tile {
    var tile = Tile(layout: .deck)
    for id in ids { tile.insert(id) }
    return tile
}

private let orientations: [Orientation] = [.landscape, .portrait]

@Suite struct TileLayoutKindTests {
    @Test func aNewTileIsMasterStack() {
        #expect(Tile().layout == .masterStack)
    }

    @Test func theInitTakesTheLayout() {
        #expect(Tile(layout: .deck).layout == .deck)
    }

    @Test func cycleLayoutGoesToMasterDeckThenDeckThenBack() {
        var tile = Tile()
        var visited: [LayoutKind] = []
        for _ in 0..<3 {
            tile.cycleLayout()
            visited.append(tile.layout)
        }
        #expect(visited == [.masterDeck, .deck, .masterStack])
    }
}

@Suite struct TileRecencyTests {
    @Test(arguments: [LayoutChoice.masterStack, .deck])
    func insertPutsTheWindowAtTheFront(choice: LayoutChoice) {
        var tile = choice.tile()
        for id: WindowID in [1, 2, 3] { tile.insert(id) }
        #expect(tile.recency == [3, 2, 1])
    }

    @Test(arguments: [LayoutChoice.masterStack, .deck])
    func appendPutsTheWindowAtTheBack(choice: LayoutChoice) {
        var tile = choice.tile()
        tile.insert(1)
        tile.insert(2)
        tile.append(3)
        #expect(tile.recency == [2, 1, 3])
    }

    @Test func appendToAnEmptyTileIsTheOnlyWindow() {
        var tile = Tile()
        tile.append(7)
        #expect(tile.recency == [7])
    }

    @Test func aFailedInsertLeavesTheRecencyAlone() {
        var tile = tileOf([1, 2, 3])
        tile.insert(2)
        #expect(tile.recency == [3, 2, 1])
    }

    @Test(arguments: [LayoutChoice.masterStack, .deck])
    func focusingAWindowBringsItToTheFront(choice: LayoutChoice) {
        var tile = choice.tile()
        for id: WindowID in [1, 2, 3] { tile.insert(id) }
        tile.focus(1)
        #expect(tile.recency == [1, 3, 2])
    }

    @Test func focusingAnAbsentWindowLeavesTheRecencyAlone() {
        var tile = tileOf([1, 2, 3])
        tile.focus(9)
        #expect(tile.recency == [3, 2, 1])
    }

    @Test func directionalFocusInMasterStackBringsTheTargetToTheFront() {
        var tile = tileOf([1, 2, 3])
        tile.focus(.up, .landscape)
        #expect(tile.recency == [2, 3, 1])
    }

    @Test(arguments: [LayoutChoice.masterStack, .deck])
    func removeDropsTheWindow(choice: LayoutChoice) {
        var tile = choice.tile()
        for id: WindowID in [1, 2, 3] { tile.insert(id) }
        tile.remove(2)
        #expect(tile.recency == [3, 1])
    }

    @Test(arguments: [LayoutChoice.masterStack, .deck])
    func replaceSwapsTheWindowInPlace(choice: LayoutChoice) {
        var tile = choice.tile()
        for id: WindowID in [1, 2, 3] { tile.insert(id) }
        tile.replace(2, with: 9)
        #expect(tile.recency == [3, 9, 1])
    }

    @Test func switchingLayoutKeepsTheRecency() {
        var tile = tileOf([1, 2, 3])
        tile.focus(1)
        tile.setLayout(.deck)
        #expect(tile.recency == [1, 3, 2])
    }
}

@Suite struct TileDeckFocusTests {
    @Test(arguments: orientations)
    func focusDownFocusesTheBackWindowAndBringsItToTheFront(orientation: Orientation) {
        var tile = deckOf([1, 2, 3])
        tile.focus(.down, orientation)
        #expect(tile.focused == 1)
        #expect(tile.recency == [1, 3, 2])
    }

    @Test(arguments: orientations)
    func repeatingFocusDownCyclesThroughEveryWindowAndComesBack(orientation: Orientation) {
        var tile = deckOf([1, 2, 3, 4])
        var visited: [WindowID?] = []
        for _ in 0..<4 {
            tile.focus(.down, orientation)
            visited.append(tile.focused)
        }
        #expect(visited == [1, 2, 3, 4])
    }

    @Test(arguments: orientations)
    func focusUpFocusesTheWindowJustBehindTheFront(orientation: Orientation) {
        var tile = deckOf([1, 2, 3])
        tile.focus(.up, orientation)
        #expect(tile.focused == 2)
        #expect(tile.recency == [2, 3, 1])
    }

    @Test(arguments: orientations)
    func focusUpThenDownWithoutAReleaseWalksBackOverTheFrozenOrder(orientation: Orientation) {
        var tile = deckOf([1, 2, 3])
        tile.focus(.up, orientation)
        tile.focus(.down, orientation)
        #expect(tile.focused == 3)
    }

    @Test(arguments: orientations, [Direction.left, .right])
    func focusLeftAndRightDoNothing(orientation: Orientation, direction: Direction) {
        var tile = deckOf([1, 2, 3])
        let before = tile
        tile.focus(direction, orientation)
        #expect(tile == before)
    }

    @Test(arguments: orientations, Direction.allCases)
    func aSingleWindowHasNothingToFocus(orientation: Orientation, direction: Direction) {
        var tile = deckOf([1])
        let before = tile
        tile.focus(direction, orientation)
        #expect(tile == before)
    }

    @Test(arguments: orientations, Direction.allCases)
    func anEmptyDeckHasNothingToFocus(orientation: Orientation, direction: Direction) {
        var tile = Tile(layout: .deck)
        tile.focus(direction, orientation)
        #expect(tile == Tile(layout: .deck))
    }

    @Test func focusChangesDoNotReorderMasterAndStack() {
        var tile = deckOf([1, 2, 3, 4])
        tile.focus(.down, .landscape)
        tile.focus(.up, .landscape)
        tile.focus(3)
        #expect(tile.windows == [1, 2, 3, 4])
        #expect(tile.master == 1)
        #expect(tile.stack == [2, 3, 4])
    }

    @Test func togglingBackRestoresMasterStackBehaviourWithTheOriginalOrder() {
        var tile = deckOf([1, 2, 3])
        tile.focus(2)
        tile.setLayout(.masterStack)
        tile.move(.down, .landscape)
        #expect(tile.windows == [1, 3, 2])
    }

    @Test func aWindowInsertedInTheDeckJoinsTheStackBottomAndTheFront() {
        var tile = deckOf([1, 2])
        tile.focus(1)
        tile.insert(3)
        #expect(tile.windows == [1, 2, 3])
        #expect(tile.recency == [3, 1, 2])
        #expect(tile.focused == 3)
    }
}

@Suite struct TileDeckNoOpTests {
    @Test(arguments: orientations, Direction.allCases)
    func moveChangesNothing(orientation: Orientation, direction: Direction) {
        var tile = deckOf([1, 2, 3])
        tile.focus(2)
        let before = tile
        tile.move(direction, orientation)
        #expect(tile == before)
    }

    @Test(arguments: orientations, Direction.allCases)
    func resizeChangesNothing(orientation: Orientation, direction: Direction) {
        var tile = deckOf([1, 2, 3])
        let before = tile
        tile.resize(direction, orientation, ratioStep: 0.05, weightStep: 0.05)
        #expect(tile == before)
    }
}

@Suite struct TileDeckRemoveTests {
    @Test func removingTheFrontWindowFocusesTheOneBehindIt() {
        var tile = deckOf([1, 2, 3])
        tile.remove(3)
        #expect(tile.focused == 2)
    }

    @Test func removingAFocusedMasterFocusesTheNextInRecencyNotThePromotedWindow() {
        var tile = deckOf([1, 2, 3])
        tile.focus(1)  // recency [1, 3, 2]
        tile.remove(1)
        #expect(tile.focused == 3)
        #expect(tile.master == 2)
    }

    @Test func removingAnUnfocusedWindowKeepsTheFocus() {
        var tile = deckOf([1, 2, 3])
        tile.remove(1)
        #expect(tile.focused == 3)
    }

    @Test func removingTheLastWindowLeavesNothingFocused() {
        var tile = deckOf([1])
        tile.remove(1)
        #expect(tile.focused == nil)
        #expect(tile.recency.isEmpty)
    }

    @Test func masterStackKeepsItsOwnRuleForTheFocusedMaster() {
        var tile = tileOf([1, 2, 3])
        tile.focus(1)  // recency [1, 3, 2]
        tile.remove(1)
        #expect(tile.focused == 2)
    }
}

/// A Swift Testing argument that names a layout without naming its type.
enum LayoutChoice: CaseIterable, Sendable {
    case masterStack, deck

    func tile() -> Tile {
        switch self {
        case .masterStack: return Tile()
        case .deck: return Tile(layout: .deck)
        }
    }
}
