import Testing
import CoreGraphics
import IWMCore

/// Gap 10. Usable width 970; at ratio 0.5 the master and the deck area are 485 wide, the deck area
/// is (505, 10, 485, 780) and a quarter of it is 121.25 by 195.
private func landscape(_ offset: CGSize) -> Viewport {
    Viewport(frame: CGRect(x: 0, y: 0, width: 1000, height: 800), gap: 10, masterDeckOffset: offset)
}

/// Gap 10. Usable height 1170; at ratio 0.5 the master and the deck area are 585 tall, the deck
/// area is (10, 605, 780, 585) and a quarter of it is 195 by 146.25.
private func portrait(_ offset: CGSize) -> Viewport {
    Viewport(frame: CGRect(x: 0, y: 0, width: 800, height: 1200), gap: 10, masterDeckOffset: offset)
}

private func deck(_ windows: UInt32) -> Tile {
    masterDeckOf((1...windows + 1).map { WindowID($0) })
}

private func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
    CGRect(x: x, y: y, width: w, height: h)
}

private func offset(_ x: CGFloat, _ y: CGFloat) -> CGSize { CGSize(width: x, height: y) }

struct MasterDeckCase: Sendable {
    var offset: CGSize
    var deckWindows: UInt32
    var master: CGRect
    /// Deck frames front to back (the front is the highest window ID).
    var frontToBack: [CGRect]
}

private let wide = rect(10, 10, 485, 780)

private let landscapeCases: [MasterDeckCase] = [
    MasterDeckCase(offset: offset(0, 30), deckWindows: 1, master: wide, frontToBack: [rect(505, 10, 485, 780)]),
    MasterDeckCase(offset: offset(0, 30), deckWindows: 2, master: wide,
                   frontToBack: [rect(505, 40, 485, 750), rect(505, 10, 485, 750)]),
    MasterDeckCase(offset: offset(0, 30), deckWindows: 5, master: wide,
                   frontToBack: [rect(505, 130, 485, 660), rect(505, 100, 485, 660), rect(505, 70, 485, 660),
                                 rect(505, 40, 485, 660), rect(505, 10, 485, 660)]),
    MasterDeckCase(offset: offset(20, 30), deckWindows: 3, master: wide,
                   frontToBack: [rect(545, 70, 445, 720), rect(525, 40, 445, 720), rect(505, 10, 445, 720)]),
    // Cap from a quarter of the deck area (121.25), not of the screen: 2 steps.
    MasterDeckCase(offset: offset(50, 0), deckWindows: 5, master: wide,
                   frontToBack: [rect(605, 10, 385, 780), rect(555, 10, 385, 780), rect(505, 10, 385, 780),
                                 rect(505, 10, 385, 780), rect(505, 10, 385, 780)]),
    MasterDeckCase(offset: offset(0, 80), deckWindows: 4, master: wide,
                   frontToBack: [rect(505, 170, 485, 620), rect(505, 90, 485, 620), rect(505, 10, 485, 620),
                                 rect(505, 10, 485, 620)]),
    MasterDeckCase(offset: .zero, deckWindows: 3, master: wide,
                   frontToBack: [rect(505, 10, 485, 780), rect(505, 10, 485, 780), rect(505, 10, 485, 780)]),
]

private let tall = rect(10, 10, 780, 585)

private let portraitCases: [MasterDeckCase] = [
    MasterDeckCase(offset: offset(0, 30), deckWindows: 1, master: tall, frontToBack: [rect(10, 605, 780, 585)]),
    MasterDeckCase(offset: offset(0, 30), deckWindows: 2, master: tall,
                   frontToBack: [rect(10, 635, 780, 555), rect(10, 605, 780, 555)]),
    MasterDeckCase(offset: offset(0, 30), deckWindows: 4, master: tall,
                   frontToBack: [rect(10, 695, 780, 495), rect(10, 665, 780, 495), rect(10, 635, 780, 495),
                                 rect(10, 605, 780, 495)]),
    MasterDeckCase(offset: offset(20, 30), deckWindows: 3, master: tall,
                   frontToBack: [rect(50, 665, 740, 525), rect(30, 635, 740, 525), rect(10, 605, 740, 525)]),
]

private func check(_ item: MasterDeckCase, _ viewport: Viewport, _ orientation: Orientation) {
    let layout = Solver.solve(deck(item.deckWindows), in: viewport, orientation: orientation)
    expect(layout, master: item.master, frontToBack: item.frontToBack)
}

