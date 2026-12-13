import Testing
import CoreGraphics
import IWMCore

private func close(_ a: Double?, _ b: Double) -> Bool {
    guard let a else { return false }
    return abs(a - b) < 1e-9
}

private let k1 = laptopKey(1)
private let k83 = laptopKey(83)

@Suite struct IntentBufferTimingTests {
    @Test func defaultsAreThirtyMillisecondsQuietAndAHundredFiftyCap() {
        let buffer = IntentBuffer()
        #expect(buffer.quiet == 0.03)
        #expect(buffer.cap == 0.15)
        #expect(buffer.isEmpty)
    }

    @Test func anEmptyBufferHasNoFlushTime() {
        #expect(IntentBuffer().flushTime() == nil)
    }

    @Test func oneIntentFlushesAfterTheQuietWindow() {
        var buffer = IntentBuffer()
        buffer.add([.remove(1)], at: 1.0)
        #expect(!buffer.isEmpty)
        #expect(close(buffer.flushTime(), 1.03))
    }

    @Test func everyNewIntentPushesTheFlushTimeBack() {
        var buffer = IntentBuffer()
        buffer.add([.remove(1)], at: 1.0)
        buffer.add([.remove(2)], at: 1.02)
        #expect(close(buffer.flushTime(), 1.05))
    }

    @Test func aSteadyStreamIsCappedFromTheFirstIntent() {
        var buffer = IntentBuffer()
        for step in 0...10 { buffer.add([.remove(WindowID(UInt32(step)))], at: Double(step) * 0.02) }
        #expect(close(buffer.flushTime(), 0.15))
    }

    @Test func theCapDoesNotApplyBeforeItIsReached() {
        var buffer = IntentBuffer()
        buffer.add([.remove(1)], at: 0)
        buffer.add([.remove(2)], at: 0.1)
        #expect(close(buffer.flushTime(), 0.13))
    }

    @Test func anEmptyListIsANoOp() {
        var buffer = IntentBuffer()
        buffer.add([], at: 1.0)
        #expect(buffer.isEmpty)
        #expect(buffer.flushTime() == nil)
    }

    @Test func anEmptyListDoesNotPushTheFlushTimeBack() {
        var buffer = IntentBuffer()
        buffer.add([.remove(1)], at: 1.0)
        buffer.add([], at: 1.02)
        #expect(close(buffer.flushTime(), 1.03))
    }

    @Test func customQuietAndCapAreUsed() {
        var buffer = IntentBuffer(quiet: 0.5, cap: 0.7)
        buffer.add([.remove(1)], at: 0)
        #expect(close(buffer.flushTime(), 0.5))
        buffer.add([.remove(2)], at: 0.4)
        #expect(close(buffer.flushTime(), 0.7))
    }

    @Test func takeReturnsEverythingInOrderAndEmptiesTheBuffer() {
        var buffer = IntentBuffer()
        buffer.add([.remove(1), .remove(2)], at: 1.0)
        buffer.add([.insert(3, into: k1)], at: 1.01)
        let taken = buffer.take()
        #expect(taken == [.remove(1), .remove(2), .insert(3, into: k1)])
        #expect(buffer.isEmpty)
        #expect(buffer.flushTime() == nil)
    }

    @Test func takeOfAnEmptyBufferIsEmpty() {
        var buffer = IntentBuffer()
        #expect(buffer.take() == [])
    }

    @Test func theCapRestartsAfterATake() {
        var buffer = IntentBuffer()
        buffer.add([.remove(1)], at: 1.0)
        _ = buffer.take()
        buffer.add([.remove(2)], at: 5.0)
        #expect(close(buffer.flushTime(), 5.03))
    }
}

/// A coalesce call with placements and pids from dictionaries.
private func coalesce(
    _ intents: [LayoutIntent], placement: [WindowID: SpaceKey] = [:], pid: [WindowID: Int32] = [:]
) -> [LayoutIntent] {
    IntentBuffer.coalesce(intents, placement: { placement[$0] }, pid: { pid[$0] })
}

@Suite struct CoalesceNettingTests {
    @Test func aNewWindowIsInserted() {
        #expect(coalesce([.insert(1, into: k1)]) == [.insert(1, into: k1)])
    }

    @Test func aPlacedWindowIsRemoved() {
        #expect(coalesce([.remove(1)], placement: [1: k1]) == [.remove(1)])
    }

    @Test func emptyInputGivesEmptyOutput() {
        #expect(coalesce([]) == [])
    }

