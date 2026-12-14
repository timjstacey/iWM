import Testing
import CoreGraphics
import IWMCore

// Landscape geometry: see `dropLandscape` (usable width 952, rows 246 high at tops 16, 278, 540,
// master 16...492, stack x 508...984). Windows: master 1, stack rows 2, 3, 4.

private let tolerance: CGFloat = 0.5

private func landscape(_ ids: [WindowID] = [1, 2, 3, 4]) -> Workspaces {
    dropWorkspaces(dropLandscape, ids)
}

private typealias BoundaryCase = (WindowID, EdgeShift)

private let landscapeBoundaryCases: [BoundaryCase] = [
    (1, EdgeShift(left: 44)),                  // master left
    (1, EdgeShift(top: 24)),                   // master top
    (1, EdgeShift(bottom: -20)),               // master bottom
    (1, EdgeShift(left: 44, top: 24)),         // master top-left corner
    (3, EdgeShift(right: -34)),                // stack right
    (2, EdgeShift(top: 34)),                   // top row top
    (4, EdgeShift(bottom: -36)),               // bottom row bottom
    (2, EdgeShift(right: -34, top: 34)),       // top row, both boundary edges
]

private let portraitBoundaryCases: [BoundaryCase] = [
    (1, EdgeShift(left: 30)),
    (1, EdgeShift(right: -30)),
    (1, EdgeShift(top: 20)),
    (2, EdgeShift(left: 30)),
    (2, EdgeShift(right: -30)),
    (3, EdgeShift(left: 30)),
    (3, EdgeShift(right: -30)),
    (3, EdgeShift(bottom: -30)),
    (1, EdgeShift(left: 30, top: 20)),
]

@Suite struct WorkspacesDropLandscapeRatioTests {
    @Test func theMastersRightEdgeSetsTheRatio() {
        var ws = landscape()
        let result = drop(&ws, 1, EdgeShift(right: 148))  // maxX 492 -> 640
        #expect(result == .resized)
        #expect(near(ws.tile(dropSpace)?.ratio, 624.0 / 952.0))  // (640 - 16) / 952
    }

    @Test func theMastersRightEdgeLandsTheDividerWhereItWasDropped() {
        var ws = landscape()
        _ = drop(&ws, 1, EdgeShift(right: 148))
        #expect(near(slot(ws, 1).maxX, 640, tolerance: tolerance))
        #expect(near(slot(ws, 3).minX, 656, tolerance: tolerance))
    }

    @Test func aStackWindowsLeftEdgeSetsTheRatio() {
        var ws = landscape()
        let result = drop(&ws, 3, EdgeShift(left: 192))  // minX 508 -> 700
        #expect(result == .resized)
        #expect(near(ws.tile(dropSpace)?.ratio, 668.0 / 952.0))  // (700 - 16 - 16) / 952
    }

    @Test func aStackWindowsLeftEdgeLandsTheStackWhereItWasDropped() {
        var ws = landscape()
        _ = drop(&ws, 3, EdgeShift(left: 192))
        #expect(near(slot(ws, 3).minX, 700, tolerance: tolerance))
        #expect(near(slot(ws, 1).maxX, 684, tolerance: tolerance))
    }

    @Test func aRatioDragLeavesTheWeightsAlone() {
        var ws = landscape()
        let before = ws.tile(dropSpace)?.weights ?? []
        _ = drop(&ws, 1, EdgeShift(right: 148))
        #expect(near(ws.tile(dropSpace)?.weights, before))
    }

    @Test func aRatioDragLeavesFocusAlone() {
        var ws = landscape()
        let focused = ws.tile(dropSpace)?.focused
        _ = drop(&ws, 1, EdgeShift(right: 148))
        #expect(ws.tile(dropSpace)?.focused == focused)
    }

