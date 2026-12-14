import Testing
import CoreGraphics
import IWMCore

private let old = CGRect(x: 100, y: 100, width: 400, height: 300)

private typealias ClassifyCase = (CGRect, DragKind)

private let noneCases: [ClassifyCase] = [
    (old, .none),
    (CGRect(x: 102, y: 98, width: 400, height: 300), .none),
    (CGRect(x: 101, y: 101, width: 401, height: 299), .none),
    (CGRect(x: 99, y: 100, width: 402, height: 301), .none),
]

private let singleEdgeCases: [ClassifyCase] = [
    (CGRect(x: 80, y: 100, width: 420, height: 300), .resize([.left])),
    (CGRect(x: 100, y: 100, width: 420, height: 300), .resize([.right])),
    (CGRect(x: 100, y: 80, width: 400, height: 320), .resize([.top])),
    (CGRect(x: 100, y: 100, width: 400, height: 320), .resize([.bottom])),
    (CGRect(x: 120, y: 100, width: 380, height: 300), .resize([.left])),
    (CGRect(x: 100, y: 100, width: 380, height: 300), .resize([.right])),
    (CGRect(x: 100, y: 120, width: 400, height: 280), .resize([.top])),
    (CGRect(x: 100, y: 100, width: 400, height: 280), .resize([.bottom])),
]

private let cornerCases: [ClassifyCase] = [
    (CGRect(x: 80, y: 100, width: 420, height: 320), .resize([.left, .bottom])),
    (CGRect(x: 100, y: 80, width: 420, height: 320), .resize([.right, .top])),
    (CGRect(x: 80, y: 80, width: 420, height: 320), .resize([.left, .top])),
    (CGRect(x: 100, y: 100, width: 420, height: 320), .resize([.right, .bottom])),
    (CGRect(x: 50, y: 100, width: 500, height: 300), .resize([.left, .right])),
]

private let moveCases: [ClassifyCase] = [
    (CGRect(x: 150, y: 130, width: 400, height: 300), .move),
    (CGRect(x: 100, y: 200, width: 400, height: 300), .move),
    (CGRect(x: 150, y: 130, width: 401, height: 299), .move),
    (CGRect(x: 103, y: 100, width: 400, height: 300), .move),
]

@Suite struct EdgeDragTests {
    @Test(arguments: noneCases)
    func noEdgeMovedBeyondTheToleranceIsNone(new: CGRect, expected: DragKind) {
        #expect(EdgeDrag.classify(old: old, new: new) == expected)
    }

    @Test(arguments: moveCases)
    func sameSizeWithMovedOriginIsAMove(new: CGRect, expected: DragKind) {
        #expect(EdgeDrag.classify(old: old, new: new) == expected)
    }

    @Test(arguments: singleEdgeCases)
    func oneMovedEdgeIsAResizeOfThatEdge(new: CGRect, expected: DragKind) {
        #expect(EdgeDrag.classify(old: old, new: new) == expected)
    }

    @Test(arguments: cornerCases)
    func twoMovedEdgesAreAResizeOfBoth(new: CGRect, expected: DragKind) {
        #expect(EdgeDrag.classify(old: old, new: new) == expected)
    }

    @Test func aChangeOfExactlyTheToleranceIsNotMoved() {
        let new = CGRect(x: 100, y: 100, width: 402, height: 300)
        #expect(EdgeDrag.classify(old: old, new: new) == .none)
    }

    @Test func aChangeJustOverTheToleranceIsMoved() {
        let new = CGRect(x: 100, y: 100, width: 402.5, height: 300)
        #expect(EdgeDrag.classify(old: old, new: new) == .resize([.right]))
    }

    @Test func theToleranceCanBeWidened() {
        let new = CGRect(x: 100, y: 100, width: 408, height: 300)
        #expect(EdgeDrag.classify(old: old, new: new, tolerance: 10) == .none)
    }

    @Test func theToleranceCanBeNarrowed() {
        let new = CGRect(x: 100, y: 100, width: 401, height: 300)
        #expect(EdgeDrag.classify(old: old, new: new, tolerance: 0.5) == .resize([.right]))
    }

    @Test func aReadBackShortOfItsSlotIsJudgedAgainstTheReadBackNotTheSlot() {
        // kitty sits 8 pt short of a slot with maxX 500; only its right edge then moves.
        let short = CGRect(x: 100, y: 100, width: 392, height: 300)
        let new = CGRect(x: 100, y: 100, width: 540, height: 300)
        #expect(EdgeDrag.classify(old: short, new: new) == .resize([.right]))
    }

    @Test func aReadBackShortOfItsSlotThatStaysPutIsNone() {
        let short = CGRect(x: 100, y: 100, width: 392, height: 300)
        #expect(EdgeDrag.classify(old: short, new: short) == .none)
    }

    @Test func edgesCombineAsAnOptionSet() {
        #expect(Edges([.left, .bottom]).contains(.left))
        #expect(!Edges([.left, .bottom]).contains(.top))
    }
}
