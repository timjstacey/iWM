import Testing
import CoreGraphics
@testable import IWMCore

// Half column = 696 wide, a full-width column 1408; laptop viewport w = 1440, g = 16.
@Suite struct StripMoveTests {
    @Test func moveLeftSwapsWithTheLeftNeighbourAndFocusFollows() {
        var s = stripOf([1, 2, 3])
        s.moveLeft(in: laptopViewport)
        #expect(s.windows == [1, 3, 2])
        #expect(s.focusedIndex == 1)
        #expect(s.focusedWindow == 3)
        #expect(invariantsHold(s))
    }

    @Test func moveRightSwapsWithTheRightNeighbourAndFocusFollows() {
        var s = stripOf([1, 2, 3])
        s.focusLeft(in: laptopViewport)
        s.moveRight(in: laptopViewport)
        #expect(s.windows == [1, 3, 2])
        #expect(s.focusedIndex == 2)
        #expect(s.focusedWindow == 2)
        #expect(invariantsHold(s))
    }

    @Test func moveLeftAtTheFirstColumnIsANoOp() {
        var s = stripOf([1, 2, 3])
        s.focus(1, in: laptopViewport)
        let before = s
        s.moveLeft(in: laptopViewport)
        #expect(s == before)
    }

    @Test func moveRightAtTheLastColumnIsANoOp() {
        var s = stripOf([1, 2, 3])
        let before = s
        s.moveRight(in: laptopViewport)
        #expect(s == before)
    }

    @Test func moveLeftInAnEmptyStripIsANoOp() {
        var s = Strip()
        s.moveLeft(in: laptopViewport)
        #expect(s == Strip())
    }

    @Test func moveRightInAnEmptyStripIsANoOp() {
        var s = Strip()
        s.moveRight(in: laptopViewport)
        #expect(s == Strip())
    }

    @Test func moveRightScrollsToKeepTheMovedColumnVisible() {
        var s = strip(columns: [column(1), column(2, width: 1), column(3)], focused: 0, offset: 0)
        s.moveRight(in: laptopViewport)
        #expect(s.windows == [2, 1, 3])
        // column 1 now at x = 1440. The minimum scroll (offset 712) would show it beside part of the
        // full column 2, an empty half; pair-snap shows it with column 3: offset = 1440 - 16
        #expect(near(s.viewOffset, 1424))
        #expect(invariantsHold(s))
    }

    @Test func moveLeftScrollsToKeepTheMovedColumnVisible() {
        var s = strip(columns: [column(1), column(2, width: 1), column(3)], focused: 2, offset: 1424)
        s.moveLeft(in: laptopViewport)
        #expect(s.windows == [1, 3, 2])
        // column 3 now at x = 728. The minimum scroll (offset 712) would leave an empty half beside
        // it (column 2 is full); pair-snap shows it with column 1: offset 0
        #expect(near(s.viewOffset, 0))
        #expect(invariantsHold(s))
    }

    @Test func movingCarriesTheColumnsWidthAndMinimum() {
        var s = strip(columns: [column(1), column(2, width: third, minimum: 500)], focused: 1, offset: 0)
        s.moveLeft(in: laptopViewport)
        #expect(s.columns[0].width == third)
        #expect(s.columns[0].minimumWidth == 500)
    }

    private let third = 1.0 / 3.0
}