    @Test func aKittyLikeReadBackShortOfItsSlotStillResizesFromItsRightEdge() {
        var ws = landscape()
        let slotFrame = slot(ws, 1)
        let old = CGRect(x: slotFrame.minX, y: slotFrame.minY, width: slotFrame.width - 8, height: slotFrame.height)
        let new = CGRect(x: slotFrame.minX, y: slotFrame.minY, width: 624, height: slotFrame.height)
        #expect(ws.drop(1, from: old, to: new) == .resized)
        #expect(near(ws.tile(dropSpace)?.ratio, 624.0 / 952.0))
    }

    @Test func aWindowThatStayedAtItsShortReadBackIsUnchanged() {
        var ws = landscape()
        let slotFrame = slot(ws, 1)
        let short = CGRect(x: slotFrame.minX, y: slotFrame.minY, width: slotFrame.width - 8, height: slotFrame.height)
        let before = ws
        #expect(ws.drop(1, from: short, to: short) == .unchanged)
        #expect(ws == before)
    }

    @Test func theMastersRightEdgeWithABoundaryEdgeSetsOnlyTheRatio() {
        var ws = landscape()
        let result = drop(&ws, 1, EdgeShift(right: 148, bottom: -20))
        #expect(result == .resized)
        #expect(near(ws.tile(dropSpace)?.ratio, 624.0 / 952.0))
        #expect(near(slot(ws, 1), CGRect(x: 16, y: 16, width: 624, height: 770), tolerance: tolerance))
    }
}

@Suite struct WorkspacesDropLandscapeWeightsTests {
    @Test func aRowsBottomEdgeSetsItsAndTheNextRowsHeights() {
        // maxY 262 -> 300: upper 300 - 16 = 284, lower 246 + 246 - 284 = 208.
        var ws = landscape()
        let result = drop(&ws, 2, EdgeShift(bottom: 38))
        #expect(result == .resized)
        #expect(near(slot(ws, 2).height, 284, tolerance: tolerance))
        #expect(near(slot(ws, 3), CGRect(x: 508, y: 316, width: 476, height: 208), tolerance: tolerance))
    }

    @Test func aRowsTopEdgeSetsThePreviousAndItsOwnHeights() {
        // minY 278 -> 300: boundary 284, upper 284 - 16 = 268, lower 492 - 268 = 224.
        var ws = landscape()
        let result = drop(&ws, 3, EdgeShift(top: 22))
        #expect(result == .resized)
        #expect(near(slot(ws, 2).height, 268, tolerance: tolerance))
        #expect(near(slot(ws, 3), CGRect(x: 508, y: 300, width: 476, height: 224), tolerance: tolerance))
    }

    @Test func theRowsOutsideTheDraggedPairKeepTheirHeight() {
        var ws = landscape()
        _ = drop(&ws, 2, EdgeShift(bottom: 38))
        #expect(near(slot(ws, 4), CGRect(x: 508, y: 540, width: 476, height: 246), tolerance: tolerance))
    }

    @Test func aWeightsDragLeavesTheRatioAlone() {
        var ws = landscape()
        let ratio = ws.tile(dropSpace)?.ratio ?? 0
        _ = drop(&ws, 2, EdgeShift(bottom: 38))
        #expect(near(ws.tile(dropSpace)?.ratio, ratio))
    }

    @Test func theBottomRowsTopEdgeSetsTheLastPair() {
        // minY 540 -> 500: boundary 484; upper 484 - 278 = 206, lower 492 - 206 = 286.
        var ws = landscape()
        let result = drop(&ws, 4, EdgeShift(top: -40))
        #expect(result == .resized)
        #expect(near(slot(ws, 3).height, 206, tolerance: tolerance))
        #expect(near(slot(ws, 4), CGRect(x: 508, y: 500, width: 476, height: 286), tolerance: tolerance))
    }

