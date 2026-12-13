import Testing
import CoreGraphics
@testable import IWMCore

@Suite struct StripAppendTests {
    @Test func appendAddsAColumnAtTheRightEnd() {
        var s = stripOf([1, 2, 3])
        let result = s.append(9, in: laptopViewport)
        #expect(result)
        #expect(s.windows == [1, 2, 3, 9])
    }

    @Test func appendedColumnHasTheDefaultWidth() {
        var s = strip(widths: [0.3, 0.8], focused: 0, offset: 0)
        s.append(9, in: laptopViewport)
        #expect(s.columns.map(\.width) == [0.3, 0.8, Column.defaultWidth])
        #expect(s.columns[2].windows == [9])
    }

    @Test(arguments: [0, 1, 2])
    func focusIndexIsUnchanged(focused: Int) {
        var s = strip(widths: [0.5, 0.5, 0.5], focused: focused, offset: 0)
        s.append(9, in: laptopViewport)
        #expect(s.focusedIndex == focused)
        #expect(s.focusedWindow == WindowID(UInt32(focused + 1)))
    }

    @Test func appendToAnEmptyStripFocusesTheNewWindow() {
        var s = Strip()
        let result = s.append(9, in: laptopViewport)
        #expect(result)
        #expect(s.windows == [9])
        #expect(s.focusedIndex == 0)
        #expect(s.focusedWindow == 9)
    }

    @Test func aStaleOffsetIsSettledSoTheFocusedColumnIsVisible() {
        var s = strip(widths: [0.5, 0.5, 0.5], focused: 0, offset: 500)
        s.append(9, in: laptopViewport)
        #expect(near(s.viewOffset, 0))
    }

    @Test func anOffsetPastTheEndIsClamped() {
        var s = strip(widths: [0.5, 0.5, 0.5], focused: 2, offset: 5000)
        s.append(9, in: laptopViewport)
        #expect(near(s.viewOffset, 1424))
    }

    @Test func aVisibleFocusedColumnKeepsItsOffset() {
        var s = strip(widths: [0.5, 0.5, 0.5], focused: 2, offset: 712)
        s.append(9, in: laptopViewport)
        #expect(near(s.viewOffset, 712))
    }

    @Test func aWindowAlreadyInTheStripIsAFalseNoOp() {
        var s = stripOf([1, 2])
        let before = s
        let result = s.append(1, in: laptopViewport)
        #expect(!result)
        #expect(s == before)
    }
}
