import Testing
import CoreGraphics
import IWMCore

private func equalWeights(_ count: Int) -> [Double] {
    [Double](repeating: 1 / Double(count), count: count)
}

/// Inserts or appends, as the case asks.
@discardableResult
private func add(_ tile: inout Tile, _ window: WindowID, viaInsert: Bool) -> Bool {
    guard !viaInsert else { return tile.insert(window) }
    return tile.append(window)
}

@Suite struct OrientationTests {
    @Test(arguments: [
        (1440.0, 900.0, Orientation.landscape),
        (1920.0, 1055.0, .landscape),
        (1080.0, 1920.0, .portrait),
        (900.0, 901.0, .portrait),
        (1000.0, 1000.0, .landscape),
    ])
    func aViewportIsPortraitOnlyWhenTallerThanWide(width: Double, height: Double, expected: Orientation) {
        let viewport = Viewport(frame: CGRect(x: 0, y: 0, width: width, height: height), gap: 16)
        #expect(viewport.orientation == expected)
    }

    @Test func directionsAreInKeyOrderWithTheirNames() {
        #expect(Direction.allCases == [.left, .down, .up, .right])
        #expect(Direction.allCases.map(\.rawValue) == ["left", "down", "up", "right"])
    }
}

@Suite struct TileInsertTests {
    @Test func aNewTileIsEmpty() {
        let tile = Tile()
        #expect(tile.master == nil)
        #expect(tile.stack == [])
        #expect(tile.windows == [])
        #expect(tile.focused == nil)
        #expect(tile.lastStack == nil)
        #expect(tile.fullScreen == nil)
        #expect(tile.weights == [])
        #expect(tile.ratio == 0.5)
    }

    @Test(arguments: [true, false])
    func theFirstWindowBecomesTheFocusedMaster(viaInsert: Bool) {
        var tile = Tile()
        let result = add(&tile, 1, viaInsert: viaInsert)
        #expect(result)
        #expect(tile.master == 1)
        #expect(tile.stack == [])
        #expect(tile.focused == 1)
        #expect(tile.lastStack == nil)
    }

    @Test func insertPutsTheWindowAtTheBottomOfTheStackAndFocusesIt() {
        var tile = tileOf([1, 2])
        let result = tile.insert(3)
        #expect(result)
        #expect(tile.master == 1)
        #expect(tile.stack == [2, 3])
        #expect(tile.windows == [1, 2, 3])
        #expect(tile.focused == 3)
        #expect(tile.lastStack == 3)
    }

    @Test func appendPutsTheWindowAtTheBottomOfTheStackAndKeepsFocus() {
        var tile = tileOf([1, 2, 3], focus: 2)
        let result = tile.append(4)
        #expect(result)
        #expect(tile.windows == [1, 2, 3, 4])
        #expect(tile.focused == 2)
        #expect(tile.lastStack == 2)
    }

    @Test func appendToAMasterOnlyTileLeavesMasterFocusedAndNamesTheNewWindowLastStack() {
        var tile = tileOf([1])
        tile.append(2)
        #expect(tile.focused == 1)
        #expect(tile.lastStack == 2)
    }

    @Test(arguments: [true, false])
    func aWindowAlreadyInTheTileIsRefusedAndNothingChanges(viaInsert: Bool) {
        var tile = tileOf([1, 2, 3], focus: 1)
        let before = tile
        let result = add(&tile, 2, viaInsert: viaInsert)
        #expect(!result)
        #expect(tile == before)
    }

    @Test func weightsAreOnePerStackSlotAndSumToOne() {
        let tile = tileOf([1, 2, 3, 4])
        #expect(near(tile.weights, equalWeights(3)))
    }

    @Test(arguments: [true, false])
    func addingAWindowResetsTheWeightsToEqual(viaInsert: Bool) {
        var tile = tileOf([1, 2, 3], focus: 2)
        tile.resize(.down, .landscape, ratioStep: 0.1, weightStep: 0.1)
        #expect(!near(tile.weights, equalWeights(2)))
        add(&tile, 4, viaInsert: viaInsert)
        #expect(near(tile.weights, equalWeights(3)))
    }

    @Test(arguments: [true, false])
    func addingAWindowClearsFullScreen(viaInsert: Bool) {
        var tile = tileOf([1, 2], focus: 2)
        tile.toggleFullScreen()
        add(&tile, 3, viaInsert: viaInsert)
        #expect(tile.fullScreen == nil)
    }

    @Test func addingAWindowKeepsTheRatio() {
        var tile = tileOf([1, 2])
        tile.resize(.right, .landscape, ratioStep: 0.1, weightStep: 0.1)
        tile.insert(3)
        #expect(near(tile.ratio, 0.6))
    }
}

@Suite struct TileRemoveTests {
    @Test func removingAnAbsentWindowIsFalseAndChangesNothing() {
        var tile = tileOf([1, 2])
        let before = tile
        let result = tile.remove(9)
        #expect(!result)
        #expect(tile == before)
    }