/// The tile holds master 1 and deck windows 2 and up, the highest in front.
private func expect(_ layout: Layout, master: CGRect, frontToBack: [CGRect]) {
    #expect(layout.frames.count == frontToBack.count + 1)
    #expect(near(layout.frames[1], master), "master: \(String(describing: layout.frames[1]))")
    for (depth, frame) in frontToBack.enumerated() {
        let window = WindowID(UInt32(frontToBack.count + 1 - depth))
        #expect(near(layout.frames[window], frame), "window \(window.raw): \(String(describing: layout.frames[window]))")
    }
}

@Suite struct SolverMasterDeckTests {
    @Test(arguments: landscapeCases.indices)
    func landscapePutsTheMasterLeftAndTheDeckRight(index: Int) {
        let item = landscapeCases[index]
        check(item, landscape(item.offset), .landscape)
    }

    @Test(arguments: portraitCases.indices)
    func portraitPutsTheMasterOnTopAndTheDeckBelow(index: Int) {
        let item = portraitCases[index]
        check(item, portrait(item.offset), .portrait)
    }

    @Test func theViewportDefaultsToNoMasterDeckOffset() {
        #expect(Viewport(frame: .zero, gap: 1).masterDeckOffset == .zero)
    }

    @Test func theFullDecksOffsetIsNotUsed() {
        var viewport = landscape(.zero)
        viewport.deckOffset = offset(24, 28)
        let layout = Solver.solve(deck(2), in: viewport, orientation: .landscape)
        expect(layout, master: wide, frontToBack: [rect(505, 10, 485, 780), rect(505, 10, 485, 780)])
    }

    @Test func depthFollowsRecencyNotStackOrder() {
        let tile = masterDeckOf([1, 2, 3, 4], focusing: [2])  // deck front to back: 2, 4, 3
        let layout = Solver.solve(tile, in: landscape(offset(0, 30)), orientation: .landscape)
        #expect(near(layout.frames[2], rect(505, 70, 485, 720)))
        #expect(near(layout.frames[4], rect(505, 40, 485, 720)))
        #expect(near(layout.frames[3], rect(505, 10, 485, 720)))
    }

    @Test func theRatioSplitsTheWidthAndCapsAgainstTheNarrowerDeck() {
        var tile = deck(5)
        tile.setRatio(0.7)  // master 679, deck 291: a quarter is 72.75, 3 steps of 20
        let layout = Solver.solve(tile, in: landscape(offset(20, 0)), orientation: .landscape)
        expect(layout, master: rect(10, 10, 679, 780), frontToBack: [
            rect(759, 10, 231, 780), rect(739, 10, 231, 780), rect(719, 10, 231, 780),
            rect(699, 10, 231, 780), rect(699, 10, 231, 780),
        ])
    }

    @Test func aFullScreenDeckWindowGetsTheWholeFrame() {
        var tile = deck(2)
        tile.toggleFullScreen()  // window 3
        let layout = Solver.solve(tile, in: landscape(offset(0, 30)), orientation: .landscape)
        #expect(layout.fullScreen == 3)
        expect(layout, master: wide, frontToBack: [rect(10, 10, 980, 780), rect(505, 10, 485, 750)])
    }
}

@Suite struct SolverMasterDeckMinimumTests {
    @Test func aDeckMinimumWidthPlusTheTotalOffsetHoldsTheSplit() {
        let layout = Solver.solve(deck(3), in: landscape(offset(20, 30)), orientation: .landscape,
                                  minimumWidths: [2: 500])
        expect(layout, master: rect(10, 10, 430, 780), frontToBack: [
            rect(490, 70, 500, 720), rect(470, 40, 500, 720), rect(450, 10, 500, 720),
        ])
    }

    @Test func theStepCountIsFixedBeforeTheMinimumsApply() {
        let layout = Solver.solve(deck(5), in: landscape(offset(50, 0)), orientation: .landscape,
                                  minimumWidths: [3: 600])
        expect(layout, master: rect(10, 10, 270, 780), frontToBack: [
            rect(390, 10, 600, 780), rect(340, 10, 600, 780), rect(290, 10, 600, 780),
            rect(290, 10, 600, 780), rect(290, 10, 600, 780),
        ])
    }

    @Test func theMastersOwnMinimumWidthWins() {
        let layout = Solver.solve(deck(3), in: landscape(offset(20, 30)), orientation: .landscape,
                                  minimumWidths: [1: 700, 2: 500])
        expect(layout, master: rect(10, 10, 700, 780), frontToBack: [
            rect(760, 70, 230, 720), rect(740, 40, 230, 720), rect(720, 10, 230, 720),
        ])
    }

