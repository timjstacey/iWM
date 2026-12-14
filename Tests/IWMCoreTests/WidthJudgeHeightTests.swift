import Testing
import CoreGraphics
import IWMCore

private func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
    CGRect(x: x, y: y, width: w, height: h)
}

// A height miss never decides: the origin and the width do.
@Suite struct WidthJudgeHeightTests {
    private let asked = rect(16, 46, 459, 868)

    @Test(arguments: [800.0, 700.0, 300.0, 1200.0, 868.5])
    func anExactOriginAndWidthIsAHitWhateverTheHeight(height: CGFloat) {
        var judge = WidthJudge()
        #expect(judge.judge(1, asked: asked, got: rect(16, 46, 459, height)) == .hit)
    }

    @Test func aWidthWithinTheSlackIsAHitWhateverTheHeight() {
        var judge = WidthJudge()
        #expect(judge.judge(1, asked: asked, got: rect(16, 46, 475, 400)) == .hit)
    }

    @Test func aWidthOverTheSlackWithAWayOffHeightRetriesThenConfirmsTheMinimum() {
        var judge = WidthJudge()
        let got = rect(16, 46, 600, 300)
        #expect(judge.judge(1, asked: asked, got: got) == .retry)
        #expect(judge.judge(1, asked: asked, got: got) == .minimum(600))
    }

    @Test(arguments: [(18.0, 46.0), (16.0, 48.0), (14.0, 46.0), (16.0, 44.0)])
    func anOriginOffByMoreThanOnePointIsAMissWhateverTheHeight(origin: (CGFloat, CGFloat)) {
        var judge = WidthJudge()
        #expect(judge.judge(1, asked: asked, got: rect(origin.0, origin.1, 459, 300)) == .miss)
    }

    @Test func aWidthMoreThanThirtyTwoUnderTheAskIsAMiss() {
        var judge = WidthJudge()
        #expect(judge.judge(1, asked: asked, got: rect(16, 46, 400, 868)) == .miss)
    }
}
