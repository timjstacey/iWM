import Testing
import IWMCore

@Suite struct TileSetRatioTests {
    @Test(arguments: [(0.3, 0.3), (0.62, 0.62), (0.1, 0.1), (0.9, 0.9), (0.05, 0.1), (0.0, 0.1), (0.95, 0.9), (3.0, 0.9), (-1.0, 0.1)])
    func setRatioClampsToTenToNinetyPercent(given: Double, expected: Double) {
        var tile = tileOf([1, 2, 3])
        tile.setRatio(given)
        #expect(near(tile.ratio, expected))
    }

    @Test func setRatioKeepsFocusFullScreenAndWeights() {
        var tile = tileOf([1, 2, 3], focus: 2)
        tile.toggleFullScreen()
        tile.setRatio(0.7)
        #expect(tile.focused == 2)
        #expect(tile.fullScreen == 2)
        #expect(near(tile.weights, [0.5, 0.5]))
    }

    @Test func setRatioOnALoneWindowStillStoresTheRatio() {
        var tile = tileOf([1])
        tile.setRatio(0.7)
        #expect(near(tile.ratio, 0.7))
    }
}

@Suite struct TileSetWeightsTests {
    @Test func setWeightsStoresTheWeightsOfAMatchingCount() {
        var tile = tileOf([1, 2, 3])
        tile.setWeights([0.3, 0.7])
        #expect(near(tile.weights, [0.3, 0.7]))
    }

    @Test(arguments: [([2.0, 2.0], [0.5, 0.5]), ([1.0, 3.0], [0.25, 0.75]), ([300.0, 100.0], [0.75, 0.25])])
    func setWeightsNormalisesToSumOne(given: [Double], expected: [Double]) {
        var tile = tileOf([1, 2, 3])
        tile.setWeights(given)
        #expect(near(tile.weights, expected))
    }

    @Test(arguments: [[1.0], [0.2, 0.3, 0.5], [], [0.0, 1.0], [1.0, 0.0], [-1.0, 2.0], [2.0, -1.0]])
    func setWeightsIsIgnoredForTheWrongCountOrANonPositiveWeight(given: [Double]) {
        var tile = tileOf([1, 2, 3])
        let before = tile
        tile.setWeights(given)
        #expect(tile == before)
    }

    @Test func setWeightsKeepsFocusFullScreenAndRatio() {
        var tile = tileOf([1, 2, 3], focus: 2)
        tile.toggleFullScreen()
        tile.setRatio(0.7)
        tile.setWeights([1, 3])
        #expect(tile.focused == 2)
        #expect(tile.fullScreen == 2)
        #expect(near(tile.ratio, 0.7))
    }

    @Test func setWeightsAppliesToAThreeRowStack() {
        var tile = tileOf([1, 2, 3, 4])
        tile.setWeights([1, 2, 1])
        #expect(near(tile.weights, [0.25, 0.5, 0.25]))
    }
}
