import Testing
import IWMCore

private let a1 = key("A", 1)
private let a2 = key("A", 2)
private let b7 = key("B", 7)

/// Display "A", Space 1 with a stack of 3 under a limit of `limit`.
private func space(limit: Int) -> Workspaces {
    var ws = workspaces()
    ws.stackLimit = limit
    fill(&ws, a1, [1, 2, 3, 4])
    return ws
}

/// Over a limit of 2 and switched to master-deck by it.
private func autoDeck() -> Workspaces {
    var ws = space(limit: 2)
    ws.applyStackLimit()
    return ws
}

@Suite struct WorkspacesStackLimitTests {
    @Test func theLimitDefaultsToNever() {
        #expect(Workspaces().stackLimit == 0)
    }

    @Test func changedSpacesIncludingInactiveOnesAreReturnedSortedByDisplayThenSpace() {
        var ws = twoDisplays()
        ws.stackLimit = 2
        fill(&ws, b7, [1, 2, 3, 4])
        fill(&ws, a2, [5, 6, 7, 8])
        fill(&ws, a1, [9, 10, 11, 12])
        #expect(ws.applyStackLimit() == [a1, a2, b7])
        #expect(ws.tile(a2)?.layout == .masterDeck)
    }

    @Test func onlyTheSpacesThatCrossedAreReturned() {
        var ws = twoDisplays()
        ws.stackLimit = 2
        fill(&ws, a1, [1, 2, 3, 4])
        fill(&ws, b7, [5, 6, 7])
        #expect(ws.applyStackLimit() == [a1])
        #expect(ws.applyStackLimit() == [])
        #expect(ws.tile(b7)?.layout == .masterStack)
    }

    @Test func goingBackToTheLimitRevertsTheSpace() {
        var ws = autoDeck()
        ws.remove(4)
        #expect(ws.applyStackLimit() == [a1])
        #expect(ws.tile(a1)?.layout == .masterStack)
    }

    @Test func removingAndAddingAWindowInOneBatchIsNoCrossing() {
        var ws = autoDeck()
        ws.remove(4)
        ws.insert(9, into: a1)
        #expect(ws.applyStackLimit() == [])
        #expect(ws.tile(a1)?.layout == .masterDeck)
    }

    @Test(arguments: [0, 5])
    func raisingTheLimitOrSettingItToZeroRevertsOpenSpaces(limit: Int) {
        var ws = autoDeck()
        ws.stackLimit = limit
        #expect(ws.applyStackLimit() == [a1])
        #expect(ws.tile(a1)?.layout == .masterStack)
    }

    @Test func loweringTheLimitSwitchesOpenSpaces() {
        var ws = space(limit: 5)
        ws.applyStackLimit()
        ws.stackLimit = 2
        #expect(ws.applyStackLimit() == [a1])
        #expect(ws.tile(a1)?.layout == .masterDeck)
    }

    @Test func aWindowMovedFromAnotherDisplayCanSwitchTheTarget() {
        var ws = twoDisplays()
        ws.stackLimit = 2
        fill(&ws, a1, [1, 2, 3])
        fill(&ws, b7, [4])
        ws.applyStackLimit()
        ws.moveToDisplay(4, to: "A")
        #expect(ws.applyStackLimit() == [a1])
        #expect(ws.tile(a1)?.layout == .masterDeck)
    }
}

@Suite struct WorkspacesStackLimitHandPickedTests {
    @Test func masterStackPickedOverTheLimitStaysUntilTheNextCrossing() {
        var ws = autoDeck()
        #expect(ws.tile(a1)?.layout == .masterDeck)
        ws.cycleLayout(on: "A")  // deck
        ws.cycleLayout(on: "A")  // master-stack
        #expect(ws.applyStackLimit() == [])
        #expect(ws.tile(a1)?.layout == .masterStack)
        ws.remove(4)
        #expect(ws.applyStackLimit() == [])
        ws.insert(9, into: a1)
        #expect(ws.applyStackLimit() == [a1])
        #expect(ws.tile(a1)?.layout == .masterDeck)
    }

    @Test func theDeckPickedOverTheLimitStaysWhenTheCountDrops() {
        var ws = autoDeck()
        ws.cycleLayout(on: "A")
        ws.remove(4)
        #expect(ws.applyStackLimit() == [])
        #expect(ws.tile(a1)?.layout == .deck)
    }

    @Test func masterDeckPickedUnderTheLimitStaysThroughBothCrossings() {
        var ws = space(limit: 3)
        ws.cycleLayout(on: "A")
        ws.insert(9, into: a1)
        #expect(ws.applyStackLimit() == [])
        ws.remove(9)
        #expect(ws.applyStackLimit() == [])
        #expect(ws.tile(a1)?.layout == .masterDeck)
    }
}
