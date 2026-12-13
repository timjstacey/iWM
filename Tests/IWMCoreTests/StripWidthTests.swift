import Testing
import CoreGraphics
@testable import IWMCore

// Laptop viewport: w = 1440, g = 16. Width of fraction f is f * 1424 - 16:
// 1/2 -> 696, 1 -> 1408 (= w - 2g). A column is only ever half or full width;
// half-steps scroll by 712 (= half width + gap).
private let halfStep: CGFloat = 712

@Suite struct ColumnWidthFieldsTests {
    @Test func aNewColumnHasNoMinimum() {
        let c = Column(windows: [1])
        #expect(c.minimumWidth == 0)
    }
}

@Suite struct StripMinimumWidthTests {
    @Test func aMinimumThatFitsTheHalfWidthLeavesTheHalfWidth() {
        let s = strip(columns: [column(1, minimum: 500)], focused: 0, offset: 0)
        #expect(near(s.columnWidth(at: 0, in: laptopViewport), 696))
    }

    @Test func aMinimumNarrowerThanTheFractionChangesNothing() {
        let s = strip(columns: [column(1, minimum: 300)], focused: 0, offset: 0)
        #expect(near(s.columnWidth(at: 0, in: laptopViewport), 696))
    }

    @Test func aMinimumJustAtTheHalfWidthLeavesTheHalfWidth() {
        let s = strip(columns: [column(1, minimum: 696)], focused: 0, offset: 0)
        #expect(near(s.columnWidth(at: 0, in: laptopViewport), 696))
    }

    @Test func aMinimumWiderThanTheHalfWidthMakesTheColumnFullWidth() {
        let s = strip(columns: [column(1, minimum: 740)], focused: 0, offset: 0)
        #expect(near(s.columnWidth(at: 0, in: laptopViewport), 1408))
    }

    @Test func aMinimumWiderThanTheViewportCapsAtWidthMinusTwoGaps() {
        let s = strip(columns: [column(1, minimum: 5000)], focused: 0, offset: 0)
        #expect(near(s.columnWidth(at: 0, in: laptopViewport), 1408))
    }

    @Test func aWiderColumnShiftsTheColumnsRightOfIt() {
        let s = strip(columns: [column(1, minimum: 740), column(2)], focused: 0, offset: 0)
        // 16 + 1408 + 16
        #expect(near(s.columnX(at: 1, in: laptopViewport), 1440))
    }

    @Test func setMinimumWidthWidensTheWindowsColumnAndScrollsTheFocusedOneIntoView() {
        var s = stripOf([1, 2])
        let result = s.setMinimumWidth(800, for: 1, in: laptopViewport)
        #expect(result)
        #expect(s.columns[0].minimumWidth == 800)
        // column 0 is 1408 wide; column 1 at x = 1440, right edge 2136; offset = 2136 - (1440 - 16)
        #expect(near(s.viewOffset, 712))
        #expect(invariantsHold(s))
    }

    @Test func setMinimumWidthOnAnAbsentWindowIsAFalseNoOp() {
        var s = stripOf([1, 2])
        let before = s
        let result = s.setMinimumWidth(800, for: 9, in: laptopViewport)
        #expect(!result)
        #expect(s == before)
    }

    @Test func insertWithAMinimumWidthSetsItOnTheNewColumn() {
        var s = stripOf([1])
        s.insert(2, in: laptopViewport, minimumWidth: 800)
        #expect(s.columns.map(\.minimumWidth) == [0, 800])
        #expect(near(s.columnWidth(at: 1, in: laptopViewport), 1408))
        #expect(invariantsHold(s))
    }

    @Test func appendWithAMinimumWidthSetsItOnTheNewColumn() {
        var s = stripOf([1])
        s.append(2, in: laptopViewport, minimumWidth: 800)
        #expect(s.columns.map(\.minimumWidth) == [0, 800])
        #expect(invariantsHold(s))
    }

    @Test func insertAndAppendDefaultToNoMinimum() {
        var s = stripOf([1])
        s.append(2, in: laptopViewport)
        #expect(s.columns.map(\.minimumWidth) == [0, 0])
    }
}

@Suite struct StripToggleMaximizeTests {
    @Test func maximisingFillsTheViewport() {
        var s = strip(columns: [column(1), column(2)], focused: 0, offset: 0)
        s.toggleMaximize(in: laptopViewport)
        #expect(s.columns[0].width == 1)
        #expect(near(s.columnWidth(at: 0, in: laptopViewport), 1408))
        #expect(invariantsHold(s))
    }