    @Test func removeThenReinsertIntoTheSameKeyIsNothing() {
        let result = coalesce([.remove(1), .insert(1, into: k1)], placement: [1: k1])
        #expect(result == [])
    }

    @Test func insertAndRemoveOfAWindowThatWasNeverPlacedIsNothing() {
        #expect(coalesce([.insert(1, into: k1), .remove(1)]) == [])
    }

    @Test func removeOfAWindowThatWasNeverPlacedIsNothing() {
        #expect(coalesce([.remove(1)]) == [])
    }

    @Test func insertIntoTheKeyItAlreadyHasIsNothing() {
        #expect(coalesce([.insert(1, into: k1)], placement: [1: k1]) == [])
    }

    @Test func aMoveToAnotherKeyIsARemoveAndAnInsert() {
        let result = coalesce([.remove(1), .insert(1, into: k83)], placement: [1: k1])
        #expect(result == [.remove(1), .insert(1, into: k83)])
    }

    @Test func theWrongDisplayInsertIsNettedAway() {
        let batch: [LayoutIntent] = [.insert(1, into: dellKey(72)), .remove(1), .insert(1, into: k1)]
        #expect(coalesce(batch) == [.insert(1, into: k1)])
    }

    @Test func theLastInsertWins() {
        let batch: [LayoutIntent] = [.insert(1, into: k1), .insert(1, into: k83)]
        #expect(coalesce(batch) == [.insert(1, into: k83)])
    }

    @Test func aReplaceNetsAsARemoveAndAnInsertIntoTheOldWindowsKey() {
        let result = coalesce([.replace(1, with: 2)], placement: [1: k1], pid: [1: 7, 2: 8])
        #expect(result == [.remove(1), .insert(2, into: k1)])
    }

    @Test func aReplaceBetweenWindowsOfOneAppStaysAReplace() {
        let result = coalesce([.replace(1, with: 2)], placement: [1: k1], pid: [1: 7, 2: 7])
        #expect(result == [.replace(1, with: 2)])
    }

    @Test func aReplacedWindowThatIsThenRemovedLeavesOnlyTheRemove() {
        let result = coalesce([.replace(1, with: 2), .remove(2)], placement: [1: k1], pid: [1: 7, 2: 7])
        #expect(result == [.remove(1)])
    }
}

@Suite struct CoalescePairingTests {
    private let sameApp: [WindowID: Int32] = [1: 7, 2: 7, 3: 7, 4: 7]

    @Test func aNewTabIsOneReplace() {
        let result = coalesce([.remove(1), .insert(2, into: k1)], placement: [1: k1], pid: sameApp)
        #expect(result == [.replace(1, with: 2)])
    }

    @Test func aTabSwitchBackWithTheInsertFirstIsOneReplace() {
        let result = coalesce([.insert(1, into: k1), .remove(2)], placement: [2: k1], pid: sameApp)
        #expect(result == [.replace(2, with: 1)])
    }

    @Test func twoAppsInOneBatchDoNotPair() {
        let result = coalesce(
            [.remove(1), .insert(2, into: k1)], placement: [1: k1], pid: [1: 7, 2: 8])
        #expect(result == [.remove(1), .insert(2, into: k1)])
    }

    @Test(arguments: [[2: Int32(7)], [1: Int32(7)], [:]] as [[WindowID: Int32]])
    func aMissingPidDoesNotPair(pids: [WindowID: Int32]) {
        let result = coalesce([.remove(1), .insert(2, into: k1)], placement: [1: k1], pid: pids)
        #expect(result == [.remove(1), .insert(2, into: k1)])
    }

    @Test func differentKeysDoNotPair() {
        let result = coalesce([.remove(1), .insert(2, into: k83)], placement: [1: k1], pid: sameApp)
        #expect(result == [.remove(1), .insert(2, into: k83)])
    }

    @Test func aRemovedSpaceInTheBatchPreventsPairingForItsWindows() {
        let batch: [LayoutIntent] = [.remove(1), .removeSpace(k1), .insert(2, into: k1)]
        let result = coalesce(batch, placement: [1: k1], pid: sameApp)
        #expect(result == [.remove(1), .removeSpace(k1), .insert(2, into: k1)])
    }

    @Test func removesPairInWindowOrderWithTheFirstUnpairedInsert() {
        let batch: [LayoutIntent] = [
            .remove(2), .remove(1), .insert(12, into: k1), .insert(10, into: k1), .insert(11, into: k1),
        ]
        let pids: [WindowID: Int32] = [1: 7, 2: 7, 10: 7, 11: 7, 12: 7]
        let result = coalesce(batch, placement: [1: k1, 2: k1], pid: pids)
        #expect(result == [.replace(1, with: 12), .replace(2, with: 10), .insert(11, into: k1)])
    }

