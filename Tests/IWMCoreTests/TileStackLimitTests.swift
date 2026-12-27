import Testing
import IWMCore

/// Master-stack with `stack` stack windows (IDs from 1, the first is the master).
private func masterStack(stack: UInt32) -> Tile {
    tileOf((1...stack + 1).map { WindowID($0) })
}

/// Three stack windows, over a limit of 2 and so switched to master-deck by it.
private func autoDeck() -> Tile {
    var tile = masterStack(stack: 3)
    _ = tile.applyStackLimit(2)
    return tile
}

@Suite struct TileStackLimitCrossingTests {
    @Test func theSwitchComesWithTheFirstStackWindowOverTheLimitNotCountingTheMaster() {
        var tile = masterStack(stack: 3)
        let atLimit = tile.applyStackLimit(3)
        #expect(!atLimit)
        #expect(tile.layout == .masterStack)
        tile.insert(5)
        let over = tile.applyStackLimit(3)
        #expect(over)
        #expect(tile.layout == .masterDeck)
        #expect(tile.isOverLimit)
        #expect(tile.isAutoDeck)
    }

    @Test func comingBackToTheLimitRevertsAnAutomaticSwitch() {
        var tile = autoDeck()
        tile.remove(4)
        let changed = tile.applyStackLimit(2)
        #expect(changed)
        #expect(tile.layout == .masterStack)
        #expect(!tile.isOverLimit)
        #expect(!tile.isAutoDeck)
    }

    @Test func stayingOverTheLimitChangesNothing() {
        var tile = autoDeck()
        tile.insert(9)
        let before = tile
        let changed = tile.applyStackLimit(2)
        #expect(!changed)
        #expect(tile.layout == .masterDeck)
        #expect(tile == before)
    }

    @Test func aRemoveAndAnInsertBetweenTwoCallsIsNoCrossing() {
        var tile = autoDeck()
        tile.remove(4)
        tile.insert(9)
        let changed = tile.applyStackLimit(2)
        #expect(!changed)
        #expect(tile.layout == .masterDeck)
        #expect(tile.isAutoDeck)
    }

    @Test func aLimitOfZeroNeverSwitches() {
        var tile = masterStack(stack: 12)
        let changed = tile.applyStackLimit(0)
        #expect(!changed)
        #expect(tile.layout == .masterStack)
        #expect(!tile.isOverLimit)
    }

    @Test func loweringTheLimitIsACrossing() {
        var tile = masterStack(stack: 3)
        _ = tile.applyStackLimit(5)
        let changed = tile.applyStackLimit(2)
        #expect(changed)
        #expect(tile.layout == .masterDeck)
    }

    @Test(arguments: [0, 5])
    func raisingTheLimitOrSettingItToZeroIsACrossing(limit: Int) {
        var tile = autoDeck()
        let changed = tile.applyStackLimit(limit)
        #expect(changed)
        #expect(tile.layout == .masterStack)
    }
}

@Suite struct TileStackLimitHandPickedTests {
    @Test func masterStackPickedOverTheLimitStaysUntilTheNextCrossing() {
        var tile = autoDeck()
        #expect(tile.layout == .masterDeck)
        tile.setLayout(.masterStack)
        tile.insert(9)
        let stillOver = tile.applyStackLimit(2)
        #expect(!stillOver)
        #expect(tile.layout == .masterStack)
        tile.remove(9)
        tile.remove(4)
        let under = tile.applyStackLimit(2)
        #expect(!under)
        #expect(tile.layout == .masterStack)
        tile.insert(10)
        let overAgain = tile.applyStackLimit(2)
        #expect(overAgain)
        #expect(tile.layout == .masterDeck)
    }

    @Test func masterDeckPickedUnderTheLimitStaysThroughBothCrossings() {
        var tile = masterStack(stack: 2)
        tile.setLayout(.masterDeck)
        tile.insert(9)
        let over = tile.applyStackLimit(2)
        #expect(!over)
        #expect(tile.layout == .masterDeck)
        #expect(!tile.isAutoDeck)
        tile.remove(9)
        let under = tile.applyStackLimit(2)
        #expect(!under)
        #expect(tile.layout == .masterDeck)
    }

    @Test func pickingMasterDeckByHandMakesAnAutomaticSwitchPermanent() {
        var tile = autoDeck()
        #expect(tile.isAutoDeck)
        tile.setLayout(.masterDeck)
        #expect(!tile.isAutoDeck)
        tile.remove(4)
        let changed = tile.applyStackLimit(2)
        #expect(!changed)
        #expect(tile.layout == .masterDeck)
    }

    @Test func cyclingClearsTheAutomaticSwitch() {
        var tile = autoDeck()
        #expect(tile.isAutoDeck)
        tile.cycleLayout()
        #expect(!tile.isAutoDeck)
        tile.remove(4)
        let changed = tile.applyStackLimit(2)
        #expect(!changed)
        #expect(tile.layout == .deck)
    }

    @Test(arguments: [LayoutKind.deck, .masterDeck])
    func aTileNotInMasterStackByDefaultNeverChanges(layout: LayoutKind) {
        var tile = Tile(layout: layout)
        for id: WindowID in [1, 2, 3, 4] { tile.insert(id) }
        let over = tile.applyStackLimit(2)
        #expect(!over)
        #expect(tile.isOverLimit)
        #expect(tile.layout == layout)
        tile.remove(4)
        let under = tile.applyStackLimit(2)
        #expect(!under)
        #expect(tile.layout == layout)
    }
}