    @Test func maximisingScrollsTheFocusedColumnIntoView() {
        var s = strip(columns: [column(1), column(2)], focused: 1, offset: 0)
        s.toggleMaximize(in: laptopViewport)
        // column 1 at x = 728, right edge 2136; offset = 2136 - 1424
        #expect(near(s.viewOffset, 712))
        #expect(invariantsHold(s))
    }

    @Test func togglingAHalfColumnGoesToFullAndBackToHalf() {
        var s = strip(columns: [column(1), column(2)], focused: 0, offset: 0)
        s.toggleMaximize(in: laptopViewport)
        s.toggleMaximize(in: laptopViewport)
        #expect(s.columns[0].width == 0.5)
        #expect(invariantsHold(s))
    }

    @Test(arguments: [0.4, 1.0 / 3.0, 0.9])
    func anyWidthOtherThanFullGoesToFull(fraction: Double) {
        var s = strip(columns: [column(1, width: fraction), column(2)], focused: 0, offset: 0)
        s.toggleMaximize(in: laptopViewport)
        #expect(s.columns[0].width == 1)
    }

    @Test func aFullColumnGoesToHalf() {
        var s = strip(columns: [column(1, width: 1), column(2)], focused: 0, offset: 0)
        s.toggleMaximize(in: laptopViewport)
        #expect(s.columns[0].width == 0.5)
    }

    @Test func maximisingAnEmptyStripIsANoOp() {
        var s = Strip()
        s.toggleMaximize(in: laptopViewport)
        #expect(s == Strip())
    }
}

@Suite struct StripReplaceKeepsWidthsTests {
    @Test func replaceKeepsWidthAndMinimum() {
        var s = strip(columns: [column(1, width: 1, minimum: 500), column(2)], focused: 0, offset: 0)
        s.replace(1, with: 9, in: laptopViewport)
        #expect(s.columns[0].windows == [9])
        #expect(s.columns[0].width == 1)
        #expect(s.columns[0].minimumWidth == 500)
    }
}

// Pairs of halves and full columns: every scroll can land on whole columns.
private let widthPattern: [Double] = [0.5, 0.5, 1, 0.5, 0.5, 1]

private func patternStrip(focused: Int = 0) -> Strip {
    var s = strip(columns: widthPattern.enumerated().map { column(UInt32($0.offset + 1), width: $0.element) },
                  focused: 0, offset: 0)
    for _ in 0..<focused { s.focusRight(in: laptopViewport) }
    return s
}

/// The strip after each step of focusing left to right, then back right to left.
private func focusWalk() -> [Strip] {
    var s = patternStrip()
    var states = [s]
    for _ in 1..<widthPattern.count { s.focusRight(in: laptopViewport); states.append(s) }
    for _ in 1..<widthPattern.count { s.focusLeft(in: laptopViewport); states.append(s) }
    return states
}

private func isHalfStepMultiple(_ offset: CGFloat) -> Bool {
    let remainder = offset.truncatingRemainder(dividingBy: halfStep)
    return remainder < 0.001 || halfStep - remainder < 0.001
}

/// Shown widths plus the gaps between them.
private func shownSpan(_ s: Strip) -> CGFloat {
    let shown = Solver.solve(s, in: laptopViewport).frames.values
    return shown.reduce(0) { $0 + $1.width } + CGFloat(max(shown.count - 1, 0)) * laptopViewport.gap
}

private func toggledEach() -> [Strip] {
    widthPattern.indices.map { index in
        var s = patternStrip(focused: index)
        s.toggleMaximize(in: laptopViewport)
        return s
    }
}

@Suite struct StripWholeColumnScrollTests {
    @Test func focusWalkLeavesTheOffsetAMultipleOfHalfAStep() {
        #expect(focusWalk().allSatisfy { isHalfStepMultiple($0.viewOffset) })
    }

    @Test func focusWalkShowsColumnsThatFillTheViewport() {
        #expect(focusWalk().map(shownSpan).allSatisfy { near($0, 1408) })
    }

    @Test func toggleMaximizeLeavesTheOffsetAMultipleOfHalfAStep() {
        #expect(toggledEach().allSatisfy { isHalfStepMultiple($0.viewOffset) })
    }