    @Test func aRemoveSkipsInsertsOfOtherAppsAndTakesTheFirstMatchingOne() {
        let batch: [LayoutIntent] = [.remove(1), .remove(2), .insert(10, into: k1), .insert(11, into: k1)]
        let pids: [WindowID: Int32] = [1: 7, 2: 8, 10: 8, 11: 7]
        let result = coalesce(batch, placement: [1: k1, 2: k1], pid: pids)
        #expect(result == [.replace(1, with: 11), .replace(2, with: 10)])
    }

    /// Only a window in no strip before the batch can take over a column: a window moving from
    /// another strip would still be there when the replace runs, and the replace would do nothing.
    @Test func aWindowMovingFromAnotherStripDoesNotTakeOverAColumn() {
        let batch: [LayoutIntent] = [.remove(1), .insert(2, into: k1)]
        let result = coalesce(batch, placement: [1: k1, 2: k83], pid: sameApp)
        #expect(result == [.remove(1), .remove(2), .insert(2, into: k1)])
    }

    @Test func aSameAppSwapBetweenTwoSpacesIsTwoMoves() {
        let batch: [LayoutIntent] = [.remove(1), .insert(1, into: k83), .remove(2), .insert(2, into: k1)]
        let result = coalesce(batch, placement: [1: k1, 2: k83], pid: sameApp)
        #expect(result == [.remove(1), .remove(2), .insert(1, into: k83), .insert(2, into: k1)])
    }

    @Test func aRemoveWithNoMatchingInsertStaysARemove() {
        let batch: [LayoutIntent] = [.remove(1), .remove(2), .insert(10, into: k1)]
        let result = coalesce(batch, placement: [1: k1, 2: k1], pid: [1: 7, 2: 7, 10: 7])
        #expect(result == [.remove(2), .replace(1, with: 10)])
    }
}

@Suite struct CoalesceOrderTests {
    @Test func outputIsRemovesReplacesRemovedSpacesActiveSpacesInserts() {
        let batch: [LayoutIntent] = [
            .insert(20, into: dellKey(72)),
            .setActiveSpace(83, on: laptopUUID),
            .removeSpace(dellKey(68)),
            .remove(5),
            .remove(3),
            .insert(10, into: k1),
            .remove(1),
        ]
        let placement = [1: k1, 3: k1, 5: dellKey(72)] as [WindowID: SpaceKey]
        let pids: [WindowID: Int32] = [1: 7, 10: 7, 3: 8, 5: 9]
        let expected: [LayoutIntent] = [
            .remove(3), .remove(5),
            .replace(1, with: 10),
            .removeSpace(dellKey(68)),
            .setActiveSpace(83, on: laptopUUID),
            .insert(20, into: dellKey(72)),
        ]
        #expect(coalesce(batch, placement: placement, pid: pids) == expected)
    }

    @Test func removesAreOrderedByWindow() {
        let result = coalesce([.remove(9), .remove(2), .remove(5)], placement: [2: k1, 5: k1, 9: k1])
        #expect(result == [.remove(2), .remove(5), .remove(9)])
    }

    @Test func insertsAreOrderedByEachWindowsLastInsert() {
        let batch: [LayoutIntent] = [.insert(1, into: k1), .insert(2, into: k1), .insert(1, into: k1)]
        #expect(coalesce(batch) == [.insert(2, into: k1), .insert(1, into: k1)])
    }

    @Test func removedSpacesAreDeduplicatedInInputOrder() {
        let batch: [LayoutIntent] = [
            .removeSpace(k83), .removeSpace(k1), .removeSpace(k83), .removeSpace(k1),
        ]
        #expect(coalesce(batch) == [.removeSpace(k83), .removeSpace(k1)])
    }

    @Test func onlyTheLastActiveSpacePerDisplayRemainsOrderedByThatLastOne() {
        let batch: [LayoutIntent] = [
            .setActiveSpace(1, on: laptopUUID),
            .setActiveSpace(72, on: dellUUID),
            .setActiveSpace(83, on: laptopUUID),
        ]
        let expected: [LayoutIntent] = [.setActiveSpace(72, on: dellUUID), .setActiveSpace(83, on: laptopUUID)]
        #expect(coalesce(batch) == expected)
    }
}
