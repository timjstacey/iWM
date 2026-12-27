import Testing
import CoreGraphics
import IWMCore

private let tolerance: CGFloat = 0.5

private func landscape(_ ids: [WindowID] = [1, 2, 3, 4]) -> Workspaces { dropWorkspaces(dropLandscape, ids) }
private func portrait() -> Workspaces { dropWorkspaces(dropPortrait, [1, 2, 3]) }

private func preview(_ ws: Workspaces, _ window: WindowID, _ shift: EdgeShift) -> Layout? {
    let old = slot(ws, window)
    return ws.previewDrop(window, from: old, to: shifted(old, by: shift))
}

/// The frames `drop` commits for the same drag, on a copy.
private func committed(_ ws: Workspaces, _ window: WindowID, _ shift: EdgeShift) -> [WindowID: CGRect] {
    var copy = ws
    _ = drop(&copy, window, shift)
    return copy.layout(on: "A")?.frames ?? [:]
}

private func sameFrames(_ a: [WindowID: CGRect]?, _ b: [WindowID: CGRect]) -> Bool {
    guard let a, !a.isEmpty, a.keys == b.keys else { return false }
    return a.allSatisfy { near($0.value, b[$0.key] ?? .null, tolerance: tolerance) }
}

private typealias PreviewCase = (WindowID, EdgeShift)

private let landscapeCases: [PreviewCase] = [
    (1, EdgeShift(right: 148)),                 // master edge, wider
    (1, EdgeShift(right: -192)),                // master edge, narrower
    (3, EdgeShift(left: 192)),                  // stack left edge
    (2, EdgeShift(bottom: 38)),                 // stack boundary down
    (3, EdgeShift(top: 22)),                    // stack boundary, from the lower row
    (4, EdgeShift(top: -40)),                   // last pair
    (2, EdgeShift(left: 192, bottom: 38)),      // ratio and weights
]

private let portraitCases: [PreviewCase] = [
    (1, EdgeShift(bottom: 216)),
    (2, EdgeShift(top: 100)),
    (2, EdgeShift(bottom: 66)),
    (3, EdgeShift(top: 100)),
]

@Suite struct WorkspacesPreviewDropMatchesDropTests {
    @Test(arguments: landscapeCases)
    func landscapePreviewEqualsTheCommittedLayout(window: WindowID, shift: EdgeShift) {
        let ws = landscape()
        #expect(sameFrames(preview(ws, window, shift)?.frames, committed(ws, window, shift)))
    }

    @Test(arguments: portraitCases)
    func portraitPreviewEqualsTheCommittedLayout(window: WindowID, shift: EdgeShift) {
        let ws = portrait()
        #expect(sameFrames(preview(ws, window, shift)?.frames, committed(ws, window, shift)))
    }

    @Test func theMastersEdgePreviewPutsTheDividerWhereTheDragIs() {
        let layout = preview(landscape(), 1, EdgeShift(right: 148))
        #expect(near(layout?.frames[1]?.maxX, 640, tolerance: tolerance))
    }

    @Test func aMasterMinimumWidthHoldsInThePreviewAsInTheDrop() {
        var ws = landscape()
        ws.setMinimumWidth(400, for: 1)
        let shift = EdgeShift(right: -192)
        #expect(sameFrames(preview(ws, 1, shift)?.frames, committed(ws, 1, shift)))
        #expect(near(preview(ws, 1, shift)?.frames[1]?.width, 400, tolerance: tolerance))
    }

    @Test func aStackMinimumWidthHoldsInThePreviewAsInTheDrop() {
        var ws = landscape()
        ws.setMinimumWidth(400, for: 3)
        let shift = EdgeShift(right: 208)
        #expect(sameFrames(preview(ws, 1, shift)?.frames, committed(ws, 1, shift)))
        #expect(near(preview(ws, 1, shift)?.frames[3]?.width, 400, tolerance: tolerance))
    }

    @Test func aRowMinimumHeightHoldsInThePreviewAsInTheDrop() {
        var ws = landscape()
        ws.setMinimumHeight(200, for: 3)
        let shift = EdgeShift(bottom: 138)
        #expect(sameFrames(preview(ws, 2, shift)?.frames, committed(ws, 2, shift)))
        #expect(near(preview(ws, 2, shift)?.frames[3]?.height, 200, tolerance: tolerance))
    }

    @Test func aPortraitMinimumHeightHoldsInThePreviewAsInTheDrop() {
        var ws = portrait()
        ws.setMinimumHeight(250, for: 3)
        let shift = EdgeShift(bottom: 100)
        #expect(sameFrames(preview(ws, 2, shift)?.frames, committed(ws, 2, shift)))
        #expect(near(preview(ws, 2, shift)?.frames[3]?.height, 250, tolerance: tolerance))
    }

    @Test func theRowFloorHoldsInThePreviewAsInTheDrop() {
        let ws = landscape()
        let shift = EdgeShift(bottom: 218)  // row 3 would fall below 5% of the viewport (40.1)
        #expect(sameFrames(preview(ws, 2, shift)?.frames, committed(ws, 2, shift)))
        #expect(near(preview(ws, 2, shift)?.frames[3]?.height, 40.1, tolerance: tolerance))
    }
}

