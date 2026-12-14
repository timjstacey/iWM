import Testing
import CoreGraphics
import IWMCore

private func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
    CGRect(x: x, y: y, width: w, height: h)
}

// A single read-back cannot tell a minimum from a late or partly applied resize.
// A second identical answer to the same ask confirms it.
@Suite struct WidthJudgeTests {
    private let asked = rect(16, 46, 459, 868)

    private func gotWidth(_ w: CGFloat) -> CGRect { rect(16, 46, w, 868) }

    @Test func aFrameTheAppTookIsAHit() {
        var judge = WidthJudge()
        #expect(judge.judge(1, asked: asked, got: asked) == .hit)
    }

    @Test func aShrinkThatStoppedWiderRetriesThenConfirmsTheMinimum() {
        var judge = WidthJudge()
        #expect(judge.judge(1, asked: asked, got: gotWidth(500)) == .retry)
        #expect(judge.judge(1, asked: asked, got: gotWidth(500)) == .minimum(500))
    }

    @Test func aWindowAlreadyAtItsMinimumRetriesThenConfirmsIt() {
        var judge = WidthJudge()
        #expect(judge.judge(1, asked: asked, got: gotWidth(500)) == .retry)
        #expect(judge.judge(1, asked: asked, got: gotWidth(500)) == .minimum(500))
    }

    @Test func aLateAppliedSizeRetriesThenHits() {
        var judge = WidthJudge()
        #expect(judge.judge(1, asked: asked, got: gotWidth(940)) == .retry)
        #expect(judge.judge(1, asked: asked, got: asked) == .hit)
    }

    @Test func aHitClearsTheCandidateSoTheNextMissStartsAgain() {
        var judge = WidthJudge()
        _ = judge.judge(1, asked: asked, got: gotWidth(940))
        _ = judge.judge(1, asked: asked, got: asked)
        #expect(judge.judge(1, asked: asked, got: gotWidth(940)) == .retry)
    }

    @Test func aMinimumClearsTheCandidateSoTheNextMissStartsAgain() {
        var judge = WidthJudge()
        _ = judge.judge(1, asked: asked, got: gotWidth(500))
        _ = judge.judge(1, asked: asked, got: gotWidth(500))
        #expect(judge.judge(1, asked: asked, got: gotWidth(500)) == .retry)
    }

    @Test func anOscillatingWidthMissesOnceThenStartsAgain() {
        var judge = WidthJudge()
        #expect(judge.judge(1, asked: asked, got: gotWidth(940)) == .retry)
        #expect(judge.judge(1, asked: asked, got: gotWidth(700)) == .miss)
        #expect(judge.judge(1, asked: asked, got: gotWidth(940)) == .retry)
    }

    @Test func aTooWideGrowRetriesThenConfirmsTheWidth() {
        var judge = WidthJudge()
        let wide = rect(16, 46, 1408, 868)
        let got = rect(16, 46, 1460, 868)
        #expect(judge.judge(1, asked: wide, got: got) == .retry)
        #expect(judge.judge(1, asked: wide, got: got) == .minimum(1460))
    }

    @Test func aWidthMissForADifferentAskRetriesInsteadOfMissing() {
        var judge = WidthJudge()
        _ = judge.judge(1, asked: asked, got: gotWidth(500))
        #expect(judge.judge(1, asked: rect(16, 46, 700, 868), got: rect(16, 46, 900, 868)) == .retry)
    }

    @Test func theNextIdenticalAnswerToTheNewAskConfirmsTheMinimum() {
        var judge = WidthJudge()
        let other = rect(16, 46, 700, 868)
        _ = judge.judge(1, asked: asked, got: gotWidth(500))
        _ = judge.judge(1, asked: other, got: rect(16, 46, 900, 868))
        #expect(judge.judge(1, asked: other, got: rect(16, 46, 900, 868)) == .minimum(900))
    }

