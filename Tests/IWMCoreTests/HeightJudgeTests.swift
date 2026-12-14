import Testing
import CoreGraphics
import IWMCore

private func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
    CGRect(x: x, y: y, width: w, height: h)
}

private let asked = rect(728, 48, 696, 410)
private let tall = rect(728, 48, 696, 600)

/// A judge holding a candidate for window 1: `tall` over `asked`.
private func judgeWithCandidate() -> HeightJudge {
    var judge = HeightJudge()
    _ = judge.judge(1, asked: asked, got: tall)
    return judge
}

@Suite struct HeightJudgeTests {
    @Test(arguments: [400.0, 410.0, 100.0, 426.0])
    func aHeightUnderOrWithinSlackOfTheAskFits(height: CGFloat) {
        var judge = HeightJudge()
        #expect(judge.judge(1, asked: asked, got: rect(728, 48, 696, height)) == .fits)
    }

    @Test func aHeightJustOverTheSlackRetries() {
        var judge = HeightJudge()
        #expect(judge.judge(1, asked: asked, got: rect(728, 48, 696, 427)) == .retry)
    }

    @Test func aSecondIdenticalOverAnswerToTheSameAskIsTheMinimum() {
        var judge = judgeWithCandidate()
        #expect(judge.judge(1, asked: asked, got: tall) == .minimum(600))
    }

    @Test func heightsWithinOnePointConfirmTheMinimumWithTheLatterHeight() {
        var judge = judgeWithCandidate()
        #expect(judge.judge(1, asked: asked, got: rect(728, 48, 696, 600.8)) == .minimum(600.8))
    }

    @Test func theCandidateIsClearedAfterConfirming() {
        var judge = judgeWithCandidate()
        _ = judge.judge(1, asked: asked, got: tall)
        #expect(judge.judge(1, asked: asked, got: tall) == .retry)
    }

    @Test func aSecondAnswerOverByADifferentHeightFitsAndClearsTheCandidate() {
        var judge = judgeWithCandidate()
        #expect(judge.judge(1, asked: asked, got: rect(728, 48, 696, 650)) == .fits)
        #expect(judge.judge(1, asked: asked, got: tall) == .retry)
    }

    @Test(arguments: [rect(728, 48, 696, 410), rect(728, 49, 696, 410), rect(727, 48, 697, 411)])
    func anAskWithinOnePointOnEveryEdgeIsTheSameAsk(sameAsk: CGRect) {
        var judge = judgeWithCandidate()
        #expect(judge.judge(1, asked: sameAsk, got: tall) == .minimum(600))
    }

    @Test(arguments: [rect(730, 48, 696, 410), rect(728, 50, 696, 410), rect(728, 48, 700, 410), rect(728, 48, 696, 380)])
    func aDifferentAskRetriesAndBecomesTheCandidate(otherAsk: CGRect) {
        var judge = judgeWithCandidate()
        let got = rect(otherAsk.minX, otherAsk.minY, otherAsk.width, 600)
        #expect(judge.judge(1, asked: otherAsk, got: got) == .retry)
        #expect(judge.judge(1, asked: otherAsk, got: got) == .minimum(600))
    }

    @Test(arguments: [rect(740, 48, 696, 600), rect(728, 60, 696, 600)])
    func anOriginOffTargetFits(got: CGRect) {
        var judge = HeightJudge()
        #expect(judge.judge(1, asked: asked, got: got) == .fits)
    }

    @Test func anOriginOffTargetDropsTheCandidate() {
        var judge = judgeWithCandidate()
        _ = judge.judge(1, asked: asked, got: rect(740, 48, 696, 600))
        #expect(judge.judge(1, asked: asked, got: tall) == .retry)
    }

    @Test func aFittingAnswerDropsTheCandidate() {
        var judge = judgeWithCandidate()
        _ = judge.judge(1, asked: asked, got: rect(728, 48, 696, 400))
        #expect(judge.judge(1, asked: asked, got: tall) == .retry)
    }

    @Test func forgetDropsTheCandidate() {
        var judge = judgeWithCandidate()
        judge.forget(1)
        #expect(judge.judge(1, asked: asked, got: tall) == .retry)
    }

    @Test func candidatesArePerWindow() {
        var judge = judgeWithCandidate()
        #expect(judge.judge(2, asked: asked, got: tall) == .retry)
        #expect(judge.judge(1, asked: asked, got: tall) == .minimum(600))
    }

    @Test func forgettingAnotherWindowKeepsTheCandidate() {
        var judge = judgeWithCandidate()
        judge.forget(2)
        #expect(judge.judge(1, asked: asked, got: tall) == .minimum(600))
    }

    @Test func aCustomSlackMovesTheFitLimit() {
        var judge = HeightJudge(slack: 50)
        #expect(judge.judge(1, asked: asked, got: rect(728, 48, 696, 455)) == .fits)
        #expect(judge.judge(1, asked: asked, got: rect(728, 48, 696, 461)) == .retry)
    }
}
