import Testing
import CoreGraphics
import IWMCore

/// Whole = (10, 10, 980, 780) after the gap; a quarter of it is 245 wide and 195 tall.
private func viewport(_ offset: CGSize = .zero) -> Viewport {
    Viewport(frame: CGRect(x: 0, y: 0, width: 1000, height: 800), gap: 10, deckOffset: offset)
}

private func deckOf(_ count: UInt32) -> Tile {
    var tile = Tile(layout: .deck)
    for id in 1...count { tile.insert(WindowID(id)) }
    return tile
}

/// Frames of a deck of `count` windows (the last inserted is the front), window `id` at depth `count - id`.
private func solve(_ count: UInt32, offset: CGSize, orientation: Orientation = .landscape) -> Layout {
    Solver.solve(deckOf(count), in: viewport(offset), orientation: orientation)
}

private func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
    CGRect(x: x, y: y, width: w, height: h)
}

private struct Case: Sendable {
    var offset: CGSize
    var count: UInt32
    /// (window, expected frame)
    var expected: [(WindowID, CGRect)]
}

private let cases: [Case] = [
    // n = 2: caps are 10 and 6.
    Case(offset: CGSize(width: 24, height: 28), count: 3,
         expected: [(3, rect(58, 66, 932, 724)), (2, rect(34, 38, 932, 724)), (1, rect(10, 10, 932, 724))]),
    // Both caps are 3: windows deeper than 3 share the backmost slot.
    Case(offset: CGSize(width: 64, height: 64), count: 5,
         expected: [(5, rect(202, 202, 788, 588)), (4, rect(138, 138, 788, 588)), (3, rect(74, 74, 788, 588)),
                    (2, rect(10, 10, 788, 588)), (1, rect(10, 10, 788, 588))]),
    // Only x is set: y sets no cap.
    Case(offset: CGSize(width: 64, height: 0), count: 5,
         expected: [(5, rect(202, 10, 788, 780)), (4, rect(138, 10, 788, 780)), (3, rect(74, 10, 788, 780)),
                    (2, rect(10, 10, 788, 780)), (1, rect(10, 10, 788, 780))]),
    // Only y is set: x sets no cap.
    Case(offset: CGSize(width: 0, height: 64), count: 5,
         expected: [(5, rect(10, 202, 980, 588)), (4, rect(10, 138, 980, 588)), (3, rect(10, 74, 980, 588)),
                    (2, rect(10, 10, 980, 588)), (1, rect(10, 10, 980, 588))]),
    // x allows 2 steps (245 / 100), y allows 19: the smaller wins.
    Case(offset: CGSize(width: 100, height: 10), count: 5,
         expected: [(5, rect(210, 30, 780, 760)), (4, rect(110, 20, 780, 760)), (3, rect(10, 10, 780, 760)),
                    (2, rect(10, 10, 780, 760)), (1, rect(10, 10, 780, 760))]),
    // y allows 2 steps (195 / 80 = 2), x allows 17.
    Case(offset: CGSize(width: 10, height: 80), count: 4,
         expected: [(4, rect(30, 170, 960, 620)), (3, rect(20, 90, 960, 620)), (2, rect(10, 10, 960, 620)),
                    (1, rect(10, 10, 960, 620))]),
    // Fewer windows than the cap: n = count - 1.
    Case(offset: CGSize(width: 10, height: 10), count: 2,
         expected: [(2, rect(20, 20, 970, 770)), (1, rect(10, 10, 970, 770))]),
]

@Suite struct SolverDeckTests {
    @Test(arguments: cases.indices)
    func theWindowsCascadeFromTheFront(index: Int) {
        let item = cases[index]
        let layout = solve(item.count, offset: item.offset)
        #expect(layout.frames.count == item.expected.count)
        for (window, frame) in item.expected {
            #expect(near(layout.frames[window], frame), "window \(window.raw): \(String(describing: layout.frames[window]))")
        }
    }

    @Test func aZeroOffsetGivesEveryWindowTheWholeFrameInsetByTheGap() {
        let layout = solve(4, offset: .zero)
        #expect(layout.frames.count == 4)
        for window: WindowID in [1, 2, 3, 4] {
            #expect(near(layout.frames[window], rect(10, 10, 980, 780)))
        }
    }

    @Test func aSingleWindowFillsTheWhole() {
        let layout = solve(1, offset: CGSize(width: 24, height: 28))
        #expect(near(layout.frames[1], rect(10, 10, 980, 780)))
    }

    @Test func depthFollowsRecencyNotWindowOrder() {
        var tile = deckOf(3)
        tile.focus(1)  // recency [1, 3, 2]
        let layout = Solver.solve(tile, in: viewport(CGSize(width: 24, height: 28)), orientation: .landscape)
        #expect(near(layout.frames[1], rect(58, 66, 932, 724)))
        #expect(near(layout.frames[3], rect(34, 38, 932, 724)))
        #expect(near(layout.frames[2], rect(10, 10, 932, 724)))
    }

    @Test func aFullScreenWindowGetsTheWholeFrameAndTheOthersStay() {
        var tile = deckOf(3)
        tile.toggleFullScreen()  // window 3, the front
        let layout = Solver.solve(tile, in: viewport(CGSize(width: 24, height: 28)), orientation: .landscape)
        #expect(layout.fullScreen == 3)
        #expect(near(layout.frames[3], rect(10, 10, 980, 780)))
        #expect(near(layout.frames[2], rect(34, 38, 932, 724)))
        #expect(near(layout.frames[1], rect(10, 10, 932, 724)))
    }

    @Test func minimumsAreIgnored() {
        let offset = CGSize(width: 24, height: 28)
        let plain = solve(3, offset: offset)
        let held = Solver.solve(deckOf(3), in: viewport(offset), orientation: .landscape,
                                minimumWidths: [1: 900, 2: 700, 3: 950], minimumHeights: [1: 700, 3: 770])
        #expect(held == plain)
    }

    @Test(arguments: [Orientation.landscape, .portrait])
    func orientationDoesNotChangeTheGeometry(orientation: Orientation) {
        let offset = CGSize(width: 24, height: 28)
        #expect(solve(3, offset: offset, orientation: orientation) == solve(3, offset: offset, orientation: .landscape))
    }

    @Test func theViewportDefaultsToNoOffset() {
        #expect(Viewport(frame: .zero, gap: 1).deckOffset == .zero)
    }

    @Test func masterStackIgnoresTheOffset() {
        let tile = tileOf([1, 2, 3])
        let with = Solver.solve(tile, in: viewport(CGSize(width: 24, height: 28)), orientation: .landscape)
        let without = Solver.solve(tile, in: viewport(), orientation: .landscape)
        #expect(with == without)
    }
}