    @Test func anAskDifferingOnlyByOriginIsADifferentAsk() {
        var judge = WidthJudge()
        let moved = rect(20, 46, 459, 868)
        _ = judge.judge(1, asked: asked, got: gotWidth(500))
        #expect(judge.judge(1, asked: moved, got: rect(20, 46, 500, 868)) == .retry)
    }

    @Test func anAskWithinOnePointOnEveryEdgeIsTheSameAsk() {
        var judge = WidthJudge()
        _ = judge.judge(1, asked: asked, got: gotWidth(500))
        let nudged = rect(17, 47, 459, 868)
        #expect(judge.judge(1, asked: nudged, got: rect(17, 47, 500, 868)) == .minimum(500))
    }

    @Test func aWidthDifferingFromTheCandidateByMoreThanOnePointIsAMiss() {
        var judge = WidthJudge()
        _ = judge.judge(1, asked: asked, got: gotWidth(500))
        #expect(judge.judge(1, asked: asked, got: gotWidth(503)) == .miss)
    }

    @Test func anOriginMissIsAMiss() {
        var judge = WidthJudge()
        #expect(judge.judge(1, asked: asked, got: rect(60, 46, 500, 868)) == .miss)
    }

    @Test func anOriginMissClearsAStoredCandidate() {
        var judge = WidthJudge()
        _ = judge.judge(1, asked: asked, got: gotWidth(940))
        _ = judge.judge(1, asked: asked, got: rect(60, 46, 940, 868))
        #expect(judge.judge(1, asked: asked, got: gotWidth(940)) == .retry)
    }

    // Height is ignored: only the origin and the width decide (changed from "a height miss is a miss").
    @Test func aWidthOverTheAskWithAWayOffHeightIsStillAWidthCandidate() {
        var judge = WidthJudge()
        #expect(judge.judge(1, asked: asked, got: rect(16, 46, 500, 700)) == .retry)
    }

    @Test func candidatesArePerWindow() {
        var judge = WidthJudge()
        _ = judge.judge(1, asked: asked, got: gotWidth(500))
        #expect(judge.judge(2, asked: asked, got: gotWidth(500)) == .retry)
    }

    @Test func forgetDropsTheCandidate() {
        var judge = WidthJudge()
        _ = judge.judge(1, asked: asked, got: gotWidth(500))
        judge.forget(1)
        #expect(judge.judge(1, asked: asked, got: gotWidth(500)) == .retry)
    }

    // A width up to `slack` over the ask still fits inside the column plus the gap: it is a hit.
    private let wide = rect(16, 46, 696, 868)

    private func wideGot(_ w: CGFloat) -> CGRect { rect(16, 46, w, 868) }

    @Test func aWidthRoundedUpWithinTheSlackIsAHitEveryTime() {
        var judge = WidthJudge()
        #expect(judge.judge(1, asked: wide, got: wideGot(700)) == .hit)
        #expect(judge.judge(1, asked: wide, got: wideGot(700)) == .hit)
    }

    @Test func aWidthExactlyTheSlackOverIsAHit() {
        var judge = WidthJudge()
        #expect(judge.judge(1, asked: wide, got: wideGot(712)) == .hit)
    }

    @Test func aWidthOnePointPastTheSlackRetriesThenConfirmsTheMinimum() {
        var judge = WidthJudge()
        #expect(judge.judge(1, asked: wide, got: wideGot(713)) == .retry)
        #expect(judge.judge(1, asked: wide, got: wideGot(713)) == .minimum(713))
    }

    @Test func aSlackOfZeroKeepsTheOldBehaviour() {
        var judge = WidthJudge(slack: 0)
        #expect(judge.judge(1, asked: wide, got: wideGot(700)) == .retry)
    }

    @Test func aSlackHitClearsAStoredCandidate() {
        var judge = WidthJudge()
        _ = judge.judge(1, asked: wide, got: wideGot(713))
        _ = judge.judge(1, asked: wide, got: wideGot(700))
        #expect(judge.judge(1, asked: wide, got: wideGot(713)) == .retry)
    }
}
