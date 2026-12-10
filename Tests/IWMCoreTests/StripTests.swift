import Testing
import CoreGraphics
@testable import IWMCore

// MARK: Shared helpers (used by all four layout test files)

/// Laptop visible frame below a 30 pt menu bar; W = 1440, gap 16.
/// Half column width = 0.5 * (1440 - 16) - 16 = 696; column x = 16, 728, 1440, ...
let laptopViewport = Viewport(frame: CGRect(x: 0, y: 30, width: 1440, height: 870))

func near(_ a: CGFloat?, _ b: CGFloat) -> Bool {
    guard let a else { return false }
    return abs(a - b) <= 0.001
}

func near(_ a: CGRect?, _ b: CGRect) -> Bool {
    guard let a else { return false }
    return near(a.minX, b.minX) && near(a.minY, b.minY) && near(a.width, b.width) && near(a.height, b.height)
}

func near(_ a: CGSize?, _ b: CGSize) -> Bool {
    guard let a else { return false }
    return near(a.width, b.width) && near(a.height, b.height)
}

func near(_ a: CGPoint?, _ b: CGPoint) -> Bool {
    guard let a else { return false }
    return near(a.x, b.x) && near(a.y, b.y)
}

/// A strip built by inserting the windows in order (each lands right of the previous and takes focus).
func stripOf(_ ids: [WindowID], in viewport: Viewport = laptopViewport) -> Strip {
    var strip = Strip()
    for id in ids { _ = strip.insert(id, in: viewport) }
    return strip
}

/// TEST SEAM (assumed API, see report): a strip with explicit column widths, focus and offset.
func strip(widths: [Double], focused: Int, offset: CGFloat) -> Strip {
    let columns = widths.enumerated().map { Column(windows: [WindowID(UInt32($0.offset + 1))], width: $0.element) }
    return Strip(columns: columns, focusedIndex: focused, viewOffset: offset)
}

// MARK: Insert

@Suite struct StripInsertTests {
    @Test func insertIntoEmptyStripFocusesIt() {
        var s = Strip()
        let result = s.insert(1, in: laptopViewport)
        #expect(result)
        #expect(s.windows == [1])
        #expect(s.focusedIndex == 0)
        #expect(s.focusedWindow == 1)
    }

    @Test func insertGoesRightOfFocusedColumnAndTakesFocus() {
        var s = stripOf([1, 2, 3])
        s.focusLeft(in: laptopViewport)
        let result = s.insert(4, in: laptopViewport)
        #expect(result)
        #expect(s.windows == [1, 2, 4, 3])
        #expect(s.focusedIndex == 2)
        #expect(s.focusedWindow == 4)
    }

    @Test func insertDuplicateIsNoOp() {
        var s = stripOf([1, 2])
        let before = s
        let result = s.insert(1, in: laptopViewport)
        #expect(!result)
        #expect(s == before)
    }

    @Test func insertedColumnsHaveDefaultWidth() {
        let s = stripOf([1])
        #expect(Column.defaultWidth == 0.5)
        #expect(s.columns.first?.width == 0.5)
        #expect(s.columns.first?.windows == [1])
    }

    @Test func containsReportsMembership() {
        let s = stripOf([1, 2])
        #expect(s.contains(2))
        #expect(!s.contains(9))
    }
}

// MARK: Geometry

@Suite struct StripGeometryTests {
    @Test func halfColumnWidthIs696() {
        let s = stripOf([1, 2, 3])
        #expect(near(s.columnWidth(at: 0, in: laptopViewport), 696))
    }

    @Test(arguments: [(0, 16.0), (1, 728.0), (2, 1440.0)])
    func columnLeftEdges(index: Int, x: Double) {
        let s = stripOf([1, 2, 3])
        #expect(near(s.columnX(at: index, in: laptopViewport), CGFloat(x)))
    }

    @Test func columnWiderThanViewportIsClampedToWidthMinusTwoGaps() {
        let s = strip(widths: [1.5], focused: 0, offset: 0)
        #expect(near(s.columnWidth(at: 0, in: laptopViewport), 1408))
    }

    @Test func fullWidthColumnFillsViewportBetweenGaps() {
        let s = strip(widths: [1.0], focused: 0, offset: 0)
        #expect(near(s.columnWidth(at: 0, in: laptopViewport), 1408))
    }
}