    @Test func removingTheOnlyWindowEmptiesTheTile() {
        var tile = tileOf([1])
        let result = tile.remove(1)
        #expect(result)
        #expect(tile.master == nil)
        #expect(tile.windows == [])
        #expect(tile.focused == nil)
        #expect(tile.lastStack == nil)
    }

    @Test func theMasterLeavingPromotesTheTopStackWindow() {
        var tile = tileOf([1, 2, 3, 4], focus: 4)
        tile.remove(1)
        #expect(tile.master == 2)
        #expect(tile.stack == [3, 4])
        #expect(tile.focused == 4)
    }

    @Test func theFocusedMasterLeavingFocusesTheNewMaster() {
        var tile = tileOf([1, 2, 3], focus: 1)
        tile.remove(1)
        #expect(tile.master == 2)
        #expect(tile.focused == 2)
    }

    @Test func aMasterLeavingWithNoStackEmptiesTheTile() {
        var tile = tileOf([1, 2])
        tile.remove(2)
        tile.remove(1)
        #expect(tile.windows == [])
        #expect(tile.focused == nil)
    }

    @Test func removingAnUnfocusedStackWindowKeepsFocus() {
        var tile = tileOf([1, 2, 3, 4], focus: 4)
        tile.remove(3)
        #expect(tile.stack == [2, 4])
        #expect(tile.focused == 4)
    }

    @Test func removingTheFocusedStackWindowFocusesTheWindowTakingItsSlot() {
        var tile = tileOf([1, 2, 3, 4], focus: 3)
        tile.remove(3)
        #expect(tile.stack == [2, 4])
        #expect(tile.focused == 4)
    }

    @Test func removingTheFocusedBottomWindowFocusesTheOneAbove() {
        var tile = tileOf([1, 2, 3, 4], focus: 4)
        tile.remove(4)
        #expect(tile.stack == [2, 3])
        #expect(tile.focused == 3)
    }

    @Test func removingTheFocusedOnlyStackWindowFocusesTheMaster() {
        var tile = tileOf([1, 2], focus: 2)
        tile.remove(2)
        #expect(tile.windows == [1])
        #expect(tile.focused == 1)
    }

    @Test func removingResetsTheWeightsToEqual() {
        var tile = tileOf([1, 2, 3, 4], focus: 2)
        tile.resize(.down, .landscape, ratioStep: 0.1, weightStep: 0.1)
        tile.remove(4)
        #expect(near(tile.weights, equalWeights(2)))
    }

    @Test func removingTheLastStackWindowLeavesNoWeights() {
        var tile = tileOf([1, 2])
        tile.remove(2)
        #expect(tile.weights == [])
    }

    @Test func removingAnyWindowClearsFullScreenEvenOfAnotherWindow() {
        var tile = tileOf([1, 2, 3], focus: 2)
        tile.toggleFullScreen()
        tile.remove(3)
        #expect(tile.fullScreen == nil)
    }

    @Test func removingTheFullScreenWindowClearsFullScreen() {
        var tile = tileOf([1, 2, 3], focus: 2)
        tile.toggleFullScreen()
        tile.remove(2)
        #expect(tile.fullScreen == nil)
    }

    @Test func removingKeepsTheRatio() {
        var tile = tileOf([1, 2, 3])
        tile.resize(.right, .landscape, ratioStep: 0.1, weightStep: 0.1)
        tile.remove(3)
        #expect(near(tile.ratio, 0.6))
    }
}

@Suite struct TileLastStackTests {
    @Test func itIsTheStackWindowFocusedMostRecently() {
        var tile = tileOf([1, 2, 3, 4], focus: 3)
        tile.focus(1)
        #expect(tile.lastStack == 3)
        tile.focus(2)
        #expect(tile.lastStack == 2)
    }

    @Test func whenItLeavesTheTopStackWindowTakesOver() {
        var tile = tileOf([1, 2, 3, 4], focus: 3)
        tile.focus(1)
        tile.remove(3)
        #expect(tile.lastStack == 2)
    }

    @Test func whenItIsPromotedToMasterTheTopStackWindowTakesOver() {
        var tile = tileOf([1, 2, 3], focus: 2)
        tile.remove(1)
        #expect(tile.master == 2)
        #expect(tile.lastStack == 3)
    }

    @Test func removingAnotherWindowLeavesIt() {
        var tile = tileOf([1, 2, 3, 4], focus: 3)
        tile.remove(4)
        #expect(tile.lastStack == 3)
    }
}

@Suite struct TileReplaceTests {
    @Test func theNewWindowTakesTheMastersPlaceAndFocus() {
        var tile = tileOf([1, 2, 3], focus: 1)
        let result = tile.replace(1, with: 9)
        #expect(result)
        #expect(tile.windows == [9, 2, 3])
        #expect(tile.focused == 9)
    }

