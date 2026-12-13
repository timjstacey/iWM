import Testing
import CoreGraphics
import IWMCore

// Landscape frame F = (0, 32, 1440, 868), gap 16: right edge 1440, bottom edge 900.
//   one window: (16, 48, 1408, 836)
//   two or more: W = 1440 - 3*16 = 1392, master width ratio*W (ratio 0.5: 696), stack x = 16 + 696 + 16 = 728,
//   stack width 1440 - 16 - 728 = 696, stack height H = 868 - (k + 1)*16.
// Portrait frame F = (1440, 0, 1080, 1920), gap 16: rows are 1048 wide at x 1456.
//   one window: (1456, 16, 1048, 1888)
//   k stack rows: H = 1920 - (k + 2)*16, master row ratio*H, stack rows (1 - ratio)*H by weight.

private func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
    CGRect(x: x, y: y, width: w, height: h)
}

private func landscape(_ tile: Tile, minimumWidths: [WindowID: CGFloat] = [:]) -> Layout {
    Solver.solve(tile, in: landscapeViewport, orientation: .landscape, minimumWidths: minimumWidths)
}

private func portrait(_ tile: Tile) -> Layout {
    Solver.solve(tile, in: portraitViewport, orientation: .portrait)
}

/// The layout has exactly these windows with these frames.
private func matches(_ layout: Layout, _ expected: [WindowID: CGRect]) -> Bool {
    guard layout.frames.keys.sorted() == expected.keys.sorted() else { return false }
    return expected.allSatisfy { near(layout.frames[$0.key], $0.value) }
}

/// A tile with the ratio set through a resize (landscape, from the master).
private func withRatio(_ tile: Tile, step: Double) -> Tile {
    var tile = tile
    tile.focus(tile.master ?? 0)
    tile.resize(.right, .landscape, ratioStep: step, weightStep: 0.1)
    return tile
}

@Suite struct SolverLandscapeTests {
    @Test func anEmptyTileHasNoFrames() {
        let layout = landscape(Tile())
        #expect(layout.frames.isEmpty)
        #expect(layout.fullScreen == nil)
    }

    @Test func oneWindowFillsTheFrameInsideTheGap() {
        #expect(matches(landscape(tileOf([1])), [1: rect(16, 48, 1408, 836)]))
    }

    @Test func aMasterAndOneStackWindowShareTheWidthEqually() {
        let expected: [WindowID: CGRect] = [1: rect(16, 48, 696, 836), 2: rect(728, 48, 696, 836)]
        #expect(matches(landscape(tileOf([1, 2])), expected))
    }

    @Test func stackWindowsShareTheHeightByWeight() {
        let expected: [WindowID: CGRect] = [
            1: rect(16, 48, 696, 836), 2: rect(728, 48, 696, 410), 3: rect(728, 474, 696, 410),
        ]
        #expect(matches(landscape(tileOf([1, 2, 3])), expected))
    }

    @Test func unequalWeightsGiveUnequalHeights() {
        var tile = tileOf([1, 2, 3], focus: 2)
        tile.resize(.down, .landscape, ratioStep: 0.1, weightStep: 0.2)
        // Stack height 868 - 3*16 = 820: 0.7 * 820 = 574 and 0.3 * 820 = 246.
        let expected: [WindowID: CGRect] = [
            1: rect(16, 48, 696, 836), 2: rect(728, 48, 696, 574), 3: rect(728, 638, 696, 246),
        ]
        #expect(matches(landscape(tile), expected))
    }

    @Test func theRatioSetsTheMasterWidth() {
        // Ratio 0.75: master 1044 wide, stack x = 16 + 1044 + 16 = 1076, width 1440 - 16 - 1076 = 348.
        let tile = withRatio(tileOf([1, 2]), step: 0.25)
        let expected: [WindowID: CGRect] = [1: rect(16, 48, 1044, 836), 2: rect(1076, 48, 348, 836)]
        #expect(matches(landscape(tile), expected))
    }

    @Test func fourStackWindowsEachGetAQuarterOfTheStackHeight() {
        // Stack height 868 - 5*16 = 788; each 197; tops 48, 261, 474, 687.
        let expected: [WindowID: CGRect] = [
            1: rect(16, 48, 696, 836), 2: rect(728, 48, 696, 197), 3: rect(728, 261, 696, 197),
            4: rect(728, 474, 696, 197), 5: rect(728, 687, 696, 197),
        ]
        #expect(matches(landscape(tileOf([1, 2, 3, 4, 5])), expected))
    }