    @Test func aTwoRowStackSplitsByTheDraggedEdge() {
        // Rows are (802 - 3*16) / 2 = 377 each; maxY 393 -> 450: upper 434, lower 754 - 434 = 320.
        var ws = landscape([1, 2, 3])
        let result = drop(&ws, 2, EdgeShift(bottom: 57))
        #expect(result == .resized)
        #expect(near(slot(ws, 2).height, 434, tolerance: tolerance))
        #expect(near(slot(ws, 3).height, 320, tolerance: tolerance))
    }

    @Test func aCornerDragOfAStackRowSetsTheRatioAndTheWeights() {
        // Left edge 508 -> 700 (ratio 668 / 952) and bottom edge 262 -> 300 (rows 284, 208, 246).
        var ws = landscape()
        let result = drop(&ws, 2, EdgeShift(left: 192, bottom: 38))
        #expect(result == .resized)
        #expect(near(ws.tile(dropSpace)?.ratio, 668.0 / 952.0))
        #expect(near(slot(ws, 2).height, 284, tolerance: tolerance))
        #expect(near(slot(ws, 3).height, 208, tolerance: tolerance))
        #expect(near(slot(ws, 4).height, 246, tolerance: tolerance))
    }
}

@Suite struct WorkspacesDropLandscapeBoundaryTests {
    @Test(arguments: landscapeBoundaryCases)
    func aDragOfOnlyTileBoundaryEdgesSnapsBackAndChangesNothing(window: WindowID, shift: EdgeShift) {
        var ws = landscape()
        let before = ws
        #expect(drop(&ws, window, shift) == .snapBack)
        #expect(ws == before)
    }

    @Test func everyEdgeOfALoneWindowIsABoundaryEdge() {
        var ws = landscape([1])
        let before = ws
        #expect(drop(&ws, 1, EdgeShift(right: -200)) == .snapBack)
        #expect(ws == before)
    }

    @Test func everyEdgeOfAFullScreenWindowIsABoundaryEdge() {
        var ws = landscape()
        ws.toggleFullScreen(on: "A")  // window 4, the last inserted, is focused
        let before = ws
        #expect(drop(&ws, 4, EdgeShift(left: 100)) == .snapBack)
        #expect(ws == before)
        #expect(ws.tile(dropSpace)?.fullScreen == 4)
    }
}

@Suite struct WorkspacesDropLandscapeClampTests {
    @Test func theRatioClampsAtNinetyPercent() {
        var ws = landscape()
        let result = drop(&ws, 1, EdgeShift(right: 498))  // maxX 990: raw ratio 974 / 952
        #expect(result == .resized)
        #expect(near(ws.tile(dropSpace)?.ratio, 0.9))
        #expect(near(slot(ws, 1).width, 0.9 * 952, tolerance: tolerance))
    }

    @Test func theRatioClampsAtTenPercent() {
        var ws = landscape()
        let result = drop(&ws, 1, EdgeShift(right: -462))  // maxX 30: raw ratio 14 / 952
        #expect(result == .resized)
        #expect(near(ws.tile(dropSpace)?.ratio, 0.1))
        #expect(near(slot(ws, 1).width, 95.2, tolerance: tolerance))
    }

    @Test func theMastersMinimumWidthStopsADragNarrowerThanIt() {
        var ws = landscape()
        ws.setMinimumWidth(400, for: 1)
        let result = drop(&ws, 1, EdgeShift(right: -192))  // maxX 300: raw 284 -> clamped to 400
        #expect(result == .resized)
        #expect(near(ws.tile(dropSpace)?.ratio, 400.0 / 952.0))
        #expect(near(slot(ws, 1).width, 400, tolerance: tolerance))
    }

    @Test func aStackMinimumWidthStopsADragThatWouldNarrowTheStackBelowIt() {
        var ws = landscape()
        ws.setMinimumWidth(400, for: 3)
        let result = drop(&ws, 1, EdgeShift(right: 208))  // maxX 700: raw 684 -> clamped to 952 - 400
        #expect(result == .resized)
        #expect(near(ws.tile(dropSpace)?.ratio, 552.0 / 952.0))
        #expect(near(slot(ws, 3).width, 400, tolerance: tolerance))
    }

