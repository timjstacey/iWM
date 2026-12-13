import Testing
import CoreGraphics
@testable import IWMCore

@Suite struct StripReplaceTests {
    @Test func newWindowTakesTheOldWindowsPlace() {
        var s = stripOf([1, 2, 3])
        let result = s.replace(2, with: 9, in: laptopViewport)
        #expect(result)
        #expect(s.windows == [1, 9, 3])
    }

    @Test func newWindowKeepsTheColumnWidth() {
        var s = strip(widths: [0.5, 0.3, 0.5], focused: 1, offset: 0)
        s.replace(2, with: 9, in: laptopViewport)
        #expect(s.columns.map(\.width) == [0.5, 0.3, 0.5])
        #expect(s.columns[1].windows == [9])
    }

    @Test func focusIndexIsUnchangedWhenAnotherColumnIsReplaced() {
        var s = stripOf([1, 2, 3])
        s.replace(1, with: 9, in: laptopViewport)
        #expect(s.focusedIndex == 2)
        #expect(s.focusedWindow == 3)
    }

    @Test func replacingTheFocusedWindowFocusesTheNewOne() {
        var s = stripOf([1, 2, 3])
        s.replace(3, with: 9, in: laptopViewport)
        #expect(s.focusedIndex == 2)
        #expect(s.focusedWindow == 9)
    }

    @Test func viewOffsetIsSettledAgain() {
        var s = strip(widths: [0.5, 0.5, 0.5], focused: 0, offset: 500)
        s.replace(1, with: 9, in: laptopViewport)
        #expect(near(s.viewOffset, 0))
    }

    @Test func absentOldWindowIsAFalseNoOp() {
        var s = stripOf([1, 2])
        let before = s
        let result = s.replace(7, with: 9, in: laptopViewport)
        #expect(!result)
        #expect(s == before)
    }

    @Test(arguments: [(1, 2), (1, 1)] as [(UInt32, UInt32)])
    func newWindowAlreadyInTheStripIsAFalseNoOp(old: UInt32, new: UInt32) {
        var s = stripOf([1, 2])
        let before = s
        let result = s.replace(WindowID(old), with: WindowID(new), in: laptopViewport)
        #expect(!result)
        #expect(s == before)
    }
}
