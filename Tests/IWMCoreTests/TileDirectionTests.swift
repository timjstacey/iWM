import Testing
import IWMCore

/// Windows 1 (master) and 2, 3, 4 (stack, top to bottom); `start` focused after 3 was the last
/// stack window focused, so a focus right from the master lands on 3.
private func prepared(_ start: WindowID) -> Tile {
    var tile = tileOf([1, 2, 3, 4], focus: 3)
    tile.focus(start)
    return tile
}

private let focusLandscape: [(WindowID, Direction, WindowID)] = [
    (1, .right, 3), (1, .left, 1), (1, .down, 1), (1, .up, 1),
    (2, .left, 1), (2, .right, 2), (2, .down, 3), (2, .up, 2),
    (3, .left, 1), (3, .right, 3), (3, .down, 4), (3, .up, 2),
    (4, .left, 1), (4, .right, 4), (4, .down, 4), (4, .up, 3),
]

private let focusPortrait: [(WindowID, Direction, WindowID)] = [
    (1, .down, 2), (1, .up, 1), (1, .left, 1), (1, .right, 1),
    (2, .down, 3), (2, .up, 1), (2, .left, 2), (2, .right, 2),
    (3, .down, 4), (3, .up, 2), (3, .left, 3), (3, .right, 3),
    (4, .down, 4), (4, .up, 3), (4, .left, 4), (4, .right, 4),
]

@Suite struct TileFocusDirectionTests {
    @Test(arguments: focusLandscape)
    func landscapeFocus(start: WindowID, direction: Direction, expected: WindowID) {
        var tile = prepared(start)
        tile.focus(direction, .landscape)
        #expect(tile.focused == expected)
    }

    @Test(arguments: focusPortrait)
    func portraitFocus(start: WindowID, direction: Direction, expected: WindowID) {
        var tile = prepared(start)
        tile.focus(direction, .portrait)
        #expect(tile.focused == expected)
    }

    @Test func focusLandingOnAStackWindowMakesItTheLastStackWindow() {
        var tile = prepared(2)
        tile.focus(.down, .landscape)
        tile.focus(.left, .landscape)
        tile.focus(.right, .landscape)
        #expect(tile.focused == 3)
    }

    @Test(arguments: [Orientation.landscape, .portrait])
    func focusDoesNotChangeTheWindowsOrFullScreen(orientation: Orientation) {
        var tile = prepared(2)
        tile.toggleFullScreen()
        let before = tile
        tile.focus(.down, orientation)
        #expect(tile.windows == before.windows)
        #expect(tile.fullScreen == 2)
    }

    @Test(arguments: Direction.allCases)
    func focusOnAnEmptyTileDoesNothing(direction: Direction) {
        var tile = Tile()
        tile.focus(direction, .landscape)
        #expect(tile == Tile())
    }

    @Test(arguments: Direction.allCases)
    func focusOnALoneMasterDoesNothing(direction: Direction) {
        var tile = tileOf([1])
        tile.focus(direction, .portrait)
        #expect(tile.focused == 1)
    }
}

private typealias MoveCase = (WindowID, Direction, [WindowID])

private let moveLandscape: [MoveCase] = [
    (3, .left, [3, 2, 1, 4]), (2, .left, [2, 1, 3, 4]),
    (1, .right, [3, 2, 1, 4]),
    (2, .down, [1, 3, 2, 4]), (3, .up, [1, 3, 2, 4]), (4, .up, [1, 2, 4, 3]),
    (2, .up, [1, 2, 3, 4]), (4, .down, [1, 2, 3, 4]),
    (1, .down, [1, 2, 3, 4]), (1, .up, [1, 2, 3, 4]), (1, .left, [1, 2, 3, 4]),
    (2, .right, [1, 2, 3, 4]), (4, .right, [1, 2, 3, 4]),
]

private let movePortrait: [MoveCase] = [
    (2, .up, [2, 1, 3, 4]), (1, .down, [2, 1, 3, 4]),
    (3, .up, [1, 3, 2, 4]), (2, .down, [1, 3, 2, 4]), (3, .down, [1, 2, 4, 3]),
    (4, .down, [1, 2, 3, 4]), (1, .up, [1, 2, 3, 4]),
    (1, .left, [1, 2, 3, 4]), (1, .right, [1, 2, 3, 4]),
    (3, .left, [1, 2, 3, 4]), (3, .right, [1, 2, 3, 4]),
]

@Suite struct TileMoveDirectionTests {
    @Test(arguments: moveLandscape)
    func landscapeMove(start: WindowID, direction: Direction, expected: [WindowID]) {
        var tile = prepared(start)
        tile.move(direction, .landscape)
        #expect(tile.windows == expected)
    }

    @Test(arguments: movePortrait)
    func portraitMove(start: WindowID, direction: Direction, expected: [WindowID]) {
        var tile = prepared(start)
        tile.move(direction, .portrait)
        #expect(tile.windows == expected)
    }

    @Test(arguments: moveLandscape)
    func theMovedWindowKeepsFocusInLandscape(start: WindowID, direction: Direction, expected: [WindowID]) {
        var tile = prepared(start)
        tile.move(direction, .landscape)
        #expect(tile.focused == start)
    }

    @Test(arguments: movePortrait)
    func theMovedWindowKeepsFocusInPortrait(start: WindowID, direction: Direction, expected: [WindowID]) {
        var tile = prepared(start)
        tile.move(direction, .portrait)
        #expect(tile.focused == start)
    }

    @Test func aSwapWithTheMasterMovesWindowsNotSlotSizes() {
        var tile = tileOf([1, 2, 3], focus: 2)
        tile.resize(.down, .landscape, ratioStep: 0.1, weightStep: 0.2)
        tile.resize(.right, .landscape, ratioStep: 0.1, weightStep: 0.2)
        let before = tile
        tile.move(.left, .landscape)
        #expect(tile.windows == [2, 1, 3])
        #expect(tile.weights == before.weights)
        #expect(tile.ratio == before.ratio)
    }

    @Test func weightsStayWithSlotsWhenStackWindowsMove() {
        var tile = tileOf([1, 2, 3], focus: 2)
        tile.resize(.down, .landscape, ratioStep: 0.1, weightStep: 0.2)
        let before = tile
        tile.move(.down, .landscape)
        #expect(tile.stack == [3, 2])
        #expect(tile.weights == before.weights)
    }

    @Test func movingKeepsFullScreen() {
        var tile = tileOf([1, 2, 3], focus: 2)
        tile.toggleFullScreen()
        tile.move(.left, .landscape)
        #expect(tile.fullScreen == 2)
    }

    @Test func movingARightSwapPutsTheFormerMasterInLastStacksSlotAndFocusesIt() {
        var tile = prepared(1)
        tile.move(.right, .landscape)
        #expect(tile.master == 3)
        #expect(tile.stack == [2, 1, 4])
        #expect(tile.lastStack == 1)
    }

    @Test(arguments: Direction.allCases)
    func moveOnAnEmptyTileDoesNothing(direction: Direction) {
        var tile = Tile()
        tile.move(direction, .portrait)
        #expect(tile == Tile())
    }
}
