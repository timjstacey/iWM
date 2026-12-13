import Testing
import IWMCore

private func settle(_ events: [(Double, WindowEvent)]) -> Settle {
    var s = Settle()
    for (time, event) in events { s.record(event, at: time) }
    return s
}

private func close(_ a: Double?, _ b: Double) -> Bool {
    guard let a else { return false }
    return abs(a - b) < 1e-9
}

@Suite struct SettleDefaultTests {
    @Test func defaultsMatchTheSpec() {
        let s = Settle()
        #expect(s.quiet == 0.3)
        #expect(s.cap == 1.5)
        #expect(s.beganCap == 6.0)
        #expect(s.hardCap == 10.0)
        #expect(s.transitionCap == 1.5)
    }

    @Test func freshSettleIsQuiet() {
        let s = Settle()
        #expect(s.isQuiet(at: 0))
        #expect(!s.inTransition(at: 0))
        #expect(!s.displaysSettling(at: 0))
        #expect(s.nextCheck(at: 0) == nil)
    }

    @Test func freshSettleHasNoSettledDisplayChange() {
        var s = Settle()
        let taken1 = s.takeSettledDisplayChange(at: 100)
        #expect(!taken1)
    }
}

@Suite struct SettleTransitionTests {
    @Test func beganOpensATransition() {
        let s = settle([(5.0, .transitionBegan(1))])
        #expect(s.inTransition(at: 5.5))
        #expect(!s.isQuiet(at: 5.5))
    }

    @Test func endedClosesIt() {
        let s = settle([(5.0, .transitionBegan(1)), (5.2, .transitionEnded(1))])
        #expect(!s.inTransition(at: 5.3))
        #expect(s.isQuiet(at: 5.3))
    }

    @Test func endedWithUnknownIdIsIgnored() {
        let s = settle([(5.0, .transitionBegan(1)), (5.2, .transitionEnded(2))])
        #expect(s.inTransition(at: 5.3))
    }

    @Test func oneOfTwoOpenTransitionsClosedLeavesTheOther() {
        let s = settle([(5.0, .transitionBegan(1)), (5.1, .transitionBegan(2)), (5.2, .transitionEnded(1))])
        #expect(s.inTransition(at: 5.3))
    }

    @Test func activeSpaceChangedClosesAllTransitions() {
        let s = settle([
            (5.0, .transitionBegan(1)), (5.1, .transitionBegan(2)),
            (5.3, .activeSpaceChanged(display: "A", space: 83)),
        ])
        #expect(!s.inTransition(at: 5.4))
    }

    @Test func unmatchedTransitionExpiresAfterTheCap() {
        let s = settle([(5.0, .transitionBegan(1))])
        #expect(s.inTransition(at: 6.4))
        #expect(!s.inTransition(at: 6.6))
    }

    @Test func expiryIsPerTransition() {
        let s = settle([(5.0, .transitionBegan(1)), (6.0, .transitionBegan(2))])
        #expect(s.inTransition(at: 6.6))
        #expect(!s.inTransition(at: 7.6))
    }

    @Test func transitionsDoNotMakeDisplaysSettle() {
        let s = settle([(5.0, .transitionBegan(1))])
        #expect(!s.displaysSettling(at: 5.1))
    }
}

@Suite struct SettleDisplayTests {
    @Test func beganAloneSettlesUntilTheBeganCap() {
        let s = settle([(10.0, .displayReconfigurationBegan)])
        #expect(s.displaysSettling(at: 10.5))
        #expect(s.displaysSettling(at: 15.9))
        #expect(!s.displaysSettling(at: 16.1))
    }

    @Test func beganCapCountsFromTheLastSignal() {
        let s = settle([(10.0, .displayReconfigurationBegan), (11.0, .displayReconfigurationBegan)])
        #expect(s.displaysSettling(at: 16.9))
        #expect(!s.displaysSettling(at: 17.1))
    }

    @Test func endSettlesAfterTheQuietPeriod() {
        let s = settle([(10.0, .displayReconfigurationBegan), (10.1, .displayReconfigurationEnded)])
        #expect(s.displaysSettling(at: 10.3))
        #expect(!s.displaysSettling(at: 10.5))
    }

    @Test func endWithoutBeganAlsoStartsAChange() {
        let s = settle([(10.0, .displayReconfigurationEnded)])
        #expect(s.displaysSettling(at: 10.2))
        #expect(!s.displaysSettling(at: 10.4))
    }

    @Test func activityExtendsTheQuietPeriod() {
        let s = settle([(10.0, .displayReconfigurationEnded), (10.2, .moved(1, frame: nil))])
        #expect(s.displaysSettling(at: 10.4))
        #expect(!s.displaysSettling(at: 10.55))
    }

    @Test func resizeCountsAsActivity() {
        let s = settle([(10.0, .displayReconfigurationEnded), (10.2, .resized(1, frame: nil))])
        #expect(s.displaysSettling(at: 10.4))
    }