    @Test func theWidestStackMinimumCountsFromAStackLeftEdgeDrag() {
        var ws = landscape()
        ws.setMinimumWidth(350, for: 2)
        ws.setMinimumWidth(400, for: 4)
        let result = drop(&ws, 3, EdgeShift(left: 300))  // minX 808: raw 776 -> clamped to 552
        #expect(result == .resized)
        #expect(near(ws.tile(dropSpace)?.ratio, 552.0 / 952.0))
    }

    @Test func aDragPastTheMastersMinimumWhereTheLayoutCannotChangeSnapsBackWithTheTileUntouched() {
        var ws = landscape()
        ws.setMinimumWidth(600, for: 1)  // the master already shows 600 wide
        let before = ws
        #expect(drop(&ws, 1, EdgeShift(right: -216)) == .snapBack)  // maxX 616 -> 400
        #expect(ws == before)
    }

    @Test func aDragPastAStackMinimumWhereTheLayoutCannotChangeSnapsBackWithTheTileUntouched() {
        var ws = landscape()
        ws.setMinimumWidth(500, for: 3)  // the master already shows 452 wide
        let before = ws
        #expect(drop(&ws, 1, EdgeShift(right: 232)) == .snapBack)  // maxX 468 -> 700
        #expect(ws == before)
    }

    @Test func theLowerRowsMinimumHeightStopsADragDownOfTheSharedEdge() {
        // maxY 262 -> 400 would leave row 3 108 high; its minimum 200 gives rows 292 and 200.
        var ws = landscape()
        ws.setMinimumHeight(200, for: 3)
        let result = drop(&ws, 2, EdgeShift(bottom: 138))
        #expect(result == .resized)
        #expect(near(slot(ws, 2).height, 292, tolerance: tolerance))
        #expect(near(slot(ws, 3).height, 200, tolerance: tolerance))
        #expect(near(slot(ws, 4).height, 246, tolerance: tolerance))
    }

    @Test func theUpperRowsMinimumHeightStopsADragUpOfTheSharedEdge() {
        // maxY 262 -> 100 would leave row 2 84 high; its minimum 200 gives rows 200 and 292.
        var ws = landscape()
        ws.setMinimumHeight(200, for: 2)
        let result = drop(&ws, 2, EdgeShift(bottom: -162))
        #expect(result == .resized)
        #expect(near(slot(ws, 2).height, 200, tolerance: tolerance))
        #expect(near(slot(ws, 3).height, 292, tolerance: tolerance))
    }

    @Test func aRowNeverGetsLessThanFivePercentOfTheViewportHeightWhenDraggedUp() {
        // 5% of 802 = 40.1. Row 3's top edge 278 -> 30: raw upper -2, so 40.1 and 451.9.
        var ws = landscape()
        let result = drop(&ws, 3, EdgeShift(top: -248))
        #expect(result == .resized)
        #expect(near(slot(ws, 2).height, 40.1, tolerance: tolerance))
        #expect(near(slot(ws, 3).height, 451.9, tolerance: tolerance))
    }

    @Test func aRowNeverGetsLessThanFivePercentOfTheViewportHeightWhenDraggedDown() {
        // Row 2's bottom edge 262 -> 480: raw lower 28, so 40.1 and upper 451.9.
        var ws = landscape()
        let result = drop(&ws, 2, EdgeShift(bottom: 218))
        #expect(result == .resized)
        #expect(near(slot(ws, 2).height, 451.9, tolerance: tolerance))
        #expect(near(slot(ws, 3).height, 40.1, tolerance: tolerance))
    }

