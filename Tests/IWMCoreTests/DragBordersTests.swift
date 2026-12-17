import Testing
import CoreGraphics
import IWMCore

private let box = CGRect(x: 10, y: 20, width: 300, height: 200)

@Suite struct DragBordersTests {
    @Test(arguments: [
        (BorderDragMode.hide, true, true),
        (.hide, false, true),
        (.neighbours, true, true),
        (.neighbours, false, false),
        (.follow, true, false),
        (.follow, false, false),
    ])
    func hidesFollowsTheMode(mode: BorderDragMode, isDragged: Bool, expected: Bool) {
        #expect(DragBorders.hides(mode: mode, isDragged: isDragged) == expected)
    }

    @Test func noKnownBoundsIsAChange() {
        #expect(DragBorders.isChange(bounds: box, known: nil))
    }

    @Test func identicalBoundsAreNotAChange() {
        #expect(!DragBorders.isChange(bounds: box, known: box))
    }

    @Test(arguments: [
        CGRect(x: 10.4, y: 20, width: 300, height: 200),
        CGRect(x: 10, y: 20.4, width: 300, height: 200),
        CGRect(x: 10, y: 20, width: 300.4, height: 200),
        CGRect(x: 10, y: 20, width: 300, height: 200.4),
        CGRect(x: 10.5, y: 20.5, width: 300.5, height: 200.5),
    ])
    func differencesWithinHalfAPointAreNotAChange(known: CGRect) {
        #expect(!DragBorders.isChange(bounds: box, known: known))
    }

    @Test(arguments: [
        CGRect(x: 10.6, y: 20, width: 300, height: 200),
        CGRect(x: 10, y: 19.4, width: 300, height: 200),
        CGRect(x: 10, y: 20, width: 301, height: 200),
        CGRect(x: 10, y: 20, width: 300, height: 198),
    ])
    func aDifferenceOverHalfAPointIsAChange(known: CGRect) {
        #expect(DragBorders.isChange(bounds: box, known: known))
    }
}
