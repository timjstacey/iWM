import Testing
import CoreGraphics
import IWMCore

/// `dropLandscape` with offset (20, 30): master (16, 16, 476, 770), deck area from x 508; with
/// three deck windows the front one is (548, 76, 436, 710).
private let wide = Viewport(frame: dropLandscape.frame, gap: 16, masterDeckOffset: CGSize(width: 20, height: 30))

/// `dropPortrait` with offset (0, 30): master (16, 16, 768, 576), deck area from y 608; with three
/// deck windows the front one starts at y 668.
private let tall = Viewport(frame: dropPortrait.frame, gap: 16, masterDeckOffset: CGSize(width: 0, height: 30))

/// Master 1, deck front to back 4, 3, 2; 4 focused.
private func space(_ viewport: Viewport = wide) -> Workspaces {
    layoutWorkspaces(.masterDeck, viewport, [1, 2, 3, 4])
}

private let nudge = EdgeShift.translate(dx: -20, dy: 10)

private func dropOnto(_ ws: inout Workspaces, _ window: WindowID, _ onto: WindowID) -> DropResult {
    let old = slot(ws, window)
    return ws.drop(window, from: old, to: shifted(old, by: nudge), onto: onto)
}

private func preview(_ ws: Workspaces, _ window: WindowID, _ shift: EdgeShift) -> Layout? {
    let old = slot(ws, window)
    return ws.previewDrop(window, from: old, to: shifted(old, by: shift))
}

@Suite struct WorkspacesMasterDeckDropSwapTests {
    @Test(arguments: [4, 3, 2] as [WindowID])
    func theMasterDroppedOnAnyDeckWindowSwapsWithTheDeckFront(onto: WindowID) {
        var ws = space()
        #expect(dropOnto(&ws, 1, onto) == .swapped(4))
        #expect(ws.tile(dropSpace)?.windows == [4, 2, 3, 1])
        #expect(ws.tile(dropSpace)?.focused == 1)
        #expect(ws.raiseAfterSwap(on: "A") == nil)
    }

    @Test func aDeckWindowDroppedOnTheMasterSwapsWithItAndTheOldMasterIsRaised() {
        var ws = space()
        #expect(dropOnto(&ws, 2, 1) == .swapped(1))
        #expect(ws.tile(dropSpace)?.windows == [2, 1, 3, 4])
        #expect(ws.tile(dropSpace)?.recency == [2, 1, 4, 3])
        #expect(ws.raiseAfterSwap(on: "A") == 1)
    }

    @Test func aDeckWindowDroppedOnAnotherSnapsBack() {
        var ws = space()
        let before = ws
        #expect(dropOnto(&ws, 4, 2) == .snapBack)
        #expect(ws == before)
    }

    @Test func aFullScreenTileSnapsBack() {
        var ws = space()
        ws.toggleFullScreen(on: "A")
        let before = ws
        #expect(dropOnto(&ws, 1, 4) == .snapBack)
        #expect(ws == before)
    }
}

@Suite struct WorkspacesMasterDeckDropResizeTests {
    @Test(arguments: [
        (1, EdgeShift(right: 100)),
        (4, EdgeShift(left: 100)),  // corrected by 40
        (3, EdgeShift(left: 100)),  // corrected by 20
        (2, EdgeShift(left: 100)),  // the back window
    ] as [(WindowID, EdgeShift)])
    func draggingTheSharedEdgeSetsTheRatioAndKeepsTheWeights(window: WindowID, shift: EdgeShift) {
        var ws = space()
        let weights = ws.tile(dropSpace)?.weights
        #expect(drop(&ws, window, shift) == .resized)
        #expect(near(ws.tile(dropSpace)?.ratio, 576.0 / 952.0))
        #expect(ws.tile(dropSpace)?.weights == weights)
    }

    @Test(arguments: [
        (1, EdgeShift(bottom: 100)),
        (4, EdgeShift(top: 100)),  // corrected by 60
        (3, EdgeShift(top: 100)),  // corrected by 30
        (2, EdgeShift(top: 100)),  // the back window
    ] as [(WindowID, EdgeShift)])
    func portraitDragsMeasureTheSplitWithOneGapBetweenMasterAndDeck(window: WindowID, shift: EdgeShift) {
        var ws = space(tall)
        #expect(drop(&ws, window, shift) == .resized)
        #expect(near(ws.tile(dropSpace)?.ratio, 676.0 / 1152.0))
    }

    @Test func aDeckWindowsOuterEdgeSnapsBack() {
        var ws = space()
        let before = ws
        #expect(drop(&ws, 4, EdgeShift(right: -100)) == .snapBack)
        #expect(ws == before)
    }

    @Test func aDragStopsAtTheDeckMinimumWidthPlusTheTotalOffset() {
        var ws = space()
        ws.setMinimumWidth(400, for: 2)
        #expect(drop(&ws, 1, EdgeShift(right: 100)) == .resized)
        #expect(near(ws.tile(dropSpace)?.ratio, 512.0 / 952.0))
    }

    @Test func aPortraitDragStopsAtTheDeckMinimumHeightPlusTheTotalOffset() {
        var ws = space(tall)
        ws.setMinimumHeight(500, for: 2)
        #expect(drop(&ws, 1, EdgeShift(bottom: 100)) == .resized)
        #expect(near(ws.tile(dropSpace)?.ratio, 592.0 / 1152.0))
    }

    @Test func aPreviewFromAnOffsetDeckWindowMatchesTheDrop() {
        var ws = space()
        let layout = preview(ws, 4, EdgeShift(left: 100))
        #expect(near(layout?.frames[1], CGRect(x: 16, y: 16, width: 576, height: 770)))
        #expect(near(layout?.frames[4], CGRect(x: 648, y: 76, width: 336, height: 710)))
        #expect(drop(&ws, 4, EdgeShift(left: 100)) == .resized)
        #expect(ws.layout(on: "A")?.frames == layout?.frames)
    }

    @Test func aTitleBarDragHasNoPreview() {
        #expect(preview(space(), 4, nudge) == nil)
    }
}
