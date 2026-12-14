import Testing
import CoreGraphics
import IWMCore

// Landscape F = (0, 32, 1440, 868), gap 16: rows start at y 48, k stack rows share H = 868 - (k + 1)*16.
//   k = 2: H = 820, rows 410 each; k = 3: H = 804, rows 268 each.
// Portrait F = (1440, 0, 1080, 1920): U = 1920 - (k + 2)*16; k = 2: U = 1856, master 928 at ratio 0.5.

private func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
    CGRect(x: x, y: y, width: w, height: h)
}

private func landscape(_ tile: Tile, _ heights: [WindowID: CGFloat] = [:]) -> Layout {
    Solver.solve(tile, in: landscapeViewport, orientation: .landscape, minimumHeights: heights)
}

private func portrait(_ tile: Tile, _ heights: [WindowID: CGFloat] = [:]) -> Layout {
    Solver.solve(tile, in: portraitViewport, orientation: .portrait, minimumHeights: heights)
}

private func heights(_ layout: Layout, _ windows: [WindowID]) -> [CGFloat] {
    windows.map { layout.frames[$0]?.height ?? -1 }
}

private func matches(_ actual: [CGFloat], _ expected: [CGFloat]) -> Bool {
    actual.count == expected.count && zip(actual, expected).allSatisfy { near($0, $1) }
}

/// Stack [2, 3] with weights [0.6, 0.4].
private func unequalTile() -> Tile {
    var tile = tileOf([1, 2, 3], focus: 2)
    tile.resize(.down, .landscape, ratioStep: 0.05, weightStep: 0.1)
    return tile
}

@Suite struct SolverMinimumHeightLandscapeTests {
    @Test func noMinimumsGiveTodaysFrames() {
        let expected: [WindowID: CGRect] = [
            1: rect(16, 48, 696, 836), 2: rect(728, 48, 696, 410), 3: rect(728, 474, 696, 410),
        ]
        #expect(landscape(tileOf([1, 2, 3])).frames == expected)
    }

    @Test func oneTallRowGetsItsMinimumAndTheOtherTakesTheRest() {
        let layout = landscape(tileOf([1, 2, 3]), [2: 600])
        #expect(near(layout.frames[2], rect(728, 48, 696, 600)))
        #expect(near(layout.frames[3], rect(728, 664, 696, 220)))
    }

    @Test func theMasterFrameIsUnchangedByStackMinimums() {
        #expect(near(landscape(tileOf([1, 2, 3]), [2: 600]).frames[1], rect(16, 48, 696, 836)))
    }

    @Test func aMinimumUnderTheWeightedHeightChangesNothing() {
        #expect(matches(heights(landscape(tileOf([1, 2, 3]), [2: 300, 3: 400]), [2, 3]), [410, 410]))
    }

    @Test func theRestIsSharedByWeightWhenWeightsAreUnequal() {
        // Weights 0.6 / 0.4: 492 and 328; row 3 wants 400, row 2 takes the other 420.
        #expect(matches(heights(landscape(unequalTile(), [3: 400]), [2, 3]), [420, 400]))
    }

    @Test func unequalWeightsWithoutMinimumsKeepTheirShares() {
        #expect(matches(heights(landscape(unequalTile()), [2, 3]), [492, 328]))
    }

    @Test func theRestIsSharedByWeightAmongSeveralUnfixedRows() {
        // k = 3, weights 1/3 each, H = 804; row 2 fixed at 400 leaves 404 for rows 3 and 4 by weight.
        #expect(matches(heights(landscape(tileOf([1, 2, 3, 4]), [2: 400]), [2, 3, 4]), [400, 202, 202]))
    }

    @Test func fixingOneRowCanPushAnotherUnderItsMinimumSoItIsFixedToo() {
        // Row 2 fixed at 400 leaves 202 each; row 3 wants 210 so it is fixed, row 4 gets 194.
        #expect(matches(heights(landscape(tileOf([1, 2, 3, 4]), [2: 400, 3: 210]), [2, 3, 4]), [400, 210, 194]))
    }