    @Test func capEndsSettlingEvenWithContinuingActivity() {
        let activity = stride(from: 10.2, through: 11.45, by: 0.2).map { ($0, WindowEvent.moved(1, frame: nil)) }
        let s = settle([(10.0, .displayReconfigurationEnded)] + activity)
        #expect(s.displaysSettling(at: 11.45))
        #expect(!s.displaysSettling(at: 11.55))
    }

    @Test func laterBeganClearsTheEndMark() {
        let s = settle([
            (10.0, .displayReconfigurationBegan), (10.1, .displayReconfigurationEnded),
            (10.2, .displayReconfigurationBegan),
        ])
        #expect(s.displaysSettling(at: 10.6))
        #expect(s.displaysSettling(at: 16.1))
        #expect(!s.displaysSettling(at: 16.3))
    }

    @Test func endAfterTheLaterBeganSettlesAgain() {
        let s = settle([
            (10.0, .displayReconfigurationEnded), (10.1, .displayReconfigurationBegan),
            (10.2, .displayReconfigurationEnded),
        ])
        #expect(s.displaysSettling(at: 10.4))
        #expect(!s.displaysSettling(at: 10.6))
    }

    @Test func activityWithoutAPendingChangeIsNotSettling() {
        let s = settle([(10.0, .moved(1, frame: nil))])
        #expect(!s.displaysSettling(at: 10.1))
        #expect(s.isQuiet(at: 10.1))
    }

    @Test func isQuietNeedsBothTransitionsAndDisplaysDone() {
        let s = settle([(10.0, .displayReconfigurationEnded), (10.0, .transitionBegan(1))])
        #expect(!s.isQuiet(at: 10.2))
        #expect(!s.isQuiet(at: 10.4))
        #expect(s.isQuiet(at: 11.6))
    }
}

@Suite struct SettleNextCheckTests {
    @Test func nextCheckIsNilWhenQuiet() {
        let s = settle([(10.0, .displayReconfigurationEnded)])
        #expect(s.nextCheck(at: 10.5) == nil)
    }

    @Test func nextCheckAfterEndIsTheQuietDeadline() {
        let s = settle([(10.0, .displayReconfigurationEnded)])
        #expect(close(s.nextCheck(at: 10.1), 10.3))
    }

    @Test func nextCheckFollowsTheLastActivity() {
        let s = settle([(10.0, .displayReconfigurationEnded), (10.2, .moved(1, frame: nil))])
        #expect(close(s.nextCheck(at: 10.3), 10.5))
    }

    @Test func nextCheckIsLimitedByTheCap() {
        let s = settle([(10.0, .displayReconfigurationEnded), (11.4, .moved(1, frame: nil))])
        #expect(close(s.nextCheck(at: 11.4), 11.5))
    }

    @Test func nextCheckForATransitionIsItsExpiry() {
        let s = settle([(5.0, .transitionBegan(1))])
        #expect(close(s.nextCheck(at: 5.1), 6.5))
    }

    @Test func nextCheckWaitsForTheLaterOfBoth() {
        let s = settle([(5.0, .transitionBegan(1)), (5.0, .displayReconfigurationEnded)])
        #expect(close(s.nextCheck(at: 5.1), 6.5))
    }
}

@Suite struct SettleTakeTests {
    @Test func takeIsFalseWhileSettling() {
        var s = settle([(10.0, .displayReconfigurationEnded)])
        let taken2 = s.takeSettledDisplayChange(at: 10.1)
        #expect(!taken2)
    }

    @Test func takeIsTrueOnceThenFalse() {
        var s = settle([(10.0, .displayReconfigurationEnded)])
        let taken3 = s.takeSettledDisplayChange(at: 10.5)
        #expect(taken3)
        let taken4 = s.takeSettledDisplayChange(at: 10.6)
        #expect(!taken4)
    }

    @Test func aTooEarlyTakeDoesNotConsumeTheChange() {
        var s = settle([(10.0, .displayReconfigurationEnded)])
        _ = s.takeSettledDisplayChange(at: 10.1)
        let taken5 = s.takeSettledDisplayChange(at: 10.5)
        #expect(taken5)
    }

    @Test func aNewSignalStartsANewChange() {
        var s = settle([(10.0, .displayReconfigurationEnded)])
        _ = s.takeSettledDisplayChange(at: 10.5)
        s.record(.displayReconfigurationEnded, at: 20.0)
        let taken6 = s.takeSettledDisplayChange(at: 20.1)
        #expect(!taken6)
        let taken7 = s.takeSettledDisplayChange(at: 20.5)
        #expect(taken7)
    }

    @Test func takeIsTrueWhenFirstCalledLongAfterSettling() {
        var s = settle([(10.0, .displayReconfigurationEnded)])
        let taken8 = s.takeSettledDisplayChange(at: 50)
        #expect(taken8)
    }

    @Test func beganOnlyChangeIsTakenAfterTheBeganCap() {
        var s = settle([(10.0, .displayReconfigurationBegan)])
        let taken9 = s.takeSettledDisplayChange(at: 15.9)
        #expect(!taken9)
        let taken10 = s.takeSettledDisplayChange(at: 16.1)
        #expect(taken10)
    }

