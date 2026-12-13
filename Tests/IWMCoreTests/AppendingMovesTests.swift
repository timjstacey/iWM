import Testing
import CoreGraphics
import IWMCore

private let k1 = laptopKey(1)
private let k83 = laptopKey(83)

/// `appendingMoves` with placements and strip positions from dictionaries.
private func appending(
    _ intents: [LayoutIntent], placement: [WindowID: SpaceKey] = [:], index: [WindowID: Int] = [:]
) -> [LayoutIntent] {
    IntentBuffer.appendingMoves(intents, placement: { placement[$0] }, index: { index[$0] })
}

@Suite struct AppendingMovesRuleTests {
    @Test func anInsertOfAWindowFromAnotherStripBecomesAnAppend() {
        let result = appending([.insert(1, into: k1)], placement: [1: dellKey(72)], index: [1: 0])
        #expect(result == [.append(1, into: k1)])
    }

    @Test func anInsertOfAWindowNewToEveryStripStaysAnInsert() {
        #expect(appending([.insert(1, into: k1)]) == [.insert(1, into: k1)])
    }

    @Test func anInsertIntoTheStripTheWindowIsAlreadyInStaysAnInsert() {
        let result = appending([.insert(1, into: k1)], placement: [1: k1], index: [1: 0])
        #expect(result == [.insert(1, into: k1)])
    }

    @Test func emptyInputGivesEmptyOutput() {
        #expect(appending([]) == [])
    }

    @Test func aReplacePassesThrough() {
        let result = appending([.replace(1, with: 2)], placement: [1: k1], index: [1: 0])
        #expect(result == [.replace(1, with: 2)])
    }

    @Test func removesRemovedSpacesAndActiveSpacesPassThroughInPlace() {
        let batch: [LayoutIntent] = [
            .remove(3), .remove(1), .removeSpace(dellKey(72)), .setActiveSpace(83, on: laptopUUID),
            .removeSpace(dellKey(68)),
        ]
        let placement = [1: dellKey(72), 3: dellKey(68)] as [WindowID: SpaceKey]
        #expect(appending(batch, placement: placement, index: [1: 0, 3: 0]) == batch)
    }
}

@Suite struct AppendingMovesOrderTests {
    @Test func appendsComeFirstThenTheRemainingInsertsInInputOrder() {
        let batch: [LayoutIntent] = [
            .insert(7, into: k1), .insert(1, into: k1), .insert(8, into: k1), .insert(2, into: k1),
        ]
        let placement = [1: dellKey(72), 2: dellKey(72)] as [WindowID: SpaceKey]
        let result = appending(batch, placement: placement, index: [1: 0, 2: 1])
        #expect(result == [.append(1, into: k1), .append(2, into: k1), .insert(7, into: k1), .insert(8, into: k1)])
    }

    @Test func appendsFollowTheSourceStripOrderNotTheInputOrder() {
        let batch: [LayoutIntent] = [.insert(1, into: k1), .insert(2, into: k1), .insert(3, into: k1)]
        let result = appending(
            batch, placement: [1: dellKey(72), 2: dellKey(72), 3: dellKey(72)], index: [1: 2, 2: 0, 3: 1])
        #expect(result == [.append(2, into: k1), .append(3, into: k1), .append(1, into: k1)])
    }

    @Test func windowsFromTwoDisplaysSortBySourceDisplay() {
        let batch: [LayoutIntent] = [.insert(1, into: k83), .insert(2, into: k83)]
        let result = appending(batch, placement: [1: laptopKey(1), 2: dellKey(72)], index: [1: 0, 2: 5])
        #expect(laptopUUID > dellUUID)
        #expect(result == [.append(2, into: k83), .append(1, into: k83)])
    }

    @Test func windowsFromTwoSpacesOfOneDisplaySortBySourceSpace() {
        let batch: [LayoutIntent] = [.insert(1, into: dellKey(101)), .insert(2, into: dellKey(101))]
        let result = appending(batch, placement: [1: laptopKey(83), 2: laptopKey(1)], index: [1: 0, 2: 9])
        #expect(result == [.append(2, into: dellKey(101)), .append(1, into: dellKey(101))])
    }

    @Test func theSourceKeyOutranksThePositionInTheStrip() {
        let batch: [LayoutIntent] = [.insert(1, into: dellKey(101)), .insert(2, into: dellKey(101))]
        let result = appending(batch, placement: [1: laptopKey(83), 2: laptopKey(1)], index: [1: 0, 2: 0])
        #expect(result == [.append(2, into: dellKey(101)), .append(1, into: dellKey(101))])
    }

    @Test func aMovedWindowWithNoKnownPositionSortsLastInItsSourceByWid() {
        let batch: [LayoutIntent] = [.insert(9, into: k1), .insert(4, into: k1), .insert(1, into: k1)]
        let src = dellKey(72)
        let result = appending(batch, placement: [9: src, 4: src, 1: src], index: [1: 0])
        #expect(result == [.append(1, into: k1), .append(4, into: k1), .append(9, into: k1)])
    }

    @Test func windowsFromADisplayStillConnectedComeBeforeThoseOfAGoneDisplay() {
        // The 2026-12-13 hand run: the gone display's UUID sorts first, yet the windows of the
        // display that stays go first, then the gone display's at the right end.
        let batch: [LayoutIntent] = [.insert(1, into: k83), .insert(2, into: k83), .insert(3, into: k83)]
        let result = IntentBuffer.appendingMoves(
            batch,
            placement: { [1: dellKey(72), 2: laptopKey(1), 3: dellKey(72)][$0] },
            index: { [1: 1, 2: 0, 3: 0][$0] },
            isConnected: { $0 == laptopUUID })
        #expect(dellUUID < laptopUUID)
        #expect(result == [.append(2, into: k83), .append(3, into: k83), .append(1, into: k83)])
    }

    @Test func withEveryDisplayConnectedTheOrderIsUnchanged() {
        let batch: [LayoutIntent] = [.insert(1, into: k83), .insert(2, into: k83)]
        let result = IntentBuffer.appendingMoves(
            batch, placement: { [1: laptopKey(1), 2: dellKey(72)][$0] }, index: { _ in 0 },
            isConnected: { _ in true })
        #expect(result == [.append(2, into: k83), .append(1, into: k83)])
    }

    @Test func otherIntentsKeepTheirPositionAheadOfTheAppendsBlock() {
        let batch: [LayoutIntent] = [
            .remove(1), .replace(5, with: 6), .removeSpace(dellKey(72)), .setActiveSpace(1, on: laptopUUID),
            .insert(9, into: k1), .insert(1, into: k1),
        ]
        let result = appending(batch, placement: [1: dellKey(72), 5: k1], index: [1: 0, 5: 0])
        #expect(result == Array(batch[0..<4]) + [.append(1, into: k1), .insert(9, into: k1)])
    }
}