    @Test func aSmallerGapAppliesAtTheEdgesAndBetweenWindows() {
        // Gap 8 on (0, 0, 1000, 600): W = 976, master 488, stack x = 8 + 488 + 8 = 504.
        let viewport = Viewport(frame: rect(0, 0, 1000, 600), gap: 8)
        let layout = Solver.solve(tileOf([1, 2]), in: viewport, orientation: .landscape)
        #expect(matches(layout, [1: rect(8, 8, 488, 584), 2: rect(504, 8, 488, 584)]))
    }

    @Test func fullScreenIsNilWithoutAFullScreenWindow() {
        #expect(landscape(tileOf([1, 2])).fullScreen == nil)
    }

    @Test func theFullScreenWindowFillsTheFrameAndTheOthersKeepTheirSlots() {
        var tile = tileOf([1, 2, 3], focus: 2)
        tile.toggleFullScreen()
        let layout = landscape(tile)
        let expected: [WindowID: CGRect] = [
            1: rect(16, 48, 696, 836), 2: rect(16, 48, 1408, 836), 3: rect(728, 474, 696, 410),
        ]
        #expect(matches(layout, expected))
        #expect(layout.fullScreen == 2)
    }

    @Test func aFullScreenMasterFillsTheFrame() {
        var tile = tileOf([1, 2], focus: 1)
        tile.toggleFullScreen()
        let layout = landscape(tile)
        #expect(matches(layout, [1: rect(16, 48, 1408, 836), 2: rect(728, 48, 696, 836)]))
        #expect(layout.fullScreen == 1)
    }
}

@Suite struct SolverMinimumWidthTests {
    private let defaults: [WindowID: CGRect] = [1: rect(16, 48, 696, 836), 2: rect(728, 48, 696, 836)]

    @Test func aMasterMinimumWiderThanItsShareWidensTheMaster() {
        // Master 900, stack x = 16 + 900 + 16 = 932, width 1440 - 16 - 932 = 492.
        let layout = landscape(tileOf([1, 2]), minimumWidths: [1: 900])
        #expect(matches(layout, [1: rect(16, 48, 900, 836), 2: rect(932, 48, 492, 836)]))
    }

    @Test func aStackMinimumWiderThanItsShareNarrowsTheMaster() {
        // Stack 800 wide: master 1392 - 800 = 592, stack x = 16 + 592 + 16 = 624.
        let layout = landscape(tileOf([1, 2]), minimumWidths: [2: 800])
        #expect(matches(layout, [1: rect(16, 48, 592, 836), 2: rect(624, 48, 800, 836)]))
    }

    @Test func theLargestStackMinimumCounts() {
        let layout = landscape(tileOf([1, 2, 3]), minimumWidths: [2: 700, 3: 800])
        #expect(near(layout.frames[1]?.width, 592))
        #expect(near(layout.frames[2]?.width, 800))
        #expect(near(layout.frames[3]?.width, 800))
    }

    @Test func theMastersMinimumWinsWhenBothCannotFit() {
        let layout = landscape(tileOf([1, 2]), minimumWidths: [1: 900, 2: 800])
        #expect(matches(layout, [1: rect(16, 48, 900, 836), 2: rect(932, 48, 492, 836)]))
    }

    @Test func aStackMinimumWiderThanTheFrameLeavesTheMasterATenthOfTheWidth() {
        // Master clamps to 0.1 * 1392 = 139.2; stack x = 16 + 139.2 + 16 = 171.2, width 1440 - 16 - 171.2.
        let layout = landscape(tileOf([1, 2]), minimumWidths: [2: 1400])
        #expect(matches(layout, [1: rect(16, 48, 139.2, 836), 2: rect(171.2, 48, 1252.8, 836)]))
    }

    @Test func aMasterMinimumWiderThanTheFrameLeavesTheStackATenthOfTheWidth() {
        // Master clamps to 0.9 * 1392 = 1252.8; stack x = 16 + 1252.8 + 16 = 1284.8, width 139.2.
        let layout = landscape(tileOf([1, 2]), minimumWidths: [1: 1400])
        #expect(matches(layout, [1: rect(16, 48, 1252.8, 836), 2: rect(1284.8, 48, 139.2, 836)]))
    }