    @Test func aDragPastAMinimumHeightWhereTheLayoutCannotChangeSnapsBackWithTheTileUntouched() {
        var ws = landscape()
        ws.setMinimumHeight(246, for: 3)  // row 3 already is exactly its minimum
        let before = ws
        #expect(drop(&ws, 2, EdgeShift(bottom: 138)) == .snapBack)
        #expect(ws == before)
    }
}

@Suite struct WorkspacesDropPortraitTests {
    // Portrait geometry: see `dropPortrait`; windows master 1, rows 2 and 3.
    private func portrait() -> Workspaces { dropWorkspaces(dropPortrait, [1, 2, 3]) }


    @Test func theMastersBottomEdgeSetsTheRatio() {
        var ws = portrait()
        let result = drop(&ws, 1, EdgeShift(bottom: 216))  // maxY 584 -> 800
        #expect(result == .resized)
        #expect(near(ws.tile(dropSpace)?.ratio, 784.0 / 1136.0))  // (800 - 16) / 1136
    }

    @Test func theMastersBottomEdgeLandsTheRowsBelowIt() {
        var ws = portrait()
        _ = drop(&ws, 1, EdgeShift(bottom: 216))
        #expect(near(slot(ws, 1).height, 784, tolerance: tolerance))
        #expect(near(slot(ws, 2), CGRect(x: 16, y: 816, width: 768, height: 176), tolerance: tolerance))
    }

    @Test func theTopRowsTopEdgeSetsTheRatio() {
        var ws = portrait()
        let result = drop(&ws, 2, EdgeShift(top: 100))  // minY 600 -> 700
        #expect(result == .resized)
        #expect(near(ws.tile(dropSpace)?.ratio, 668.0 / 1136.0))  // (700 - 16 - 16) / 1136
        #expect(near(slot(ws, 1).height, 668, tolerance: tolerance))
    }

    @Test func theTopRowsBottomEdgeSetsTheWeightsOfTheFirstTwoRows() {
        // maxY 884 -> 950: upper 950 - 600 = 350, lower 568 - 350 = 218.
        var ws = portrait()
        let result = drop(&ws, 2, EdgeShift(bottom: 66))
        #expect(result == .resized)
        #expect(near(slot(ws, 1).height, 568, tolerance: tolerance))
        #expect(near(slot(ws, 2).height, 350, tolerance: tolerance))
        #expect(near(slot(ws, 3), CGRect(x: 16, y: 966, width: 768, height: 218), tolerance: tolerance))
    }

    @Test func theLastRowsTopEdgeSetsTheWeightsOfTheTwoRows() {
        // minY 900 -> 1000: boundary 984, upper 984 - 600 = 384, lower 568 - 384 = 184.
        var ws = portrait()
        let result = drop(&ws, 3, EdgeShift(top: 100))
        #expect(result == .resized)
        #expect(near(slot(ws, 2).height, 384, tolerance: tolerance))
        #expect(near(slot(ws, 3).height, 184, tolerance: tolerance))
    }

    @Test(arguments: portraitBoundaryCases)
    func leftAndRightEdgesAndOuterEdgesSnapBackWithTheTileUntouched(window: WindowID, shift: EdgeShift) {
        var ws = portrait()
        let before = ws
        #expect(drop(&ws, window, shift) == .snapBack)
        #expect(ws == before)
    }

    @Test func theMastersMinimumHeightStopsADragShorterThanIt() {
        var ws = portrait()
        ws.setMinimumHeight(400, for: 1)
        let result = drop(&ws, 1, EdgeShift(bottom: -284))  // maxY 300: raw 284 -> clamped to 400
        #expect(result == .resized)
        #expect(near(ws.tile(dropSpace)?.ratio, 400.0 / 1136.0))
        #expect(near(slot(ws, 1).height, 400, tolerance: tolerance))
    }