// MARK: Remove

@Suite struct StripRemoveTests {
    @Test func removeFocusedMiddleFocusesRightNeighbour() {
        var s = stripOf([1, 2, 3])
        s.focus(2, in: laptopViewport)
        let result = s.remove(2, in: laptopViewport)
        #expect(result)
        #expect(s.windows == [1, 3])
        #expect(s.focusedWindow == 3)
        #expect(s.focusedIndex == 1)
    }

    @Test func removeFocusedLastFocusesLeftNeighbour() {
        var s = stripOf([1, 2, 3])
        let result = s.remove(3, in: laptopViewport)
        #expect(result)
        #expect(s.windows == [1, 2])
        #expect(s.focusedWindow == 2)
    }

    @Test func removeFocusedFirstFocusesNewFirst() {
        var s = stripOf([1, 2, 3])
        s.focus(1, in: laptopViewport)
        let result = s.remove(1, in: laptopViewport)
        #expect(result)
        #expect(s.focusedWindow == 2)
        #expect(s.focusedIndex == 0)
    }

    @Test func removeLastWindowEmptiesStrip() {
        var s = stripOf([1])
        let result = s.remove(1, in: laptopViewport)
        #expect(result)
        #expect(s.windows.isEmpty)
        #expect(s.focusedIndex == nil)
        #expect(s.focusedWindow == nil)
        #expect(s.viewOffset == 0)
    }

    @Test func removeUnfocusedRightOfFocusKeepsFocus() {
        var s = stripOf([1, 2, 3])
        s.focus(1, in: laptopViewport)
        let result = s.remove(3, in: laptopViewport)
        #expect(result)
        #expect(s.focusedWindow == 1)
        #expect(s.focusedIndex == 0)
    }

    @Test func removeColumnLeftOfFocusKeepsFocusedColumn() {
        var s = stripOf([1, 2, 3, 4])
        s.focus(4, in: laptopViewport)
        let result = s.remove(1, in: laptopViewport)
        #expect(result)
        #expect(s.focusedWindow == 4)
        #expect(s.focusedIndex == 2)
    }

    @Test func removeColumnLeftOfFocusKeepsFocusedScreenPosition() {
        // Five columns, focus on window 3 after scrolling: o = 712, focused column at screen x 728.
        var s = stripOf([1, 2, 3, 4, 5])
        s.focus(2, in: laptopViewport)
        s.focusRight(in: laptopViewport)
        #expect(near(s.viewOffset, 712))
        let result = s.remove(1, in: laptopViewport)
        #expect(result)
        #expect(s.focusedWindow == 3)
        #expect(near(s.viewOffset, 0))
    }

    @Test func removeAbsentWindowIsNoOp() {
        var s = stripOf([1, 2])
        let before = s
        let result = s.remove(9, in: laptopViewport)
        #expect(!result)
        #expect(s == before)
    }
}

// MARK: Focus

@Suite struct StripFocusTests {
    @Test func focusLeftMovesOneColumn() {
        var s = stripOf([1, 2, 3])
        s.focusLeft(in: laptopViewport)
        #expect(s.focusedWindow == 2)
    }

    @Test func focusLeftClampsAtFirstColumn() {
        var s = stripOf([1, 2])
        s.focusLeft(in: laptopViewport)
        s.focusLeft(in: laptopViewport)
        s.focusLeft(in: laptopViewport)
        #expect(s.focusedIndex == 0)
    }

    @Test func focusRightMovesOneColumn() {
        var s = stripOf([1, 2, 3])
        s.focus(1, in: laptopViewport)
        s.focusRight(in: laptopViewport)
        #expect(s.focusedWindow == 2)
    }

    @Test func focusRightClampsAtLastColumn() {
        var s = stripOf([1, 2])
        s.focusRight(in: laptopViewport)
        #expect(s.focusedIndex == 1)
    }

    @Test func focusWindowFocusesItsColumn() {
        var s = stripOf([1, 2, 3])
        let result = s.focus(1, in: laptopViewport)
        #expect(result)
        #expect(s.focusedIndex == 0)
    }

    @Test func focusAbsentWindowChangesNothing() {
        var s = stripOf([1, 2, 3])
        let before = s
        let result = s.focus(9, in: laptopViewport)
        #expect(!result)
        #expect(s == before)
    }
}

// MARK: Scrolling

