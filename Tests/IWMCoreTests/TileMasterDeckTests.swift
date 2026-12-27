import Testing
import IWMCore

private let orientations: [Orientation] = [.landscape, .portrait]

@Suite struct TileMasterDeckOrderTests {
    @Test func setLayoutSetsTheLayout() {
        var tile = tileOf([1, 2, 3])
        tile.setLayout(.masterDeck)
        #expect(tile.layout == .masterDeck)
    }

    @Test func setLayoutClearsTheDeckWalk() {
        var tile = Tile(layout: .deck)
        for id: WindowID in [1, 2, 3] { tile.insert(id) }
        tile.focusNext()
        #expect(tile.cycle != nil)
        tile.setLayout(.masterDeck)
        #expect(tile.cycle == nil)
    }

    @Test func masterStackOrderRatioAndWeightsSurviveAFullCycle() {
        var tile = tileOf([1, 2, 3, 4])
        tile.setRatio(0.7)
        tile.setWeights([0.2, 0.3, 0.5])
        var visited: [LayoutKind] = []
        for _ in 0..<3 {
            tile.cycleLayout()
            visited.append(tile.layout)
        }
        #expect(visited == [.masterDeck, .deck, .masterStack])
        #expect(tile.windows == [1, 2, 3, 4])
        #expect(tile.ratio == 0.7)
        #expect(near(tile.weights, [0.2, 0.3, 0.5]))
    }

    @Test(arguments: [LayoutKind.masterStack, .masterDeck, .deck])
    func deckFrontIsTheMostRecentWindowOfTheStack(layout: LayoutKind) {
        var tile = Tile(layout: layout)
        for id: WindowID in [1, 2, 3, 4] { tile.insert(id) }
        tile.focus(2)
        tile.focus(1)
        #expect(tile.deckFront == 2)
    }

    @Test(arguments: [[], [1]] as [[WindowID]])
    func deckFrontIsNilWithoutAStack(ids: [WindowID]) {
        #expect(masterDeckOf(ids).deckFront == nil)
    }
}

@Suite struct TileMasterDeckFocusTests {
    @Test(arguments: orientations, [4, 2] as [WindowID])
    func focusLeftGoesFromTheDeckToTheMaster(orientation: Orientation, from: WindowID) {
        var tile = masterDeckOf([1, 2, 3, 4], focusing: [from])
        tile.focus(.left, orientation)
        #expect(tile.focused == 1)
    }

    @Test(arguments: orientations)
    func focusRightGoesFromTheMasterToTheDeckFront(orientation: Orientation) {
        var tile = masterDeckOf([1, 2, 3, 4], focusing: [2, 3, 1])
        tile.focus(.right, orientation)
        #expect(tile.focused == 3)
    }

    @Test(arguments: [
        (Orientation.landscape, Direction.left, 1), (.portrait, .left, 1),
        (.landscape, .right, 3), (.portrait, .right, 3),
        (.landscape, .down, 1), (.landscape, .up, 1), (.portrait, .up, 1),
    ] as [(Orientation, Direction, WindowID)])
    func aKeyWithNothingThereChangesNothing(orientation: Orientation, direction: Direction, focused: WindowID) {
        var tile = masterDeckOf([1, 2, 3], focusing: [focused])
        let before = tile
        tile.focus(direction, orientation)
        #expect(tile == before)
    }

    @Test func portraitFocusDownOnTheMasterGoesToTheDeckFront() {
        var tile = masterDeckOf([1, 2, 3, 4], focusing: [2, 3, 1])
        tile.focus(.down, .portrait)
        #expect(tile.focused == 3)
    }
}