    @Test func theNewWindowTakesAStackWindowsPlaceAndFocus() {
        var tile = tileOf([1, 2, 3], focus: 2)
        tile.replace(2, with: 9)
        #expect(tile.windows == [1, 9, 3])
        #expect(tile.focused == 9)
        #expect(tile.lastStack == 9)
    }

    @Test func anUnfocusedReplacedWindowLeavesFocusAlone() {
        var tile = tileOf([1, 2, 3], focus: 3)
        tile.replace(2, with: 9)
        #expect(tile.focused == 3)
    }

    @Test func theNewWindowTakesTheFullScreenRole() {
        var tile = tileOf([1, 2], focus: 2)
        tile.toggleFullScreen()
        tile.replace(2, with: 9)
        #expect(tile.fullScreen == 9)
    }

    @Test func replacingAnotherWindowLeavesFullScreenAlone() {
        var tile = tileOf([1, 2, 3], focus: 2)
        tile.toggleFullScreen()
        tile.replace(3, with: 9)
        #expect(tile.fullScreen == 2)
    }

    @Test func replacingTheLastStackWindowKeepsItAsLastStack() {
        var tile = tileOf([1, 2, 3], focus: 3)
        tile.focus(1)
        tile.replace(3, with: 9)
        #expect(tile.lastStack == 9)
    }

    @Test func replaceKeepsRatioAndWeights() {
        var tile = tileOf([1, 2, 3], focus: 2)
        tile.resize(.right, .landscape, ratioStep: 0.1, weightStep: 0.1)
        tile.resize(.down, .landscape, ratioStep: 0.1, weightStep: 0.1)
        let before = tile
        tile.replace(3, with: 9)
        #expect(tile.ratio == before.ratio)
        #expect(tile.weights == before.weights)
    }

    @Test func replacingAnAbsentWindowIsFalseAndChangesNothing() {
        var tile = tileOf([1, 2])
        let before = tile
        let result = tile.replace(7, with: 9)
        #expect(!result)
        #expect(tile == before)
    }

    @Test func replacingWithAWindowAlreadyInTheTileIsFalseAndChangesNothing() {
        var tile = tileOf([1, 2])
        let before = tile
        let result = tile.replace(1, with: 2)
        #expect(!result)
        #expect(tile == before)
    }
}

@Suite struct TileFocusWindowTests {
    @Test func focusSelectsTheWindow() {
        var tile = tileOf([1, 2, 3])
        let result = tile.focus(2)
        #expect(result)
        #expect(tile.focused == 2)
    }

    @Test func focusOfAnAbsentWindowIsFalseAndChangesNothing() {
        var tile = tileOf([1, 2])
        let before = tile
        let result = tile.focus(9)
        #expect(!result)
        #expect(tile == before)
    }

    @Test func focusingAStackWindowMakesItLastStack() {
        var tile = tileOf([1, 2, 3])
        tile.focus(2)
        #expect(tile.lastStack == 2)
    }

    @Test func focusingTheMasterLeavesLastStack() {
        var tile = tileOf([1, 2, 3])
        tile.focus(1)
        #expect(tile.lastStack == 3)
    }

    @Test func focusKeepsFullScreen() {
        var tile = tileOf([1, 2, 3], focus: 2)
        tile.toggleFullScreen()
        tile.focus(3)
        #expect(tile.fullScreen == 2)
    }

    @Test func containsTellsMasterAndStackWindowsFromOthers() {
        let tile = tileOf([1, 2, 3])
        #expect(tile.contains(1))
        #expect(tile.contains(3))
        #expect(!tile.contains(9))
    }
}

@Suite struct TileFullScreenTests {
    @Test func toggleSetsFullScreenToTheFocusedWindow() {
        var tile = tileOf([1, 2], focus: 2)
        tile.toggleFullScreen()
        #expect(tile.fullScreen == 2)
    }

    @Test func toggleAgainClearsIt() {
        var tile = tileOf([1, 2], focus: 2)
        tile.toggleFullScreen()
        tile.toggleFullScreen()
        #expect(tile.fullScreen == nil)
    }

    @Test func toggleOnAnEmptyTileDoesNothing() {
        var tile = Tile()
        tile.toggleFullScreen()
        #expect(tile == Tile())
    }

    @Test func fullScreenSurvivesAMove() {
        var tile = tileOf([1, 2, 3], focus: 2)
        tile.toggleFullScreen()
        tile.move(.down, .landscape)
        #expect(tile.fullScreen == 2)
    }

    @Test func fullScreenSurvivesAResize() {
        var tile = tileOf([1, 2, 3], focus: 2)
        tile.toggleFullScreen()
        tile.resize(.right, .landscape, ratioStep: 0.1, weightStep: 0.1)
        #expect(tile.fullScreen == 2)
    }
}