    @Test func toggleMaximizeShowsColumnsThatFillTheViewport() {
        #expect(toggledEach().map(shownSpan).allSatisfy { near($0, 1408) })
    }
}

private func halves(_ count: UInt32) -> [Column] {
    (1...count).map { column($0) }
}

private func shownColumns(_ s: Strip) -> [Int] {
    let w = laptopViewport.frame.width
    return s.columns.indices.filter { index in
        let left = s.columnX(at: index, in: laptopViewport) - s.viewOffset
        return left >= 0 && left + s.columnWidth(at: index, in: laptopViewport) <= w
    }
}

@Suite struct StripUnmaximizeTests {
    @Test func backFromFullReturnsToTheRightSlotView() {
        var s = strip(columns: halves(5), focused: 2, offset: 712)
        s.toggleMaximize(in: laptopViewport)
        #expect(near(s.viewOffset, 1424))
        s.toggleMaximize(in: laptopViewport)
        #expect(near(s.viewOffset, 712))
        #expect(shownColumns(s) == [1, 2])
        #expect(invariantsHold(s))
    }

    @Test func backFromFullReturnsToTheLeftSlotView() {
        var s = strip(columns: halves(5), focused: 2, offset: 1424)
        s.toggleMaximize(in: laptopViewport)
        s.toggleMaximize(in: laptopViewport)
        #expect(near(s.viewOffset, 1424))
        #expect(shownColumns(s) == [2, 3])
    }

    @Test func theMemorySurvivesFocusMoves() {
        var s = strip(columns: halves(5), focused: 2, offset: 712)
        s.toggleMaximize(in: laptopViewport)
        s.focusLeft(in: laptopViewport)
        s.focusRight(in: laptopViewport)
        s.toggleMaximize(in: laptopViewport)
        #expect(near(s.viewOffset, 712))
        #expect(invariantsHold(s))
    }

    @Test func aLaterMaximiseRestoresItsOwnView() {
        // Column 0 full; column 2 then sits at the right slot (offset 1424) and maximising it
        // scrolls to 2136.
        var s = strip(columns: halves(6), focused: 0, offset: 0)
        s.toggleMaximize(in: laptopViewport)
        s.focusRight(in: laptopViewport)
        s.focusRight(in: laptopViewport)
        #expect(near(s.viewOffset, 1424))
        s.toggleMaximize(in: laptopViewport)
        #expect(near(s.viewOffset, 2136))
        s.toggleMaximize(in: laptopViewport)
        #expect(near(s.viewOffset, 1424))
        #expect(invariantsHold(s))
    }

    @Test func anEarlierMaximisedWindowUnmaximisesAsBeforeOnceReplaced() {
        var s = strip(columns: halves(6), focused: 0, offset: 0)
        s.toggleMaximize(in: laptopViewport)
        s.focusRight(in: laptopViewport)
        s.focusRight(in: laptopViewport)
        s.toggleMaximize(in: laptopViewport)
        s.toggleMaximize(in: laptopViewport)
        s.focusLeft(in: laptopViewport)
        s.focusLeft(in: laptopViewport)
        s.toggleMaximize(in: laptopViewport)
        #expect(s.columns[0].width == 0.5)
        #expect(near(s.viewOffset, 0))
        #expect(invariantsHold(s))
    }

    @Test func removingTheRememberedWindowDropsTheMemory() {
        var s = strip(columns: halves(5), focused: 2, offset: 712)
        s.toggleMaximize(in: laptopViewport)
        s.remove(3, in: laptopViewport)
        var control = strip(columns: s.columns, focused: s.focusedIndex ?? 0, offset: s.viewOffset)
        s.toggleMaximize(in: laptopViewport)
        s.toggleMaximize(in: laptopViewport)
        control.toggleMaximize(in: laptopViewport)
        control.toggleMaximize(in: laptopViewport)
        #expect(near(s.viewOffset, control.viewOffset))
        #expect(invariantsHold(s))
    }

    @Test func aRememberedOffsetThatWouldHideTheColumnIsSettled() {
        var s = strip(columns: halves(5), focused: 2, offset: 712)
        s.toggleMaximize(in: laptopViewport)
        // Window 2's column becomes full, pushing column 2 right of the remembered view.
        s.setMinimumWidth(1000, for: 2, in: laptopViewport)
        s.toggleMaximize(in: laptopViewport)
        #expect(near(s.viewOffset, 2136))
        #expect(invariantsHold(s))
    }
}