@Suite struct WorkspacesPreviewDropPurityTests {
    @Test func previewingLeavesTheWorkspacesEqualToBefore() {
        let ws = landscape()
        let before = ws
        _ = preview(ws, 1, EdgeShift(right: 148))
        _ = preview(ws, 2, EdgeShift(bottom: 38))
        _ = preview(ws, 3, EdgeShift(left: 192))
        #expect(ws == before)
    }

    @Test func manyPreviewsOfGrowingDragsLeaveTheLayoutUnchanged() {
        let ws = landscape()
        let before = ws.layout(on: "A")?.frames
        for dx in stride(from: CGFloat(10), through: 200, by: 10) { _ = preview(ws, 1, EdgeShift(right: dx)) }
        #expect(ws.layout(on: "A")?.frames == before)
    }

    @Test func aDropAfterPreviewsStillGivesTheResultFromTheStartState() {
        var ws = landscape()
        let expected = committed(ws, 1, EdgeShift(right: 148))
        for dx in stride(from: CGFloat(10), through: 200, by: 10) { _ = preview(ws, 1, EdgeShift(right: dx)) }
        #expect(drop(&ws, 1, EdgeShift(right: 148)) == .resized)
        #expect(sameFrames(ws.layout(on: "A")?.frames, expected))
        #expect(near(ws.tile(dropSpace)?.ratio, 624.0 / 952.0))
    }
}

@Suite struct WorkspacesPreviewDropNilTests {
    @Test func aTitleBarMoveHasNoPreview() {
        #expect(preview(landscape(), 3, .translate(dx: 30, dy: 20)) == nil)
    }

    @Test func aCrossDisplayDragHasNoPreview() {
        var ws = landscape()
        ws.setViewport(Viewport(frame: CGRect(x: 1000, y: 0, width: 1000, height: 802), gap: 16), for: "B")
        ws.setActiveSpace(1, on: "B")
        let old = slot(ws, 3)
        let new = CGRect(x: 1100, y: old.minY, width: old.width + 200, height: old.height)
        #expect(ws.previewDrop(3, from: old, to: new) == nil)
    }

    @Test func aDeckTileHasNoPreview() {
        var ws = landscape()
        cycleToDeck(&ws, on: "A")
        let old = CGRect(x: 16, y: 16, width: 968, height: 770)
        #expect(ws.previewDrop(4, from: old, to: shifted(old, by: EdgeShift(right: -100))) == nil)
    }

    @Test func aFullScreenTileHasNoPreview() {
        var ws = landscape()
        ws.toggleFullScreen(on: "A")
        #expect(preview(ws, 4, EdgeShift(left: 100)) == nil)
    }

    @Test func aFullScreenTileHasNoPreviewForAnotherWindowEither() {
        var ws = landscape()
        ws.focus(3)
        ws.toggleFullScreen(on: "A")
        let old = CGRect(x: 508, y: 16, width: 476, height: 246)
        #expect(ws.previewDrop(2, from: old, to: shifted(old, by: EdgeShift(bottom: 38))) == nil)
    }

    @Test func aLoneWindowHasNoPreview() {
        #expect(preview(landscape([1]), 1, EdgeShift(right: -200)) == nil)
    }

    @Test(arguments: [
        (1, EdgeShift(left: 44)), (1, EdgeShift(top: 24)), (1, EdgeShift(bottom: -20)),
        (3, EdgeShift(right: -34)), (2, EdgeShift(top: 34)), (4, EdgeShift(bottom: -36)),
    ] as [PreviewCase])
    func aTileBoundaryEdgeHasNoPreview(window: WindowID, shift: EdgeShift) {
        #expect(preview(landscape(), window, shift) == nil)
    }

    @Test func aPortraitOuterEdgeHasNoPreview() {
        #expect(preview(portrait(), 2, EdgeShift(left: 30)) == nil)
    }

    @Test func aDragThatMovedNoEdgeHasNoPreview() {
        #expect(preview(landscape(), 2, EdgeShift(left: 1, right: -1, top: 2, bottom: 1)) == nil)
    }

    @Test func aDragPastAMinimumWhereTheLayoutCannotChangeHasNoPreview() {
        var ws = landscape()
        ws.setMinimumWidth(600, for: 1)
        #expect(preview(ws, 1, EdgeShift(right: -216)) == nil)
    }

    @Test func aWindowInNoTileHasNoPreview() {
        let frame = CGRect(x: 100, y: 100, width: 200, height: 200)
        #expect(landscape().previewDrop(99, from: frame, to: shifted(frame, by: EdgeShift(right: 100))) == nil)
    }

    @Test func aWindowOfAnInactiveSpaceHasNoPreview() {
        var ws = landscape()
        ws.insert(9, into: SpaceKey(display: "A", space: 2))
        let frame = CGRect(x: 100, y: 100, width: 200, height: 200)
        #expect(ws.previewDrop(9, from: frame, to: shifted(frame, by: EdgeShift(right: 100))) == nil)
    }
}
