import Testing
import IWMCore

private let step = 0.1

/// Windows 1 (master), 2 and 3 (stack) with `focus` focused; weights start 0.5 / 0.5, ratio 0.5.
private func resized(
    _ ids: [WindowID] = [1, 2, 3], focus: WindowID, _ direction: Direction, _ orientation: Orientation,
    ratioStep: Double = step, weightStep: Double = step
) -> Tile {
    var tile = tileOf(ids, focus: focus)
    tile.resize(direction, orientation, ratioStep: ratioStep, weightStep: weightStep)
    return tile
}

private typealias ResizeCase = (WindowID, Direction, Double, [Double])

private let landscapeCases: [ResizeCase] = [
    (1, .right, 0.6, [0.5, 0.5]), (1, .left, 0.4, [0.5, 0.5]),
    (2, .right, 0.6, [0.5, 0.5]), (3, .left, 0.4, [0.5, 0.5]),
    (1, .down, 0.5, [0.5, 0.5]), (1, .up, 0.5, [0.5, 0.5]),
    (2, .down, 0.5, [0.6, 0.4]), (2, .up, 0.5, [0.4, 0.6]),
    (3, .down, 0.5, [0.6, 0.4]), (3, .up, 0.5, [0.4, 0.6]),
]

private let portraitCases: [ResizeCase] = [
    (1, .down, 0.6, [0.5, 0.5]), (1, .up, 0.4, [0.5, 0.5]),
    (2, .down, 0.5, [0.6, 0.4]), (2, .up, 0.5, [0.4, 0.6]),
    (3, .down, 0.5, [0.6, 0.4]), (3, .up, 0.5, [0.4, 0.6]),
    (1, .left, 0.5, [0.5, 0.5]), (1, .right, 0.5, [0.5, 0.5]),
    (2, .left, 0.5, [0.5, 0.5]), (3, .right, 0.5, [0.5, 0.5]),
]

@Suite struct TileResizeTests {
    @Test(arguments: landscapeCases)
    func landscapeResize(focus: WindowID, direction: Direction, ratio: Double, weights: [Double]) {
        let tile = resized(focus: focus, direction, .landscape)
        #expect(near(tile.ratio, ratio))
        #expect(near(tile.weights, weights))
    }

    @Test(arguments: portraitCases)
    func portraitResize(focus: WindowID, direction: Direction, ratio: Double, weights: [Double]) {
        let tile = resized(focus: focus, direction, .portrait)
        #expect(near(tile.ratio, ratio))
        #expect(near(tile.weights, weights))
    }

    @Test(arguments: [(WindowID(2), Direction.down), (2, .up), (1, .down)])
    func landscapeUpAndDownDoNothingWithALoneStackWindow(focus: WindowID, direction: Direction) {
        let tile = resized([1, 2], focus: focus, direction, .landscape)
        #expect(near(tile.ratio, 0.5))
        #expect(near(tile.weights, [1.0]))
    }

    @Test(arguments: [(WindowID(2), Direction.down, 0.6), (2, .up, 0.4), (1, .down, 0.6)])
    func portraitLoneStackWindowMovesTheMastersLowerEdge(focus: WindowID, direction: Direction, ratio: Double) {
        let tile = resized([1, 2], focus: focus, direction, .portrait)
        #expect(near(tile.ratio, ratio))
        #expect(near(tile.weights, [1.0]))
    }

    @Test func aMiddleStackWindowMovesItsLowerEdge() {
        let tile = resized([1, 2, 3, 4], focus: 3, .down, .landscape)
        #expect(near(tile.weights, [1.0 / 3, 1.0 / 3 + step, 1.0 / 3 - step]))
    }

    @Test func theBottomStackWindowMovesItsTopEdge() {
        let tile = resized([1, 2, 3, 4], focus: 4, .up, .landscape)
        #expect(near(tile.weights, [1.0 / 3, 1.0 / 3 - step, 1.0 / 3 + step]))
    }

    @Test func aMiddlePortraitRowMovesItsLowerEdgeToo() {
        let tile = resized([1, 2, 3, 4], focus: 2, .up, .portrait)
        #expect(near(tile.weights, [1.0 / 3 - step, 1.0 / 3 + step, 1.0 / 3]))
    }

    @Test(arguments: [Orientation.landscape, .portrait])
    func weightsStillSumToOneAfterAResize(orientation: Orientation) {
        let tile = resized([1, 2, 3, 4], focus: 3, .down, orientation)
        #expect(near(tile.weights.reduce(0, +), 1.0))
    }

    @Test func resizeKeepsTheFocusAndTheWindowOrder() {
        let tile = resized(focus: 2, .down, .landscape)
        #expect(tile.focused == 2)
        #expect(tile.windows == [1, 2, 3])
    }
}

@Suite struct TileResizeClampTests {
    @Test func theRatioStopsAtNinetyPercent() {
        let tile = resized(focus: 1, .right, .landscape, ratioStep: 0.5)
        #expect(near(tile.ratio, 0.9))
    }

    @Test func theRatioStopsAtTenPercent() {
        let tile = resized(focus: 1, .left, .landscape, ratioStep: 0.5)
        #expect(near(tile.ratio, 0.1))
    }

    @Test func thePortraitRatioStopsAtNinetyPercent() {
        let tile = resized(focus: 1, .down, .portrait, ratioStep: 0.5)
        #expect(near(tile.ratio, 0.9))
    }

    @Test func thePortraitRatioStopsAtTenPercent() {
        let tile = resized(focus: 1, .up, .portrait, ratioStep: 0.5)
        #expect(near(tile.ratio, 0.1))
    }

    @Test func repeatedStepsStopAtTheClamp() {
        var tile = tileOf([1, 2])
        for _ in 0..<5 { tile.resize(.right, .landscape, ratioStep: 0.3, weightStep: 0.1) }
        #expect(near(tile.ratio, 0.9))
    }

    @Test(arguments: [(WindowID(2), Direction.down), (2, .up), (3, .down), (3, .up)])
    func aWeightChangeLeavingAWindowBelowOneStepDoesNothing(focus: WindowID, direction: Direction) {
        let tile = resized(focus: focus, direction, .landscape, weightStep: 0.3)
        #expect(near(tile.weights, [0.5, 0.5]))
    }

    @Test(arguments: [(WindowID(2), Direction.down), (2, .up), (3, .down), (3, .up)])
    func theSameGuardHoldsInPortrait(focus: WindowID, direction: Direction) {
        let tile = resized(focus: focus, direction, .portrait, weightStep: 0.3)
        #expect(near(tile.weights, [0.5, 0.5]))
    }

    @Test func aGuardedResizeLeavesTheWholeTileUnchanged() {
        let before = tileOf([1, 2, 3], focus: 2)
        let tile = resized(focus: 2, .down, .landscape, weightStep: 0.3)
        #expect(tile == before)
    }

    @Test(arguments: [Direction.left, .right, .down, .up])
    func resizeOnAnEmptyTileDoesNothing(direction: Direction) {
        var tile = Tile()
        tile.resize(direction, .landscape, ratioStep: 0.1, weightStep: 0.1)
        #expect(tile == Tile())
    }
}