    @Test func activityAloneIsNotAChange() {
        var s = settle([(10.0, .moved(1, frame: nil))])
        let taken11 = s.takeSettledDisplayChange(at: 11)
        #expect(!taken11)
    }
}

private func disagreeing(_ events: [(Double, WindowEvent)]) -> Settle {
    var s = settle(events)
    s.recordDisplaysAgree(false)
    return s
}

@Suite struct SettleDisagreeTests {
    @Test func disagreementKeepsSettlingPastTheNormalDeadline() {
        let s = disagreeing([(10.0, .displayReconfigurationEnded)])
        #expect(s.displaysSettling(at: 10.5))
        #expect(s.displaysSettling(at: 19.9))
    }

    @Test func disagreementEndsAtTheHardCapFromTheFirstSignal() {
        let s = disagreeing([(10.0, .displayReconfigurationEnded)])
        #expect(!s.displaysSettling(at: 20.1))
    }

    @Test func laterSignalsDoNotMoveTheHardCap() {
        let s = disagreeing([
            (10.0, .displayReconfigurationBegan), (14.0, .displayReconfigurationBegan),
            (18.0, .displayReconfigurationEnded),
        ])
        #expect(s.displaysSettling(at: 19.9))
        #expect(!s.displaysSettling(at: 20.1))
    }

    @Test func agreeingAgainSettlesAtTheNormalDeadline() {
        var s = disagreeing([(10.0, .displayReconfigurationEnded)])
        s.recordDisplaysAgree(true)
        #expect(s.displaysSettling(at: 10.2))
        #expect(!s.displaysSettling(at: 10.4))
    }

    @Test func agreeingAgainAfterTheDeadlineSettlesAtOnce() {
        var s = disagreeing([(10.0, .displayReconfigurationEnded)])
        s.recordDisplaysAgree(true)
        #expect(!s.displaysSettling(at: 12.0))
    }

    @Test func agreeingAfterTheDeadlineLetsTheChangeBeTaken() {
        var s = disagreeing([(10.0, .displayReconfigurationEnded)])
        let early = s.takeSettledDisplayChange(at: 12.0)
        #expect(!early)
        s.recordDisplaysAgree(true)
        let taken = s.takeSettledDisplayChange(at: 12.0)
        #expect(taken)
    }

    @Test func nextCheckPollsEveryQuarterSecondWhileDisagreeing() {
        let s = disagreeing([(10.0, .displayReconfigurationEnded)])
        #expect(close(s.nextCheck(at: 10.5), 10.75))
        #expect(close(s.nextCheck(at: 15.0), 15.25))
    }

    @Test func nextCheckIsLimitedByTheHardCap() {
        let s = disagreeing([(10.0, .displayReconfigurationEnded)])
        #expect(close(s.nextCheck(at: 19.9), 20.0))
    }

    @Test func takeWaitsForTheHardCapWhileDisagreeing() {
        var s = disagreeing([(10.0, .displayReconfigurationEnded)])
        let early = s.takeSettledDisplayChange(at: 15.0)
        #expect(!early)
        let late = s.takeSettledDisplayChange(at: 20.1)
        #expect(late)
        let again = s.takeSettledDisplayChange(at: 20.2)
        #expect(!again)
    }

    @Test func hardCapRestartsWithTheNextChange() {
        var s = disagreeing([(10.0, .displayReconfigurationEnded)])
        _ = s.takeSettledDisplayChange(at: 20.1)
        s.record(.displayReconfigurationEnded, at: 30.0)
        s.recordDisplaysAgree(false)
        #expect(s.displaysSettling(at: 39.9))
        #expect(!s.displaysSettling(at: 40.1))
    }

    @Test func agreementWithNoPendingChangeChangesNothing() {
        var s = Settle()
        s.recordDisplaysAgree(false)
        #expect(!s.displaysSettling(at: 0))
        #expect(s.nextCheck(at: 0) == nil)
        let taken = s.takeSettledDisplayChange(at: 100)
        #expect(!taken)
    }

    @Test func disagreementAfterATakeDoesNotResurrectTheChange() {
        var s = settle([(10.0, .displayReconfigurationEnded)])
        _ = s.takeSettledDisplayChange(at: 10.5)
        s.recordDisplaysAgree(false)
        #expect(!s.displaysSettling(at: 10.6))
        let taken = s.takeSettledDisplayChange(at: 11)
        #expect(!taken)
    }

    @Test func aBeganOnlyReplugOf3point8SecondsIsNotTakenAt3point2Seconds() {
        var s = settle([(0.0, .displayReconfigurationBegan)])
        let early = s.takeSettledDisplayChange(at: 3.2)
        #expect(!early)
        s.record(.displayReconfigurationBegan, at: 3.6)
        s.record(.displayReconfigurationEnded, at: 3.82)
        let beforeQuiet = s.takeSettledDisplayChange(at: 3.9)
        #expect(!beforeQuiet)
        let settled = s.takeSettledDisplayChange(at: 4.3)
        #expect(settled)
    }
}