@Suite struct StripScrollTests {
    @Test func firstTwoColumnsFitWithoutScrolling() {
        let s = stripOf([1, 2])
        #expect(near(s.viewOffset, 0))
    }

    @Test func thirdColumnScrollsExactlyTheMinimum() {
        // right edge 2136, W - g = 1424: o = 712 (= L - W as well).
        let s = stripOf([1, 2, 3])
        #expect(near(s.viewOffset, 712))
    }

    @Test func fourthColumnScrollsToItsMinimum() {
        let s = stripOf([1, 2, 3, 4])
        #expect(near(s.viewOffset, 1424))
    }

    @Test func focusingAlreadyVisibleColumnDoesNotScroll() {
        var s = stripOf([1, 2, 3])
        s.focusLeft(in: laptopViewport)
        #expect(near(s.viewOffset, 712))
    }

    @Test func focusingColumnLeftOfViewScrollsExactlyTheMinimum() {
        // Five columns, o = 2136 after the inserts. Window 2 sits at x = 728: o = 728 - 16 = 712.
        var s = stripOf([1, 2, 3, 4, 5])
        #expect(near(s.viewOffset, 2136))
        s.focus(2, in: laptopViewport)
        #expect(near(s.viewOffset, 712))
    }

    @Test func focusingColumnRightOfViewScrollsExactlyTheMinimum() {
        // From o = 712, window 4 sits at x = 2152 to 2848: o = 2848 - 1424 = 1424.
        var s = stripOf([1, 2, 3, 4, 5])
        s.focus(2, in: laptopViewport)
        s.focusRight(in: laptopViewport)
        s.focusRight(in: laptopViewport)
        #expect(near(s.viewOffset, 1424))
    }

    @Test func focusingFirstColumnScrollsBackToZero() {
        var s = stripOf([1, 2, 3])
        s.focus(1, in: laptopViewport)
        #expect(near(s.viewOffset, 0))
    }

    @Test func removingLastColumnSnapsViewBackWithNoEmptySpaceOnRight() {
        var s = stripOf([1, 2, 3, 4])
        #expect(near(s.viewOffset, 1424))
        _ = s.remove(4, in: laptopViewport)
        // L = 2152, W = 1440: max offset 712.
        #expect(near(s.viewOffset, 712))
    }

    @Test func removingDownToShortStripResetsOffsetToZero() {
        var s = stripOf([1, 2, 3])
        _ = s.remove(3, in: laptopViewport)
        // L = 1440 = W: nothing to scroll.
        #expect(near(s.viewOffset, 0))
    }

    @Test func shortStripKeepsOffsetZero() {
        let s = stripOf([1])
        #expect(near(s.viewOffset, 0))
    }

    @Test func fitAfterNarrowerViewportClampsOffsetAndKeepsFocusedVisible() {
        // W = 1000: column width 476, x = 16, 508, 1000, L = 1492, max offset 492.
        var s = stripOf([1, 2, 3])
        let narrow = Viewport(frame: CGRect(x: 0, y: 30, width: 1000, height: 870))
        s.fit(in: narrow)
        #expect(near(s.viewOffset, 492))
        #expect(s.focusedWindow == 3)
    }

    @Test func fitWithUnchangedViewportChangesNothing() {
        var s = stripOf([1, 2, 3])
        let before = s
        s.fit(in: laptopViewport)
        #expect(s == before)
    }
}

// MARK: Empty strip

@Suite struct StripEmptyTests {
    @Test func emptyStripHasNoFocus() {
        let s = Strip()
        #expect(s.columns.isEmpty)
        #expect(s.windows.isEmpty)
        #expect(s.focusedIndex == nil)
        #expect(s.focusedWindow == nil)
        #expect(s.viewOffset == 0)
    }

    @Test func focusCallsOnEmptyStripAreNoOps() {
        var s = Strip()
        s.focusLeft(in: laptopViewport)
        s.focusRight(in: laptopViewport)
        s.fit(in: laptopViewport)
        #expect(s == Strip())
    }

    @Test func focusWindowOnEmptyStripFails() {
        var s = Strip()
        let result = s.focus(1, in: laptopViewport)
        #expect(!result)
    }

    @Test func removeFromEmptyStripFails() {
        var s = Strip()
        let result = s.remove(1, in: laptopViewport)
        #expect(!result)
    }
}