    @Test func rowsNeverOverlapAndTheLastEndsAtTheBottomGap() {
        let layout = landscape(tileOf([1, 2, 3, 4]), [2: 400, 3: 210])
        let rows = [2, 3, 4].compactMap { layout.frames[$0] }
        #expect(near(rows[0].minY, 48))
        #expect(near(rows[1].minY - rows[0].maxY, 16))
        #expect(near(rows[2].minY - rows[1].maxY, 16))
        #expect(near(rows[2].maxY, 900 - 16))
    }

    @Test func minimumsSummingOverTheHeightAreIgnored() {
        #expect(matches(heights(landscape(tileOf([1, 2, 3]), [2: 500, 3: 400]), [2, 3]), [410, 410]))
    }

    @Test func theMastersMinimumHeightHasNoEffect() {
        #expect(near(landscape(tileOf([1, 2, 3]), [1: 2000]).frames[1], rect(16, 48, 696, 836)))
    }

    @Test func aMinimumForAWindowNotInTheTileIsIgnored() {
        #expect(matches(heights(landscape(tileOf([1, 2, 3]), [99: 700]), [2, 3]), [410, 410]))
    }

    @Test func aSingleWindowIsUnchangedByItsMinimum() {
        #expect(near(landscape(tileOf([1]), [1: 300]).frames[1], rect(16, 48, 1408, 836)))
    }

    @Test func aFullScreenWindowStillFillsTheFrame() {
        var tile = tileOf([1, 2, 3], focus: 3)
        tile.toggleFullScreen()
        let layout = landscape(tile, [2: 600])
        #expect(layout.fullScreen == 3)
        #expect(near(layout.frames[3], rect(16, 48, 1408, 836)))
    }
}

@Suite struct SolverMinimumHeightPortraitTests {
    @Test func noMinimumsGiveTodaysFrames() {
        let expected: [WindowID: CGRect] = [
            1: rect(1456, 16, 1048, 928), 2: rect(1456, 960, 1048, 464), 3: rect(1456, 1440, 1048, 464),
        ]
        #expect(portrait(tileOf([1, 2, 3])).frames == expected)
    }

    @Test func aTallStackRowGetsItsMinimumAndTheOtherTakesTheRest() {
        let layout = portrait(tileOf([1, 2, 3]), [2: 600])
        #expect(matches(heights(layout, [1, 2, 3]), [928, 600, 328]))
    }

    @Test func theMasterGivesWayToTheStackMinimums() {
        // Stack minimums 700 + 600 = 1300 leave the master U - 1300 = 556.
        let layout = portrait(tileOf([1, 2, 3]), [2: 700, 3: 600])
        #expect(near(layout.frames[1], rect(1456, 16, 1048, 556)))
        #expect(near(layout.frames[2], rect(1456, 588, 1048, 700)))
        #expect(near(layout.frames[3], rect(1456, 1304, 1048, 600)))
    }

    @Test func theMasterKeepsItsOwnMinimum() {
        // Master wants 1000 (ratio gives 928); the rows share the other 856, row 2 fixed at 500.
        let layout = portrait(tileOf([1, 2, 3]), [1: 1000, 2: 500])
        #expect(near(layout.frames[1], rect(1456, 16, 1048, 1000)))
        #expect(near(layout.frames[2], rect(1456, 1032, 1048, 500)))
        #expect(near(layout.frames[3], rect(1456, 1548, 1048, 356)))
    }

    @Test func aMasterMinimumUnderTheRatioHeightChangesNothing() {
        #expect(matches(heights(portrait(tileOf([1, 2, 3]), [1: 500]), [1, 2, 3]), [928, 464, 464]))
    }

    @Test func combinedMinimumsOverTheUsableHeightGiveThePlainLayout() {
        #expect(matches(heights(portrait(tileOf([1, 2, 3]), [1: 1000, 2: 600, 3: 400]), [1, 2, 3]), [928, 464, 464]))
    }

    @Test func stackMinimumsSummingOverTheStackHeightWithRoomForTheMasterAreIgnoredByTheRows() {
        // Master min 0; rows 1000 + 900 = 1900 > U = 1856: plain layout.
        #expect(matches(heights(portrait(tileOf([1, 2, 3]), [2: 1000, 3: 900]), [1, 2, 3]), [928, 464, 464]))
    }

    @Test func aSingleWindowIsUnchangedByItsMinimum() {
        #expect(near(portrait(tileOf([1]), [1: 300]).frames[1], rect(1456, 16, 1048, 1888)))
    }
}