    @Test func impossibleMinimumsOnBothSidesKeepEveryFramePositiveAndTheMasterWins() {
        let layout = landscape(tileOf([1, 2]), minimumWidths: [1: 1400, 2: 1400])
        #expect(matches(layout, [1: rect(16, 48, 1252.8, 836), 2: rect(1284.8, 48, 139.2, 836)]))
        #expect(layout.frames.values.allSatisfy { $0.width > 0 })
    }

    @Test func minimumsThatAlreadyFitChangeNothing() {
        let layout = landscape(tileOf([1, 2]), minimumWidths: [1: 500, 2: 600])
        #expect(matches(layout, defaults))
    }

    @Test func minimumsOfWindowsNotInTheTileAreIgnored() {
        let layout = landscape(tileOf([1, 2]), minimumWidths: [9: 1300])
        #expect(matches(layout, defaults))
    }

    @Test func theStoredRatioIsNotChangedByTheClamp() {
        let tile = tileOf([1, 2])
        _ = landscape(tile, minimumWidths: [1: 900])
        #expect(tile.ratio == 0.5)
    }

    @Test func aLoneWindowIgnoresItsMinimum() {
        let layout = landscape(tileOf([1]), minimumWidths: [1: 2000])
        #expect(matches(layout, [1: rect(16, 48, 1408, 836)]))
    }

    @Test func portraitIgnoresMinimumWidths() {
        let layout = Solver.solve(
            tileOf([1, 2]), in: portraitViewport, orientation: .portrait, minimumWidths: [1: 900, 2: 2000])
        #expect(matches(layout, [1: rect(1456, 16, 1048, 936), 2: rect(1456, 968, 1048, 936)]))
    }
}

@Suite struct SolverPortraitTests {
    @Test func anEmptyTileHasNoFrames() {
        #expect(portrait(Tile()).frames.isEmpty)
    }

    @Test func oneWindowFillsTheFrameInsideTheGap() {
        #expect(matches(portrait(tileOf([1])), [1: rect(1456, 16, 1048, 1888)]))
    }

    @Test func aMasterRowAboveOneStackRow() {
        // H = 1920 - 3*16 = 1872; each row 936; stack y = 16 + 936 + 16 = 968.
        let expected: [WindowID: CGRect] = [1: rect(1456, 16, 1048, 936), 2: rect(1456, 968, 1048, 936)]
        #expect(matches(portrait(tileOf([1, 2])), expected))
    }

    @Test func stackRowsShareTheRemainingHeightByWeight() {
        // H = 1920 - 4*16 = 1856; master 928; stack rows 464 each at y 960 and 960 + 464 + 16 = 1440.
        let expected: [WindowID: CGRect] = [
            1: rect(1456, 16, 1048, 928), 2: rect(1456, 960, 1048, 464), 3: rect(1456, 1440, 1048, 464),
        ]
        #expect(matches(portrait(tileOf([1, 2, 3])), expected))
    }

    @Test func theRatioSetsTheMasterRowHeight() {
        // Ratio 0.75 of H = 1872: master 1404; stack y = 16 + 1404 + 16 = 1436, height 468.
        var tile = tileOf([1, 2])
        tile.resize(.down, .portrait, ratioStep: 0.25, weightStep: 0.1)
        let expected: [WindowID: CGRect] = [1: rect(1456, 16, 1048, 1404), 2: rect(1456, 1436, 1048, 468)]
        #expect(matches(portrait(tile), expected))
    }

    @Test func unequalWeightsGiveUnequalRows() {
        // Stack share 928: 0.7 * 928 = 649.6 and 0.3 * 928 = 278.4; second row y = 960 + 649.6 + 16.
        var tile = tileOf([1, 2, 3], focus: 2)
        tile.resize(.down, .portrait, ratioStep: 0.1, weightStep: 0.2)
        let expected: [WindowID: CGRect] = [
            1: rect(1456, 16, 1048, 928), 2: rect(1456, 960, 1048, 649.6), 3: rect(1456, 1625.6, 1048, 278.4),
        ]
        #expect(matches(portrait(tile), expected))
    }

    @Test func theFullScreenWindowFillsTheFrameAndTheOthersKeepTheirSlots() {
        var tile = tileOf([1, 2, 3], focus: 3)
        tile.toggleFullScreen()
        let layout = portrait(tile)
        let expected: [WindowID: CGRect] = [
            1: rect(1456, 16, 1048, 928), 2: rect(1456, 960, 1048, 464), 3: rect(1456, 16, 1048, 1888),
        ]
        #expect(matches(layout, expected))
        #expect(layout.fullScreen == 3)
    }
}