    @Test func withNoLearnedMinimumTheOffsetDoesNotHoldTheSplit() {
        var tile = deck(3)
        tile.setRatio(0.9)  // master 873, deck 97: 1 step of 20
        let layout = Solver.solve(tile, in: landscape(offset(20, 30)), orientation: .landscape)
        expect(layout, master: rect(10, 10, 873, 780), frontToBack: [
            rect(913, 40, 77, 750), rect(893, 10, 77, 750), rect(893, 10, 77, 750),
        ])
    }

    @Test func portraitUsesTheDeckMinimumHeightPlusTheTotalOffset() {
        let layout = Solver.solve(deck(3), in: portrait(offset(0, 30)), orientation: .portrait,
                                  minimumHeights: [2: 700])
        expect(layout, master: rect(10, 10, 780, 410), frontToBack: [
            rect(10, 490, 780, 700), rect(10, 460, 780, 700), rect(10, 430, 780, 700),
        ])
    }

    @Test func portraitDeckMinimumIsTheLargestNotTheSum() {
        let layout = Solver.solve(deck(3), in: portrait(offset(0, 30)), orientation: .portrait,
                                  minimumHeights: [2: 500, 3: 650])
        expect(layout, master: rect(10, 10, 780, 460), frontToBack: [
            rect(10, 540, 780, 650), rect(10, 510, 780, 650), rect(10, 480, 780, 650),
        ])
    }

    @Test func portraitKeepsTheMastersOwnMinimumHeight() {
        let layout = Solver.solve(deck(3), in: portrait(offset(0, 30)), orientation: .portrait,
                                  minimumHeights: [1: 700])
        expect(layout, master: rect(10, 10, 780, 700), frontToBack: [
            rect(10, 780, 780, 410), rect(10, 750, 780, 410), rect(10, 720, 780, 410),
        ])
    }

    @Test func portraitMinimumsThatDoNotAllFitAreIgnored() {
        let layout = Solver.solve(deck(3), in: portrait(offset(0, 30)), orientation: .portrait,
                                  minimumHeights: [1: 600, 2: 600])
        expect(layout, master: tall, frontToBack: [
            rect(10, 665, 780, 525), rect(10, 635, 780, 525), rect(10, 605, 780, 525),
        ])
    }

    @Test func theStepsAreCappedAgainWhenTheMastersMinimumSqueezesTheDeck() {
        // 2 steps of 50 at the ratio; the deck area ends up 270 wide, where a quarter holds 1.
        let layout = Solver.solve(deck(5), in: landscape(offset(50, 0)), orientation: .landscape,
                                  minimumWidths: [1: 700])
        expect(layout, master: rect(10, 10, 700, 780), frontToBack: [
            rect(770, 10, 220, 780), rect(720, 10, 220, 780), rect(720, 10, 220, 780),
            rect(720, 10, 220, 780), rect(720, 10, 220, 780),
        ])
    }

    @Test func aDeckTooShortForAnyStepIsSquaredUp() {
        // 4 steps of 30 at the ratio; the deck area ends up 90 tall.
        let layout = Solver.solve(deck(5), in: portrait(offset(0, 30)), orientation: .portrait,
                                  minimumHeights: [1: 1080])
        expect(layout, master: rect(10, 10, 780, 1080),
               frontToBack: [CGRect](repeating: rect(10, 1100, 780, 90), count: 5))
    }

    @Test func stepsThatWouldPushAWindowUnderItsMinimumAreDropped() {
        // The master is held at a tenth (97), the deck area is 873 wide: 800 leaves room for 1 step.
        let layout = Solver.solve(deck(5), in: landscape(offset(50, 0)), orientation: .landscape,
                                  minimumWidths: [4: 800])
        expect(layout, master: rect(10, 10, 97, 780), frontToBack: [
            rect(167, 10, 823, 780), rect(117, 10, 823, 780), rect(117, 10, 823, 780),
            rect(117, 10, 823, 780), rect(117, 10, 823, 780),
        ])
    }

    @Test func aMinimumThatLeavesNoRoomForAStepSquaresUpTheDeck() {
        let layout = Solver.solve(deck(5), in: landscape(offset(50, 0)), orientation: .landscape,
                                  minimumWidths: [4: 860])
        expect(layout, master: rect(10, 10, 97, 780),
               frontToBack: [CGRect](repeating: rect(117, 10, 873, 780), count: 5))
    }
}
