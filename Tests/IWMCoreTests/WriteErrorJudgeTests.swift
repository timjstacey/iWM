import Testing
import IWMCore

private let failure: Int32 = -25200
private let illegalArgument: Int32 = -25201
private let invalidUIElement: Int32 = -25202
private let cannotComplete: Int32 = -25204
private let attributeUnsupported: Int32 = -25205

// One failed write may be a blip; a second one on the same window means it
// cannot be positioned, so it floats.
@Suite struct WriteErrorJudgeTests {
    @Test func theFirstErrorRetries() {
        var judge = WriteErrorJudge()
        #expect(judge.judge(1, error: failure, isJudged: false) == .retry)
    }

    @Test(arguments: [failure, attributeUnsupported, illegalArgument])
    func aSecondErrorFloats(error: Int32) {
        var judge = WriteErrorJudge()
        #expect(judge.judge(1, error: error, isJudged: false) == .retry)
        #expect(judge.judge(1, error: error, isJudged: false) == .float)
    }

    @Test func aJudgedWindowIsAlwaysIgnored() {
        var judge = WriteErrorJudge()
        #expect(judge.judge(1, error: failure, isJudged: true) == .ignore)
        #expect(judge.judge(1, error: failure, isJudged: true) == .ignore)
        #expect(judge.judge(1, error: failure, isJudged: true) == .ignore)
    }

    @Test func aJudgedErrorDoesNotCountTowardAFloat() {
        var judge = WriteErrorJudge()
        #expect(judge.judge(1, error: failure, isJudged: true) == .ignore)
        #expect(judge.judge(1, error: failure, isJudged: false) == .retry)
    }

    @Test(arguments: [cannotComplete, invalidUIElement])
    func transientErrorsAreIgnoredAndDoNotCount(error: Int32) {
        var judge = WriteErrorJudge()
        #expect(judge.judge(1, error: error, isJudged: false) == .ignore)
        #expect(judge.judge(1, error: failure, isJudged: false) == .retry)
    }

    @Test func anIgnoredErrorBetweenTwoFailuresDoesNotResetTheCount() {
        var judge = WriteErrorJudge()
        #expect(judge.judge(1, error: failure, isJudged: false) == .retry)
        #expect(judge.judge(1, error: cannotComplete, isJudged: false) == .ignore)
        #expect(judge.judge(1, error: failure, isJudged: false) == .float)
    }

    @Test func countsArePerWindow() {
        var judge = WriteErrorJudge()
        #expect(judge.judge(1, error: failure, isJudged: false) == .retry)
        #expect(judge.judge(2, error: failure, isJudged: false) == .retry)
        #expect(judge.judge(1, error: failure, isJudged: false) == .float)
    }

    @Test func forgetResetsTheCount() {
        var judge = WriteErrorJudge()
        #expect(judge.judge(1, error: failure, isJudged: false) == .retry)
        judge.forget(1)
        #expect(judge.judge(1, error: failure, isJudged: false) == .retry)
    }

    @Test func forgetOnlyAffectsThatWindow() {
        var judge = WriteErrorJudge()
        #expect(judge.judge(1, error: failure, isJudged: false) == .retry)
        #expect(judge.judge(2, error: failure, isJudged: false) == .retry)
        judge.forget(2)
        #expect(judge.judge(1, error: failure, isJudged: false) == .float)
    }
}
