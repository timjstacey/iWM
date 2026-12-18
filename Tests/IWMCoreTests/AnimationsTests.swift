import Testing
import CoreGraphics
@testable import IWMCore

@Suite struct AnimationsTests {
    private let from = CGRect(x: 0, y: 0, width: 400, height: 300)
    private let to = CGRect(x: 100, y: 50, width: 200, height: 500)
    private let other = CGRect(x: 300, y: 300, width: 100, height: 100)

    private func make() -> Animations {
        Animations(config: AnimationConfig(enabled: true, durationMs: 100))
    }

    private func eased(_ progress: Double, _ a: CGRect? = nil, _ b: CGRect? = nil) -> CGRect {
        Tween.frame(from: a ?? from, to: b ?? to, progress: progress)
    }

    /// Ticks at `time`, submits the steps and reports them back as finished at `time`.
    private func tickAndFinish(_ animations: inout Animations, at time: Double) -> [WindowOp] {
        let steps = animations.tick(at: time).steps
        animations.submitted(steps, at: time)
        for case .setFrame(let wid, _) in steps { animations.finished(wid, at: time) }
        return steps
    }

    /// Window 3 awaits its final; windows 1 and 2 are moving. Time is 0.1.
    private func mixed() -> Animations {
        var animations = make()
        animations.start(3, from: from, to: to, at: 0)
        animations.start(1, from: from, to: to, at: 0.05)
        animations.start(2, from: from, to: to, at: 0.05)
        _ = animations.tick(at: 0.1)
        return animations
    }

    @Test func tickAtStartGivesNoStep() {
        var animations = make()
        animations.start(1, from: from, to: to, at: 0)
        let result = animations.tick(at: 0)
        #expect(result.steps.isEmpty)
        #expect(result.finals.isEmpty)
    }

    @Test func tickMidWayGivesOneEasedStep() {
        var animations = make()
        animations.start(1, from: from, to: to, at: 0)
        let result = animations.tick(at: 0.05)
        #expect(result.steps == [.setFrame(1, eased(0.5))])
        #expect(result.finals.isEmpty)
    }

    @Test(arguments: [0.1, 0.2])
    func tickAtOrAfterDurationGivesFinalOnly(time: Double) {
        var animations = make()
        animations.start(1, from: from, to: to, at: 0)
        let result = animations.tick(at: time)
        #expect(result.steps.isEmpty)
        #expect(result.finals == [.setFrame(1, to)])
    }

    @Test func staysActiveUntilFinalFinished() {
        var animations = make()
        animations.start(1, from: from, to: to, at: 0)
        #expect(animations.isActive)
        _ = animations.tick(at: 0.1)
        #expect(animations.isActive)
        animations.finalFinished(1, at: 0.11)
        #expect(!animations.isActive)
    }

    @Test func noStepWhileWriteInFlight() {
        var animations = make()
        animations.start(1, from: from, to: to, at: 0)
        animations.submitted(animations.tick(at: 0.03).steps, at: 0.03)
        #expect(animations.tick(at: 0.06).steps.isEmpty)
    }

    @Test func newestFrameAfterWriteFinished() {
        var animations = make()
        animations.start(1, from: from, to: to, at: 0)
        animations.submitted(animations.tick(at: 0.03).steps, at: 0.03)
        animations.finished(1, at: 0.04)
        #expect(animations.tick(at: 0.06).steps == [.setFrame(1, eased(0.6))])
    }

    @Test func backpressureOnlyHoldsTheWindowInFlight() {
        var animations = make()
        animations.start(1, from: from, to: to, at: 0)
        animations.start(2, from: from, to: to, at: 0)
        animations.submitted([.setFrame(1, eased(0.3))], at: 0.03)
        #expect(animations.tick(at: 0.06).steps == [.setFrame(2, eased(0.6))])
    }

    @Test func noStepWhenFrameUnchangedSinceLastSent() {
        var animations = make()
        animations.start(1, from: from, to: to, at: 0)
        _ = tickAndFinish(&animations, at: 0.05)
        #expect(animations.tick(at: 0.05).steps.isEmpty)
    }

    @Test func retargetStartsFromLastFrameSent() {
        var animations = make()
        animations.start(1, from: from, to: to, at: 0)
        _ = tickAndFinish(&animations, at: 0.05)
        animations.start(1, from: from, to: other, at: 0.06)
        #expect(animations.current(1) == eased(0.5))
        #expect(animations.tick(at: 0.11).steps == [.setFrame(1, eased(0.5, eased(0.5), other))])
    }

    @Test func retargetRestartsTheDuration() {
        var animations = make()
        animations.start(1, from: from, to: to, at: 0)
        _ = tickAndFinish(&animations, at: 0.05)
        animations.start(1, from: from, to: other, at: 0.06)
        #expect(animations.tick(at: 0.15).finals.isEmpty)
        #expect(animations.tick(at: 0.16).finals == [.setFrame(1, other)])
    }