    @Test func theRowsMinimumHeightsStopAMasterDragThatWouldSqueezeThem() {
        var ws = portrait()
        ws.setMinimumHeight(200, for: 2)
        ws.setMinimumHeight(200, for: 3)
        let result = drop(&ws, 1, EdgeShift(bottom: 316))  // maxY 900: raw 884 -> clamped to 1136 - 400
        #expect(result == .resized)
        #expect(near(ws.tile(dropSpace)?.ratio, 736.0 / 1136.0))
        #expect(near(slot(ws, 2).height, 200, tolerance: tolerance))
    }

    @Test func aMasterDragPastTheRowsMinimumsWhereTheLayoutCannotChangeSnapsBackWithTheTileUntouched() {
        var ws = portrait()
        ws.setMinimumHeight(300, for: 2)
        ws.setMinimumHeight(300, for: 3)  // the master already shows 536 high
        let before = ws
        #expect(drop(&ws, 1, EdgeShift(bottom: 348)) == .snapBack)  // maxY 552 -> 900
        #expect(ws == before)
    }

    @Test func aRowsMinimumHeightClampsTheDraggedPair() {
        // maxY 884 -> 984 would leave row 3 184 high; its minimum 250 gives rows 318 and 250.
        var ws = portrait()
        ws.setMinimumHeight(250, for: 3)
        let result = drop(&ws, 2, EdgeShift(bottom: 100))
        #expect(result == .resized)
        #expect(near(slot(ws, 2).height, 318, tolerance: tolerance))
        #expect(near(slot(ws, 3).height, 250, tolerance: tolerance))
    }
}

@Suite struct WorkspacesDropGuardTests {
    @Test func aWindowInNoTileIsUnchanged() {
        var ws = landscapeSetup()
        let before = ws
        let frame = CGRect(x: 100, y: 100, width: 200, height: 200)
        #expect(ws.drop(99, from: frame, to: frame.offsetBy(dx: 300, dy: 0)) == .unchanged)
        #expect(ws == before)
    }

    @Test func aWindowOfAnInactiveSpaceIsUnchanged() {
        var ws = landscapeSetup()
        ws.insert(9, into: SpaceKey(display: "A", space: 2))
        let before = ws
        let frame = CGRect(x: 100, y: 100, width: 200, height: 200)
        #expect(ws.drop(9, from: frame, to: shifted(frame, by: EdgeShift(right: 100))) == .unchanged)
        #expect(ws == before)
    }

    @Test func aDropThatMovedNoEdgeIsUnchanged() {
        var ws = landscapeSetup()
        let before = ws
        #expect(drop(&ws, 2, EdgeShift(left: 1, right: -1, top: 2, bottom: 1)) == .unchanged)
        #expect(ws == before)
    }

    private func landscapeSetup() -> Workspaces { dropWorkspaces(dropLandscape, [1, 2, 3, 4]) }
}

@Suite struct WorkspacesDropBesideFullScreenTests {
    /// Review round 3: with a full-screen window in the tile, the solved frames are not the rows'
    /// real slots, so an edge drag of any other window snaps back and changes nothing.
    @Test func anEdgeDragOfAnotherWindowInAFullScreenTileSnapsBack() {
        var ws = dropWorkspaces(dropLandscape, [1, 2, 3, 4])
        ws.focus(3)
        ws.toggleFullScreen(on: "A")
        let before = ws
        let old = CGRect(x: 508, y: 16, width: 476, height: 246)  // row 2's slot under the full-screen window
        #expect(ws.drop(2, from: old, to: shifted(old, by: EdgeShift(bottom: 38))) == .snapBack)
        #expect(ws == before)
    }

    @Test func aRatioDragOfTheMasterInAFullScreenTileSnapsBack() {
        var ws = dropWorkspaces(dropLandscape, [1, 2, 3, 4])
        ws.focus(3)
        ws.toggleFullScreen(on: "A")
        let before = ws
        let old = CGRect(x: 16, y: 16, width: 476, height: 770)
        #expect(ws.drop(1, from: old, to: shifted(old, by: EdgeShift(right: 148))) == .snapBack)
        #expect(ws == before)
    }
}