    @Test func retargetBeforeAnyWriteStartsFromWhereItIsByNow() {
        var animations = make()
        animations.start(1, from: from, to: to, at: 0)
        animations.start(1, from: from, to: other, at: 0.05)
        let steps = animations.tick(at: 0.1).steps
        #expect(steps == [.setFrame(1, eased(0.5, eased(0.5), other))])
    }

    @Test func currentIsAwaitedFinalFrame() {
        var animations = make()
        animations.start(1, from: from, to: to, at: 0)
        _ = animations.tick(at: 0.1)
        #expect(animations.current(1) == to)
    }

    @Test func retargetWhileFinalAwaitedStartsFromFinal() {
        var animations = make()
        animations.start(1, from: from, to: to, at: 0)
        _ = animations.tick(at: 0.1)
        animations.start(1, from: from, to: other, at: 0.11)
        #expect(animations.current(1) == to)
        #expect(animations.tick(at: 0.16).steps == [.setFrame(1, eased(0.5, to, other))])
    }

    @Test func currentIsNilForUnknownWindow() {
        #expect(make().current(9) == nil)
    }

    @Test func cancelStopsOneWindow() {
        var animations = make()
        animations.start(1, from: from, to: to, at: 0)
        animations.start(2, from: from, to: to, at: 0)
        animations.cancel(1)
        #expect(animations.animating == [2])
        #expect(animations.tick(at: 0.1).finals == [.setFrame(2, to)])
    }

    @Test func cancelExceptDropsMovingOthersAndKeepsAwaitedFinals() {
        var animations = mixed()
        animations.cancel(except: [1])
        #expect(animations.animating == [1])
        #expect(animations.awaitsFinal(3))
    }

    @Test func cancelAllReturnsMovingAndAwaitedWindowsAndClears() {
        var animations = mixed()
        #expect(animations.cancelAll() == [1, 2, 3])
        #expect(!animations.isActive)
        #expect(animations.animating.isEmpty)
        #expect(!animations.awaitsFinal(3))
    }

    @Test func cancelAllOfNothingReturnsNothing() {
        var animations = make()
        #expect(animations.cancelAll().isEmpty)
    }

    @Test func finishAllReturnsTargetsAndAwaitsThem() {
        var animations = make()
        animations.start(2, from: from, to: other, at: 0)
        animations.start(1, from: from, to: to, at: 0)
        #expect(animations.finishAll(at: 0.02) == [.setFrame(1, to), .setFrame(2, other)])
        #expect(!animations.isAnimating(1))
        #expect(animations.awaitsFinal(1))
        #expect(animations.awaitsFinal(2))
        #expect(animations.isActive)
    }

    @Test func overdueFinalIsDroppedOnNextTick() {
        var animations = make()
        animations.start(1, from: from, to: to, at: 0)
        _ = animations.finishAll(at: 0)
        _ = animations.tick(at: 1.01)
        #expect(!animations.awaitsFinal(1))
        #expect(!animations.isActive)
    }

    @Test func finalJustBeforeDeadlineIsKept() {
        var animations = make()
        animations.start(1, from: from, to: to, at: 0)
        _ = animations.finishAll(at: 0)
        _ = animations.tick(at: Animations.finalDeadline - 0.01)
        #expect(animations.awaitsFinal(1))
    }

    @Test func summaryCountsTimedOutFinals() throws {
        var animations = make()
        animations.start(1, from: from, to: to, at: 0)
        _ = animations.finishAll(at: 0)
        _ = animations.tick(at: 1.01)
        #expect(try #require(animations.summary).contains("1 finals timed out"))
    }

    @Test func summaryIsNilBeforeAnythingAnimated() {
        #expect(make().summary == nil)
    }

    @Test func summaryReportsTheRun() throws {
        var animations = make()
        animations.start(1, from: from, to: to, at: 0)
        animations.start(2, from: from, to: other, at: 0)
        _ = tickAndFinish(&animations, at: 0.05)
        _ = animations.tick(at: 0.1)
        animations.finalFinished(1, at: 0.12)
        animations.finalFinished(2, at: 0.12)
        let summary = try #require(animations.summary)
        #expect(summary.contains("2 windows"))
        #expect(summary.contains("100 ms"))
        #expect(summary.contains("2 in-between writes"))
        #expect(summary.contains("2 finals"))
        #expect(!summary.contains("timed out"))
    }

    @Test func animatingListsMovingWindowsSorted() {
        var animations = make()
        animations.start(3, from: from, to: to, at: 0)
        animations.start(1, from: from, to: to, at: 0)
        animations.start(2, from: from, to: to, at: 0)
        #expect(animations.animating == [1, 2, 3])
    }

    @Test func animatingAndAwaitingFlagsFollowARun() {
        var animations = make()
        animations.start(1, from: from, to: to, at: 0)
        #expect(animations.isAnimating(1))
        #expect(!animations.awaitsFinal(1))
        _ = animations.tick(at: 0.1)
        #expect(!animations.isAnimating(1))
        #expect(animations.awaitsFinal(1))
        animations.finalFinished(1, at: 0.11)
        #expect(!animations.awaitsFinal(1))
        #expect(animations.animating.isEmpty)
    }
}
